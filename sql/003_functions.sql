-- Smart Lab Manager: 003 RPC functions. All money, token, workflow and result changes go through here.
-- Every function re-checks lab + permission server-side, is idempotent where it creates money records,
-- and runs as one atomic transaction.

-- ---------- internal helpers ----------
create function bill_due(p_bill uuid) returns numeric language sql stable security definer set search_path = public as $$
  select b.net_amount
         - coalesce((select sum(amount) from payments where bill_id = b.id), 0)
         + coalesce((select sum(r.amount) from refunds r join payments p on p.id = r.payment_id where p.bill_id = b.id), 0)
  from bills b where b.id = p_bill $$;

create function _record_payment(p_lab uuid, p_bill uuid, p_account uuid, p_method text, p_amount numeric,
                                p_ref text, p_idem text) returns uuid
language plpgsql security definer set search_path = public as $$
declare b bills%rowtype; t tokens%rowtype; v_id uuid; v_no text;
begin
  select * into b from bills where id = p_bill and lab_id = p_lab for update;   -- serialises concurrent payments
  if not found then raise exception 'bill not found'; end if;
  if not exists (select 1 from financial_accounts where id = p_account and lab_id = p_lab) then raise exception 'invalid account'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'amount must be positive'; end if;
  if p_amount > bill_due(p_bill) then raise exception 'amount exceeds outstanding balance'; end if;
  select * into t from tokens where id = b.token_id;
  v_no := 'PAY-' || to_char(now() at time zone 'Asia/Dhaka', 'YYYYMMDD') || '-' || lpad(next_seq(p_lab, 'pay')::text, 5, '0');
  insert into payments (lab_id, txn_no, bill_id, patient_id, account_id, method, amount, reference_no, idempotency_key)
  values (p_lab, v_no, p_bill, t.patient_id, p_account, p_method, p_amount, p_ref, p_idem) returning id into v_id;
  insert into ledger_entries (lab_id, entry_date, account_id, direction, amount, source_type, source_id)
  values (p_lab, bd_today(), p_account, 'in', p_amount, 'payment', v_id);
  return v_id;
end $$;

create function _accrue_commissions(p_token uuid, p_trigger text, p_item uuid default null) returns void
language plpgsql security definer set search_path = public as $$
declare r record; ov doctor_test_commissions%rowtype; v_mode text; v_val numeric; v_elig numeric; v_amt numeric;
begin
  if not (select commission_enabled from labs where id = (select lab_id from tokens where id = p_token)) then return; end if;
  for r in
    select ti.id item_id, ti.lab_id, ti.test_id, ti.price_snapshot price, tk.id token_id, tk.doctor_id,
           b.gross_amount g, b.discount_amount disc,
           d.commission_mode dm, d.commission_value dv, d.commission_basis basis
    from token_items ti join tokens tk on tk.id = ti.token_id join bills b on b.token_id = tk.id
         join doctors d on d.id = tk.doctor_id
    where tk.id = p_token and d.commission_trigger = p_trigger and (p_item is null or ti.id = p_item)
  loop
    select * into ov from doctor_test_commissions where doctor_id = r.doctor_id and test_id = r.test_id;
    if found and not ov.is_eligible then continue; end if;
    v_mode := coalesce(ov.mode, r.dm);
    v_val  := coalesce(ov.value, r.dv);
    v_elig := case when r.basis = 'after_discount' and r.g > 0 then r.price - r.disc * r.price / r.g else r.price end;
    v_amt  := round(case when v_mode = 'percent' then v_elig * v_val / 100 else v_val end, 2);
    if v_amt <= 0 then continue; end if;
    insert into commission_entries (lab_id, doctor_id, token_id, token_item_id, entry_type, eligible_amount, rate_mode, rate_value, amount)
    values (r.lab_id, r.doctor_id, r.token_id, r.item_id, 'accrual', round(v_elig, 2), v_mode, v_val, v_amt)
    on conflict do nothing;                                 -- never a duplicate accrual per test item
  end loop;
end $$;

-- ---------- onboarding and staff ----------
create function create_lab(p_lab_name text, p_full_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare l uuid;
begin
  if auth.uid() is null then raise exception 'login required'; end if;
  if exists (select 1 from profiles where id = auth.uid()) then raise exception 'this user already belongs to a lab'; end if;
  if coalesce(trim(p_lab_name), '') = '' or coalesce(trim(p_full_name), '') = '' then raise exception 'names required'; end if;
  insert into labs (name) values (trim(p_lab_name)) returning id into l;
  insert into profiles (id, lab_id, full_name, role) values (auth.uid(), l, trim(p_full_name), 'admin');
  insert into financial_accounts (lab_id, name, type) values (l,'Cash','cash'),(l,'bKash','mobile'),(l,'Nagad','mobile'),(l,'Bank','bank');
  insert into expense_categories (lab_id, name)
    select l, x from unnest(array['Laboratory supplies','Reagents','Staff salaries','Rent','Electricity','Internet','Equipment maintenance','Other operating expenses']) x;
  return l;
end $$;

-- the auth user must already exist (invite from Supabase dashboard or the Edge Function in the README)
create function admin_set_staff(p_user uuid, p_name text, p_role text, p_designation text default null, p_active boolean default true)
returns void language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); other uuid;
begin
  if v_lab is null or not has_perm('user.manage') then raise exception 'not allowed'; end if;
  select lab_id into other from profiles where id = p_user;
  if other is not null and other <> v_lab then raise exception 'user belongs to another lab'; end if;
  insert into profiles (id, lab_id, full_name, role, designation, is_active)
  values (p_user, v_lab, p_name, p_role, p_designation, p_active)
  on conflict (id) do update set full_name = excluded.full_name, role = excluded.role,
        designation = excluded.designation, is_active = excluded.is_active;
  if not exists (select 1 from profiles where lab_id = v_lab and role = 'admin' and is_active) then
    raise exception 'a lab must keep at least one active admin';
  end if;
end $$;

-- ---------- token and billing ----------
create function create_token(p_idem text, p_test_ids uuid[], p_patient_id uuid default null, p_new_patient jsonb default null,
                             p_doctor_id uuid default null, p_discount numeric default 0,
                             p_pay_account uuid default null, p_pay_method text default null,
                             p_pay_amount numeric default 0, p_pay_ref text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); v_tok uuid; v_pat uuid; v_date date := bd_today(); v_no text; v_gross numeric; v_bill uuid;
begin
  if v_lab is null or not has_perm('token.create') then raise exception 'not allowed'; end if;
  select id into v_tok from tokens where lab_id = v_lab and idempotency_key = p_idem;
  if found then return v_tok; end if;                               -- duplicate submission: return the original
  if coalesce(array_length(p_test_ids, 1), 0) = 0 then raise exception 'select at least one test'; end if;
  if (select count(*) from tests where lab_id = v_lab and is_active and id = any (p_test_ids))
     <> (select count(distinct x) from unnest(p_test_ids) x) then raise exception 'invalid or inactive test'; end if;
  if p_doctor_id is not null and not exists (select 1 from doctors where id = p_doctor_id and lab_id = v_lab and is_active)
     then raise exception 'invalid doctor'; end if;

  if p_patient_id is not null then
    if not exists (select 1 from patients where id = p_patient_id and lab_id = v_lab) then raise exception 'patient not found'; end if;
    v_pat := p_patient_id;
  else
    if not has_perm('patient.write') then raise exception 'not allowed to register patients'; end if;
    insert into patients (lab_id, full_name, age_value, age_unit, gender, mobile, address, referring_doctor_id)
    values (v_lab, p_new_patient->>'full_name', (p_new_patient->>'age_value')::int, p_new_patient->>'age_unit',
            p_new_patient->>'gender', p_new_patient->>'mobile', p_new_patient->>'address', p_doctor_id)
    returning id into v_pat;
  end if;

  v_no := to_char(v_date, 'YYYYMMDD') || '-' || lpad(next_seq(v_lab, 'tok-' || to_char(v_date, 'YYYYMMDD'))::text, 3, '0');
  insert into tokens (lab_id, token_no, token_date, patient_id, doctor_id, idempotency_key)
  values (v_lab, v_no, v_date, v_pat, p_doctor_id, p_idem) returning id into v_tok;
  insert into token_items (lab_id, token_id, test_id, price_snapshot, cost_snapshot)
    select v_lab, v_tok, id, standard_price, internal_cost from tests where lab_id = v_lab and id = any (p_test_ids);
  select sum(price_snapshot) into v_gross from token_items where token_id = v_tok;
  if coalesce(p_discount, 0) < 0 or coalesce(p_discount, 0) > v_gross then raise exception 'invalid discount'; end if;
  insert into bills (lab_id, token_id, gross_amount, discount_amount) values (v_lab, v_tok, v_gross, coalesce(p_discount, 0))
  returning id into v_bill;
  if coalesce(p_pay_amount, 0) > 0 then
    if not has_perm('payment.record') then raise exception 'not allowed to record payments'; end if;
    perform _record_payment(v_lab, v_bill, p_pay_account, p_pay_method, p_pay_amount, p_pay_ref, p_idem || '-pay');
  end if;
  perform _accrue_commissions(v_tok, 'billing');
  return v_tok;
end $$;

create function record_payment(p_bill uuid, p_account uuid, p_method text, p_amount numeric, p_ref text, p_idem text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); v_id uuid;
begin
  if v_lab is null or not has_perm('payment.record') then raise exception 'not allowed'; end if;
  select id into v_id from payments where lab_id = v_lab and idempotency_key = p_idem;
  if found then return v_id; end if;
  return _record_payment(v_lab, p_bill, p_account, p_method, p_amount, p_ref, p_idem);
end $$;

create function record_refund(p_payment uuid, p_amount numeric, p_reason text, p_idem text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); v_id uuid; p payments%rowtype; refunded numeric;
begin
  if v_lab is null or not has_perm('refund.record') then raise exception 'not allowed'; end if;
  select id into v_id from refunds where lab_id = v_lab and idempotency_key = p_idem;
  if found then return v_id; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'reason required'; end if;
  select * into p from payments where id = p_payment and lab_id = v_lab for update;
  if not found then raise exception 'payment not found'; end if;
  select coalesce(sum(amount), 0) into refunded from refunds where payment_id = p_payment;
  if p_amount is null or p_amount <= 0 or p_amount > p.amount - refunded then raise exception 'invalid refund amount'; end if;
  insert into refunds (lab_id, payment_id, amount, reason, idempotency_key) values (v_lab, p_payment, p_amount, trim(p_reason), p_idem)
  returning id into v_id;
  insert into ledger_entries (lab_id, entry_date, account_id, direction, amount, source_type, source_id)
  values (v_lab, bd_today(), p.account_id, 'out', p_amount, 'refund', v_id);
  return v_id;
end $$;

-- ---------- commission settlement (paying an already accrued liability: not a second expense) ----------
create function settle_commission(p_doctor uuid, p_account uuid, p_amount numeric, p_idem text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); v_id uuid; v_out numeric;
begin
  if v_lab is null or not has_perm('commission.settle') then raise exception 'not allowed'; end if;
  select id into v_id from commission_settlements where lab_id = v_lab and idempotency_key = p_idem;
  if found then return v_id; end if;
  perform 1 from doctors where id = p_doctor and lab_id = v_lab for update;
  if not found then raise exception 'doctor not found'; end if;
  if not exists (select 1 from financial_accounts where id = p_account and lab_id = v_lab) then raise exception 'invalid account'; end if;
  select coalesce((select sum(amount) from commission_entries where doctor_id = p_doctor), 0)
       - coalesce((select sum(amount) from commission_settlements where doctor_id = p_doctor), 0) into v_out;
  if p_amount is null or p_amount <= 0 or p_amount > v_out then raise exception 'amount exceeds outstanding commission (%)', v_out; end if;
  insert into commission_settlements (lab_id, doctor_id, account_id, amount, idempotency_key)
  values (v_lab, p_doctor, p_account, p_amount, p_idem) returning id into v_id;
  insert into ledger_entries (lab_id, entry_date, account_id, direction, amount, source_type, source_id)
  values (v_lab, bd_today(), p_account, 'out', p_amount, 'commission_settlement', v_id);
  return v_id;
end $$;

-- ---------- expenses and other income ----------
create function record_expense(p_date date, p_category uuid, p_desc text, p_amount numeric, p_account uuid,
                               p_vendor text, p_voucher text, p_attachment text, p_idem text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); v_id uuid;
begin
  if v_lab is null or not has_perm('expense.write') then raise exception 'not allowed'; end if;
  select id into v_id from expenses where lab_id = v_lab and idempotency_key = p_idem;
  if found then return v_id; end if;
  if not exists (select 1 from financial_accounts where id = p_account and lab_id = v_lab) then raise exception 'invalid account'; end if;
  insert into expenses (lab_id, expense_date, category_id, description, amount, account_id, vendor, voucher_no, attachment_path, idempotency_key)
  values (v_lab, p_date, p_category, p_desc, p_amount, p_account, p_vendor, p_voucher, p_attachment, p_idem) returning id into v_id;
  insert into ledger_entries (lab_id, entry_date, account_id, direction, amount, source_type, source_id)
  values (v_lab, p_date, p_account, 'out', p_amount, 'expense', v_id);
  return v_id;
end $$;

create function record_income(p_date date, p_category text, p_desc text, p_amount numeric, p_account uuid, p_ref text, p_idem text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); v_id uuid;
begin
  if v_lab is null or not has_perm('expense.write') then raise exception 'not allowed'; end if;
  select id into v_id from income_transactions where lab_id = v_lab and idempotency_key = p_idem;
  if found then return v_id; end if;
  if not exists (select 1 from financial_accounts where id = p_account and lab_id = v_lab) then raise exception 'invalid account'; end if;
  insert into income_transactions (lab_id, income_date, category, description, amount, account_id, reference, idempotency_key)
  values (v_lab, p_date, p_category, p_desc, p_amount, p_account, p_ref, p_idem) returning id into v_id;
  insert into ledger_entries (lab_id, entry_date, account_id, direction, amount, source_type, source_id)
  values (v_lab, p_date, p_account, 'in', p_amount, 'income', v_id);
  return v_id;
end $$;

-- ---------- laboratory workflow ----------
create function save_result(p_item uuid, p_values jsonb, p_remarks text default null) returns void
language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); it token_items%rowtype;
begin
  if v_lab is null or not has_perm('result.enter') then raise exception 'not allowed'; end if;
  if jsonb_typeof(p_values) <> 'array' then raise exception 'values must be a JSON array'; end if;
  select * into it from token_items where id = p_item and lab_id = v_lab for update;
  if not found then raise exception 'test item not found'; end if;
  if it.workflow_status not in ('Sample Collected','Processing','Result Entered') then
    raise exception 'results can only be edited before verification (current: %)', it.workflow_status;
  end if;
  insert into test_results (lab_id, token_item_id, result_values, remarks, entered_by)
  values (v_lab, p_item, p_values, p_remarks, auth.uid())
  on conflict (token_item_id) do update set result_values = excluded.result_values, remarks = excluded.remarks,
        entered_by = auth.uid(), updated_at = now();
end $$;

create function advance_item(p_item uuid, p_to text) returns void
language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); it token_items%rowtype; res test_results%rowtype; need text; i int; j int; v_ver int;
  wf text[] := array['Pending','Sample Collected','Processing','Result Entered','Verified','Authorized','Released'];
begin
  if v_lab is null then raise exception 'login required'; end if;
  select * into it from token_items where id = p_item and lab_id = v_lab for update;
  if not found then raise exception 'test item not found'; end if;
  i := array_position(wf, it.workflow_status); j := array_position(wf, p_to);
  if j is null or j <> i + 1 then raise exception 'workflow moves one step at a time (% -> %)', it.workflow_status, p_to; end if;
  need := case p_to when 'Sample Collected' then 'sample.handle' when 'Processing' then 'sample.handle'
           when 'Result Entered' then 'result.enter' when 'Verified' then 'result.verify'
           when 'Authorized' then 'result.authorize' when 'Released' then 'result.release' end;
  if not has_perm(need) then raise exception 'not allowed to move to %', p_to; end if;
  select * into res from test_results where token_item_id = p_item;

  if p_to = 'Result Entered' and (not found or jsonb_array_length(res.result_values) = 0) then
    raise exception 'save the result before marking it entered'; end if;
  if p_to = 'Verified' and res.entered_by = auth.uid()
     and (select separate_verifier from labs where id = v_lab) then
    raise exception 'the verifier must be a different user from the data-entry user'; end if;
  if p_to = 'Authorized' then
    update test_results set signatory_name = (select full_name || coalesce(', ' || designation, '') from profiles where id = auth.uid())
    where token_item_id = p_item;
  end if;
  if p_to = 'Released' then
    select coalesce(max(version_no), 0) + 1 into v_ver from report_versions where result_id = res.id;
    insert into report_versions (lab_id, result_id, version_no, result_values, remarks, signatory_name, amendment_reason)
    values (v_lab, res.id, v_ver, res.result_values, res.remarks, res.signatory_name, res.amend_reason);
    update test_results set amend_reason = null where id = res.id;
  end if;
  update token_items set workflow_status = p_to where id = p_item;
  if p_to = 'Released' then perform _accrue_commissions(it.token_id, 'release', p_item); end if;
end $$;

-- amendment of a released report: the released version stays untouched in report_versions
create function amend_result(p_item uuid, p_reason text, p_values jsonb, p_remarks text default null) returns void
language plpgsql security definer set search_path = public as $$
declare v_lab uuid := current_lab(); it token_items%rowtype;
begin
  if v_lab is null or not has_perm('result.amend') then raise exception 'not allowed'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'amendment reason required'; end if;
  if jsonb_typeof(p_values) <> 'array' then raise exception 'values must be a JSON array'; end if;
  select * into it from token_items where id = p_item and lab_id = v_lab for update;
  if not found or it.workflow_status <> 'Released' then raise exception 'only released reports can be amended'; end if;
  update test_results set result_values = p_values, remarks = p_remarks, amend_reason = trim(p_reason),
         entered_by = auth.uid(), updated_at = now() where token_item_id = p_item;
  update token_items set workflow_status = 'Result Entered' where id = p_item;   -- must be verified, authorized and released again
end $$;

-- ---------- reports ----------
create view patient_dues with (security_invoker = true) as
select b.id bill_id, t.token_no, t.token_date, p.patient_code, p.full_name, b.net_amount,
       coalesce(pay.paid, 0) paid, coalesce(rf.refunded, 0) refunded,
       b.net_amount - coalesce(pay.paid, 0) + coalesce(rf.refunded, 0) due
from bills b join tokens t on t.id = b.token_id join patients p on p.id = t.patient_id
left join lateral (select sum(amount) paid from payments where bill_id = b.id) pay on true
left join lateral (select sum(r.amount) refunded from refunds r join payments x on x.id = r.payment_id where x.bill_id = b.id) rf on true
where t.status = 'active' and b.net_amount - coalesce(pay.paid, 0) + coalesce(rf.refunded, 0) > 0;

create view doctor_commission_balance with (security_invoker = true) as
select d.id doctor_id, d.full_name,
       coalesce((select sum(amount) from commission_entries where doctor_id = d.id), 0) accrued,
       coalesce((select sum(amount) from commission_settlements where doctor_id = d.id), 0) paid,
       coalesce((select sum(amount) from commission_entries where doctor_id = d.id), 0)
     - coalesce((select sum(amount) from commission_settlements where doctor_id = d.id), 0) outstanding
from doctors d;

-- closing = opening + receipts - payments, per account (cash, bank, mobile). Opening balance applies from the first ledger day.
create function cashbook(p_date date)
returns table (account_id uuid, account_name text, opening numeric, receipts numeric, payments numeric, closing numeric)
language sql stable security invoker set search_path = public as $$
  with x as (
    select a.id, a.name,
      a.opening_balance + coalesce(sum(case when l.entry_date < p_date then case l.direction when 'in' then l.amount else -l.amount end end), 0) op,
      coalesce(sum(case when l.entry_date = p_date and l.direction = 'in' then l.amount end), 0) rc,
      coalesce(sum(case when l.entry_date = p_date and l.direction = 'out' then l.amount end), 0) po
    from financial_accounts a left join ledger_entries l on l.account_id = a.id
    where a.lab_id = current_lab() group by a.id, a.name, a.opening_balance)
  select id, name, op, rc, po, op + rc - po from x order by name $$;

-- discrepancy finder: money records with no ledger line, and ledger lines with no source
create function reconcile() returns table (kind text, record_id uuid, detail text)
language sql stable security invoker set search_path = public as $$
  select 'payment without ledger', p.id, p.txn_no from payments p
    where not exists (select 1 from ledger_entries l where l.source_type = 'payment' and l.source_id = p.id)
  union all select 'refund without ledger', r.id, r.reason from refunds r
    where not exists (select 1 from ledger_entries l where l.source_type = 'refund' and l.source_id = r.id)
  union all select 'expense without ledger', e.id, e.voucher_no from expenses e
    where not exists (select 1 from ledger_entries l where l.source_type = 'expense' and l.source_id = e.id)
  union all select 'income without ledger', i.id, i.category from income_transactions i
    where not exists (select 1 from ledger_entries l where l.source_type = 'income' and l.source_id = i.id)
  union all select 'settlement without ledger', s.id, s.doctor_id::text from commission_settlements s
    where not exists (select 1 from ledger_entries l where l.source_type = 'commission_settlement' and l.source_id = s.id)
  union all select 'ledger without source', l.source_id, l.source_type from ledger_entries l
    where not exists (select 1 from payments where id = l.source_id) and not exists (select 1 from refunds where id = l.source_id)
      and not exists (select 1 from expenses where id = l.source_id) and not exists (select 1 from income_transactions where id = l.source_id)
      and not exists (select 1 from commission_settlements where id = l.source_id) $$;

-- ---------- who may call what ----------
revoke all on all functions in schema public from public, anon;
grant execute on function current_lab(), has_perm(text), bd_today() to authenticated;
grant execute on function create_lab(text,text), admin_set_staff(uuid,text,text,text,boolean),
  create_token(text,uuid[],uuid,jsonb,uuid,numeric,uuid,text,numeric,text),
  record_payment(uuid,uuid,text,numeric,text,text), record_refund(uuid,numeric,text,text),
  settle_commission(uuid,uuid,numeric,text), record_expense(date,uuid,text,numeric,uuid,text,text,text,text),
  record_income(date,text,text,numeric,uuid,text,text), save_result(uuid,jsonb,text), advance_item(uuid,text),
  amend_result(uuid,text,jsonb,text), cashbook(date), reconcile() to authenticated;
grant select on patient_dues, doctor_commission_balance to authenticated;
