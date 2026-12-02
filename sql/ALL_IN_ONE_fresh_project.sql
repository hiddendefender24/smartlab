-- ================= 001_schema.sql =================
-- Smart Lab Manager: 001 schema (multi-lab). Every business table carries lab_id.
create extension if not exists pgcrypto;

create table labs (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  address text, phone text,
  commission_enabled boolean not null default false,   -- OFF until the lab verifies legality
  separate_verifier boolean not null default true,     -- verifier must differ from data-entry user
  created_at timestamptz not null default now()
);

create table role_permissions (
  role text not null check (role in ('admin','receptionist','lab_tech','verifier','signatory','accountant')),
  permission text not null,
  primary key (role, permission)
);

create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  lab_id uuid not null references labs(id),
  full_name text not null,
  designation text,
  role text not null check (role in ('admin','receptionist','lab_tech','verifier','signatory','accountant')),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create index on profiles (lab_id);

-- helpers used by defaults, RLS and RPCs
create function current_lab() returns uuid
language sql stable security definer set search_path = public as
$$ select lab_id from profiles where id = auth.uid() and is_active $$;

create function has_perm(p text) returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from profiles pr join role_permissions rp on rp.role = pr.role
                  where pr.id = auth.uid() and pr.is_active and rp.permission = p) $$;

create function bd_today() returns date language sql stable as
$$ select (now() at time zone 'Asia/Dhaka')::date $$;

create table counters (
  lab_id uuid not null references labs(id),
  key text not null,
  last int not null default 0,
  primary key (lab_id, key)
);

create function next_seq(p_lab uuid, p_key text) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into counters (lab_id, key, last) values (p_lab, p_key, 1)
  on conflict (lab_id, key) do update set last = counters.last + 1
  returning last into n;
  return n;
end $$;

-- ===== master data =====
create table doctors (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null default current_lab() references labs(id),
  doctor_code text,
  full_name text not null,
  specialty text, workplace text, mobile text,
  commission_mode text not null default 'percent' check (commission_mode in ('percent','fixed')),
  commission_value numeric(12,2) not null default 0 check (commission_value >= 0),
  commission_basis text not null default 'after_discount' check (commission_basis in ('before_discount','after_discount')),
  commission_trigger text not null default 'billing' check (commission_trigger in ('billing','release')),
  is_active boolean not null default true,
  unique (lab_id, doctor_code)
);

create table patients (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null default current_lab() references labs(id),
  patient_code text,
  full_name text not null,
  age_value int not null check (age_value >= 0),
  age_unit text not null check (age_unit in ('year','month','day')),
  gender text not null check (gender in ('male','female','other')),
  mobile text, address text,
  referring_doctor_id uuid references doctors(id),
  clinical_notes text,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (lab_id, patient_code)
);
create index on patients (lab_id, mobile);
create index on patients using gin (to_tsvector('simple', full_name));

create table test_categories (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null default current_lab() references labs(id),
  name_en text not null, name_bn text not null
);

create table report_templates (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null default current_lab() references labs(id),
  name text not null,
  params jsonb not null default '[]',   -- [{n,u,lo,hi,me}] unit/range/method are entered by qualified staff
  unique (lab_id, name)
);

create table tests (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null default current_lab() references labs(id),
  test_code text not null,
  name_en text not null, name_bn text not null,
  category_id uuid references test_categories(id),
  template_id uuid references report_templates(id),
  standard_price numeric(12,2) not null check (standard_price >= 0),
  internal_cost numeric(12,2) check (internal_cost >= 0),
  sample_type text, collection_instructions text, turnaround_hours int,
  is_active boolean not null default true,
  unique (lab_id, test_code)
);

create table doctor_test_commissions (
  lab_id uuid not null default current_lab() references labs(id),
  doctor_id uuid not null references doctors(id),
  test_id uuid not null references tests(id),
  is_eligible boolean not null default true,
  mode text check (mode in ('percent','fixed')),
  value numeric(12,2) check (value >= 0),
  primary key (doctor_id, test_id)
);

create table financial_accounts (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null default current_lab() references labs(id),
  name text not null,
  type text not null check (type in ('cash','bank','mobile')),
  opening_balance numeric(14,2) not null default 0,
  unique (lab_id, name)
);

create table expense_categories (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null default current_lab() references labs(id),
  name text not null,
  is_active boolean not null default true,
  unique (lab_id, name)
);

-- ===== visits, billing =====
create table tokens (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  token_no text not null,
  token_date date not null default bd_today(),
  patient_id uuid not null references patients(id),
  doctor_id uuid references doctors(id),
  status text not null default 'active' check (status in ('active','cancelled')),
  idempotency_key text not null,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (lab_id, token_no),
  unique (lab_id, idempotency_key)
);
create index on tokens (lab_id, token_date);

create table token_items (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  token_id uuid not null references tokens(id),
  test_id uuid not null references tests(id),
  price_snapshot numeric(12,2) not null,
  cost_snapshot numeric(12,2),
  workflow_status text not null default 'Pending' check (workflow_status in
    ('Pending','Sample Collected','Processing','Result Entered','Verified','Authorized','Released')),
  unique (token_id, test_id)
);
create index on token_items (token_id);

create table bills (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  token_id uuid not null unique references tokens(id),
  gross_amount numeric(12,2) not null check (gross_amount >= 0),
  discount_amount numeric(12,2) not null default 0 check (discount_amount >= 0),
  net_amount numeric(12,2) generated always as (gross_amount - discount_amount) stored,
  check (discount_amount <= gross_amount)
);

create table payments (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  txn_no text not null,
  bill_id uuid not null references bills(id),
  patient_id uuid not null references patients(id),
  account_id uuid not null references financial_accounts(id),
  method text not null,
  amount numeric(12,2) not null check (amount > 0),
  reference_no text,
  idempotency_key text not null,
  recorded_by uuid default auth.uid(),
  paid_at timestamptz not null default now(),
  unique (lab_id, txn_no),
  unique (lab_id, idempotency_key)
);
create index on payments (bill_id);

create table refunds (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  payment_id uuid not null references payments(id),
  amount numeric(12,2) not null check (amount > 0),
  reason text not null,
  idempotency_key text not null,
  recorded_by uuid default auth.uid(),
  refunded_at timestamptz not null default now(),
  unique (lab_id, idempotency_key)
);

-- ===== commission =====
create table commission_entries (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  doctor_id uuid not null references doctors(id),
  token_id uuid not null references tokens(id),
  token_item_id uuid references token_items(id),
  entry_type text not null check (entry_type in ('accrual','adjustment','reversal')),
  eligible_amount numeric(12,2) not null,
  rate_mode text not null, rate_value numeric(12,2) not null,   -- snapshot at transaction time
  amount numeric(12,2) not null,
  created_at timestamptz not null default now()
);
create unique index commission_one_accrual on commission_entries (token_item_id) where entry_type = 'accrual';
create index on commission_entries (doctor_id);

create table commission_settlements (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  doctor_id uuid not null references doctors(id),
  account_id uuid not null references financial_accounts(id),
  amount numeric(12,2) not null check (amount > 0),
  idempotency_key text not null,
  paid_by uuid default auth.uid(),
  paid_at timestamptz not null default now(),
  unique (lab_id, idempotency_key)
);

-- ===== other income / expense, ledger =====
create table expenses (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  expense_date date not null,
  category_id uuid references expense_categories(id),
  description text,
  amount numeric(12,2) not null check (amount > 0),
  account_id uuid not null references financial_accounts(id),
  vendor text, voucher_no text, attachment_path text,
  idempotency_key text not null,
  recorded_by uuid default auth.uid(),
  unique (lab_id, idempotency_key)
);

create table income_transactions (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  income_date date not null,
  category text not null, description text,
  amount numeric(12,2) not null check (amount > 0),
  account_id uuid not null references financial_accounts(id),
  reference text,
  idempotency_key text not null,
  recorded_by uuid default auth.uid(),
  unique (lab_id, idempotency_key)
);

create table ledger_entries (   -- append-only; single source for cashbook, bank, mobile statements
  id bigserial primary key,
  lab_id uuid not null references labs(id),
  entry_date date not null,
  account_id uuid not null references financial_accounts(id),
  direction text not null check (direction in ('in','out')),
  amount numeric(14,2) not null check (amount > 0),
  source_type text not null check (source_type in ('payment','refund','expense','income','commission_settlement')),
  source_id uuid not null,
  created_at timestamptz not null default now(),
  unique (lab_id, source_type, source_id, direction)
);
create index on ledger_entries (lab_id, account_id, entry_date);

-- ===== results =====
create table test_results (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  token_item_id uuid not null unique references token_items(id),
  result_values jsonb not null default '[]',   -- [{n,v,u,lo,hi,me}]
  remarks text,
  entered_by uuid,
  signatory_name text,
  amend_reason text,
  updated_at timestamptz not null default now()
);

create table report_versions (   -- immutable snapshots taken at every release
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id),
  result_id uuid not null references test_results(id),
  version_no int not null,
  result_values jsonb not null,
  remarks text,
  signatory_name text,
  amendment_reason text,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (result_id, version_no)
);

create table audit_logs (
  id bigserial primary key,
  lab_id uuid,
  actor_id uuid,
  action text not null,
  table_name text, record_id text,
  old_data jsonb, new_data jsonb,
  created_at timestamptz not null default now()
);
create index on audit_logs (lab_id, created_at desc);

-- ===== triggers =====
create function set_codes() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'patients' and new.patient_code is null then
    new.patient_code := 'PT-' || lpad(next_seq(new.lab_id, 'patient')::text, 6, '0');
  elsif tg_table_name = 'doctors' and new.doctor_code is null then
    new.doctor_code := 'DR-' || lpad(next_seq(new.lab_id, 'doctor')::text, 4, '0');
  end if;
  return new;
end $$;
create trigger patients_code before insert on patients for each row execute function set_codes();
create trigger doctors_code before insert on doctors for each row execute function set_codes();

create function no_change() returns trigger language plpgsql as
$$ begin raise exception '% is append-only', tg_table_name; end $$;
create trigger ledger_immutable before update or delete on ledger_entries for each row execute function no_change();
create trigger report_versions_immutable before update or delete on report_versions for each row execute function no_change();
create trigger audit_immutable before update or delete on audit_logs for each row execute function no_change();

create function audit_row() returns trigger language plpgsql security definer set search_path = public as $$
declare o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
        n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
begin
  insert into audit_logs (lab_id, actor_id, action, table_name, record_id, old_data, new_data)
  values (coalesce(n->>'lab_id', o->>'lab_id')::uuid, auth.uid(), tg_op, tg_table_name,
          coalesce(n->>'id', o->>'id'), o, n);
  return null;
end $$;

do $$ declare t text; begin
  foreach t in array array['patients','doctors','tests','report_templates','doctor_test_commissions','tokens','token_items',
    'bills','payments','refunds','commission_entries','commission_settlements','expenses','income_transactions',
    'test_results','profiles','financial_accounts'] loop
    execute format('create trigger %I after insert or update or delete on %I for each row execute function audit_row()', t || '_audit', t);
  end loop;
end $$;

-- ================= 002_security.sql =================
-- Smart Lab Manager: 002 permissions + Row Level Security.
-- Rule: reads are filtered by lab + permission. Financial, billing, workflow and result tables
-- have NO direct write policy: they change only through the RPC functions in 003.

insert into role_permissions (role, permission) values
 ('admin','patient.read'),('admin','patient.write'),('admin','catalog.write'),('admin','doctor.write'),
 ('admin','token.create'),('admin','payment.record'),('admin','refund.record'),('admin','sample.handle'),
 ('admin','result.read'),('admin','result.enter'),('admin','result.verify'),('admin','result.authorize'),
 ('admin','result.release'),('admin','result.amend'),('admin','finance.read'),('admin','expense.write'),
 ('admin','commission.read'),('admin','commission.settle'),('admin','user.manage'),('admin','settings.manage'),('admin','audit.read'),
 ('receptionist','patient.read'),('receptionist','patient.write'),('receptionist','token.create'),
 ('receptionist','payment.record'),('receptionist','sample.handle'),
 ('lab_tech','patient.read'),('lab_tech','sample.handle'),('lab_tech','result.read'),('lab_tech','result.enter'),
 ('verifier','patient.read'),('verifier','result.read'),('verifier','result.verify'),
 ('signatory','patient.read'),('signatory','result.read'),('signatory','result.authorize'),
 ('signatory','result.release'),('signatory','result.amend'),
 ('accountant','patient.read'),('accountant','payment.record'),('accountant','refund.record'),
 ('accountant','finance.read'),('accountant','expense.write'),('accountant','commission.read'),('accountant','commission.settle')
on conflict do nothing;

do $$ declare t text; begin
  foreach t in array array['labs','role_permissions','profiles','counters','doctors','patients','test_categories','report_templates',
    'tests','doctor_test_commissions','financial_accounts','expense_categories','tokens','token_items','bills','payments','refunds',
    'commission_entries','commission_settlements','expenses','income_transactions','ledger_entries','test_results',
    'report_versions','audit_logs'] loop
    execute format('alter table %I enable row level security', t);
  end loop;
end $$;

-- reads
create policy labs_read on labs for select to authenticated using (id = current_lab());
create policy labs_update on labs for update to authenticated
  using (id = current_lab() and has_perm('settings.manage')) with check (id = current_lab());
create policy rp_read on role_permissions for select to authenticated using (true);
create policy profiles_read on profiles for select to authenticated
  using (id = auth.uid() or (lab_id = current_lab() and has_perm('user.manage')));

do $$ declare r text[]; begin
  foreach r slice 1 in array array[
    ['patients',               'has_perm(''patient.read'')'],
    ['tokens',                 'has_perm(''patient.read'')'],
    ['token_items',            'has_perm(''patient.read'')'],
    ['bills',                  'has_perm(''patient.read'')'],
    ['doctors',                'true'],
    ['tests',                  'true'],
    ['test_categories',        'true'],
    ['report_templates',       'true'],
    ['doctor_test_commissions','has_perm(''commission.read'')'],
    ['commission_entries',     'has_perm(''commission.read'')'],
    ['commission_settlements', 'has_perm(''commission.read'')'],
    ['test_results',           'has_perm(''result.read'')'],
    ['report_versions',        'has_perm(''result.read'')'],
    ['financial_accounts',     'has_perm(''finance.read'') or has_perm(''payment.record'')'],
    ['payments',               'has_perm(''finance.read'') or has_perm(''payment.record'')'],
    ['refunds',                'has_perm(''finance.read'')'],
    ['ledger_entries',         'has_perm(''finance.read'')'],
    ['expense_categories',     'has_perm(''finance.read'') or has_perm(''expense.write'')'],
    ['expenses',               'has_perm(''finance.read'')'],
    ['income_transactions',    'has_perm(''finance.read'')'],
    ['audit_logs',             'has_perm(''audit.read'')']
  ] loop
    execute format('create policy %I on %I for select to authenticated using (lab_id = current_lab() and (%s))',
                   r[1] || '_read', r[1], r[2]);
  end loop;
end $$;

-- direct writes: master data only (no delete: deactivate instead)
do $$ declare r text[]; begin
  foreach r slice 1 in array array[
    ['patients','patient.write'],['doctors','doctor.write'],['doctor_test_commissions','doctor.write'],
    ['tests','catalog.write'],['test_categories','catalog.write'],['report_templates','catalog.write'],
    ['expense_categories','settings.manage'],['financial_accounts','settings.manage']
  ] loop
    execute format('create policy %I on %I for insert to authenticated with check (lab_id = current_lab() and has_perm(%L))',
                   r[1] || '_ins', r[1], r[2]);
    execute format('create policy %I on %I for update to authenticated using (lab_id = current_lab() and has_perm(%L)) with check (lab_id = current_lab())',
                   r[1] || '_upd', r[1], r[2]);
  end loop;
end $$;

-- the anon role gets nothing
revoke all on all tables in schema public from anon;

-- ================= 003_functions.sql =================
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

-- ================= 004_logo.sql =================
-- Smart Lab Manager: 004 lab logo (stored as a small data URL, resized in the browser)
alter table labs add column if not exists logo text;

-- ================= 005_approval.sql =================
-- Smart Lab Manager: 005 self-registration with approval. Run after 001-004.
-- New labs start as 'pending'. A pending, suspended or expired lab gets NO data access
-- because current_lab() and has_perm() return null/false for it, so every RLS policy denies.
alter table labs add column if not exists status text not null default 'active'
  check (status in ('pending','active','suspended'));
alter table labs alter column status set default 'pending';      -- existing labs stay 'active'
alter table labs add column if not exists valid_until date;      -- optional subscription end date

-- a lab admin may edit lab details but never status / valid_until
revoke update on labs from authenticated;
grant update (name, address, phone, logo, commission_enabled, separate_verifier) on labs to authenticated;

create or replace function current_lab() returns uuid
language sql stable security definer set search_path = public as $$
  select p.lab_id from profiles p join labs l on l.id = p.lab_id
  where p.id = auth.uid() and p.is_active and l.status = 'active'
    and (l.valid_until is null or l.valid_until >= bd_today()) $$;

create or replace function has_perm(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles pr join labs l on l.id = pr.lab_id join role_permissions rp on rp.role = pr.role
                 where pr.id = auth.uid() and pr.is_active and l.status = 'active'
                   and (l.valid_until is null or l.valid_until >= bd_today()) and rp.permission = p) $$;

create table if not exists platform_admins (user_id uuid primary key references auth.users(id) on delete cascade);
alter table platform_admins enable row level security;           -- no policies: only the functions below read it

create function is_platform_admin() returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from platform_admins where user_id = auth.uid()) $$;

create function my_lab_status() returns table (lab_name text, status text, valid_until date)
language sql stable security definer set search_path = public as $$
  select l.name,
         case when l.status = 'active' and l.valid_until is not null and l.valid_until < bd_today() then 'expired' else l.status end,
         l.valid_until
  from profiles p join labs l on l.id = p.lab_id where p.id = auth.uid() $$;

create function platform_labs()
returns table (id uuid, name text, address text, phone text, status text, valid_until date, created_at timestamptz, admin_name text, admin_email text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'not allowed'; end if;
  return query
    select l.id, l.name, l.address, l.phone, l.status, l.valid_until, l.created_at, a.full_name, u.email::text
    from labs l
    left join lateral (select pr.id, pr.full_name from profiles pr where pr.lab_id = l.id and pr.role = 'admin' order by pr.created_at limit 1) a on true
    left join auth.users u on u.id = a.id
    order by l.created_at desc;
end $$;

create function platform_set_lab(p_lab uuid, p_status text, p_valid_until date default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_platform_admin() then raise exception 'not allowed'; end if;
  if p_status not in ('pending','active','suspended') then raise exception 'invalid status'; end if;
  update labs set status = p_status, valid_until = p_valid_until where id = p_lab;
  if not found then raise exception 'lab not found'; end if;
end $$;

revoke all on function is_platform_admin(), my_lab_status(), platform_labs(), platform_set_lab(uuid,text,date) from public, anon;
grant execute on function is_platform_admin(), my_lab_status(), platform_labs(), platform_set_lab(uuid,text,date) to authenticated;

-- Make YOURSELF the platform owner once (replace the email), in the SQL editor:
--   insert into platform_admins select id from auth.users where email = 'you@example.com';

-- ================= 006_default_tests.sql =================
-- Smart Lab Manager: 006 default test list. Run once, after 001-005.
-- Every NEW lab gets these tests automatically; existing labs can import them with one button.
-- Prices are sample starting prices: each lab edits its own copy in the Catalog tab. Names and prices here
-- do not affect any lab after it has been copied. Bangla name starts equal to the English name.
create table if not exists default_tests (
  test_code text primary key,
  name_en text not null, name_bn text not null,
  standard_price numeric(12,2) not null check (standard_price >= 0),
  sort int not null default 0
);
alter table default_tests enable row level security;      -- no policy: read only through the functions below

insert into default_tests (test_code, name_en, name_bn, standard_price, sort) values
  ('2HFBS', '2HFBS', '2HFBS', 150, 1),
  ('ASOTITER', 'Aso Titer', 'Aso Titer', 400, 2),
  ('BLOODGP', 'Blood Gp', 'Blood Gp', 100, 3),
  ('CBC', 'CBC', 'CBC', 600, 4),
  ('CRP', 'CRP', 'CRP', 600, 5),
  ('ECG', 'ECG', 'ECG', 350, 6),
  ('HPYLORI', 'H.pylori', 'H.pylori', 700, 7),
  ('HB', 'Hb%', 'Hb%', 100, 8),
  ('HBSAG', 'HBsAg', 'HBsAg', 350, 9),
  ('HIV', 'HIV', 'HIV', 500, 10),
  ('ICTFORDENGUE', 'ICT for Dengue', 'ICT for Dengue', 350, 11),
  ('ICTMP', 'ICT MP', 'ICT MP', 400, 12),
  ('ICTSALMONELLA', 'ICT Salmonella', 'ICT Salmonella', 700, 13),
  ('ICTTB', 'ICT TB', 'ICT TB', 500, 14),
  ('IGMIGG', 'IgM/IgG', 'IgM/IgG', 450, 15),
  ('MP', 'MP', 'MP', 100, 16),
  ('NS1', 'NS1', 'NS1', 500, 17),
  ('RATEST', 'Ra test', 'Ra test', 400, 18),
  ('RBS', 'RBS', 'RBS', 150, 19),
  ('SBILIRUBIN', 'S Bilirubin', 'S Bilirubin', 300, 20),
  ('SCALCIUM', 'S calcium', 'S calcium', 400, 21),
  ('SUREA', 'S urea', 'S urea', 400, 22),
  ('SCREATININE', 'S. creatinine', 'S. creatinine', 400, 23),
  ('SGPT', 'SGPT', 'SGPT', 400, 24),
  ('STOOLRE', 'Stool RE', 'Stool RE', 300, 25),
  ('TPHA', 'TPHA', 'TPHA', 400, 26),
  ('URICACID', 'Uric Acid', 'Uric Acid', 400, 27),
  ('URINEPT', 'Urine PT', 'Urine PT', 120, 28),
  ('URINERE', 'Urine R/E', 'Urine R/E', 150, 29),
  ('VDRL', 'VDRL', 'VDRL', 400, 30),
  ('WIDAL', 'Widal', 'Widal', 450, 31)
on conflict (test_code) do nothing;

-- copies defaults into one lab; skips a test that already exists by code OR by the same English name
create or replace function _seed_default_tests(p_lab uuid) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into tests (lab_id, test_code, name_en, name_bn, standard_price)
  select p_lab, d.test_code, d.name_en, d.name_bn, d.standard_price from default_tests d
  where not exists (select 1 from tests t where t.lab_id = p_lab
                    and (t.test_code = d.test_code or lower(t.name_en) = lower(d.name_en)))
  order by d.sort;
  get diagnostics n = row_count;
  return n;
end $$;

-- button in the Catalog tab: an admin imports the default list into their own lab
create or replace function import_default_tests() returns int
language plpgsql security definer set search_path = public as $$
begin
  if current_lab() is null or not has_perm('catalog.write') then raise exception 'not allowed'; end if;
  return _seed_default_tests(current_lab());
end $$;

-- new labs now start with the default list
create or replace function create_lab(p_lab_name text, p_full_name text) returns uuid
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
  perform _seed_default_tests(l);   -- every new lab starts with the default test list
  return l;
end $$;

revoke all on function _seed_default_tests(uuid) from public, anon, authenticated;
revoke all on function import_default_tests() from public, anon;
grant execute on function import_default_tests() to authenticated;

-- ================= 007_staff.sql =================
-- Smart Lab Manager: 007 staff accounts and custom permissions. Run once, after 001-006.
-- Only a LAB'S OWN ADMIN can invite staff and change their permissions. The platform owner (platform_admins)
-- has no access to a lab's staff, patients, bills or reports. user.manage can never be granted to staff,
-- so nobody but a lab admin can add people or hand out permissions.

alter table profiles add column if not exists perms text[];     -- null = use the role's default permissions

create table if not exists staff_invites (
  id uuid primary key default gen_random_uuid(),
  lab_id uuid not null references labs(id) on delete cascade,
  email text not null,
  full_name text not null,
  role text not null check (role in ('receptionist','lab_tech','verifier','signatory','accountant')),
  designation text,
  perms text[],
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create unique index if not exists staff_invites_email on staff_invites (lower(email));
alter table staff_invites enable row level security;            -- no policies: reached only through the functions below

-- permission check now honours a person's custom list (admins always use the full admin role)
create or replace function has_perm(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from profiles pr join labs l on l.id = pr.lab_id
    where pr.id = auth.uid() and pr.is_active and l.status = 'active'
      and (l.valid_until is null or l.valid_until >= bd_today())
      and case when pr.role <> 'admin' and pr.perms is not null then p = any (pr.perms)
               else exists (select 1 from role_permissions rp where rp.role = pr.role and rp.permission = p) end) $$;

-- the caller's effective permissions (used by the app to show or hide tabs)
create or replace function my_permissions() returns text[]
language sql stable security definer set search_path = public as $$
  select case when pr.role <> 'admin' and pr.perms is not null then pr.perms
              else coalesce((select array_agg(rp.permission) from role_permissions rp where rp.role = pr.role), '{}') end
  from profiles pr join labs l on l.id = pr.lab_id
  where pr.id = auth.uid() and pr.is_active and l.status = 'active'
    and (l.valid_until is null or l.valid_until >= bd_today()) $$;

create function _lab_admin() returns uuid language sql stable security definer set search_path = public as
$$ select current_lab() where exists (select 1 from profiles where id = auth.uid() and role = 'admin' and is_active) $$;

create function _valid_perms(p text[]) returns boolean language sql stable security definer set search_path = public as $$
  select p is null or not exists (
    select 1 from unnest(p) x
    where x <> all (array(select permission from role_permissions where role = 'admin' and permission <> 'user.manage'))) $$;

create function staff_invite(p_email text, p_name text, p_role text, p_designation text default null, p_perms text[] default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_lab uuid := _lab_admin(); v_email text := lower(trim(p_email)); v_id uuid;
begin
  if v_lab is null then raise exception 'not allowed'; end if;
  if v_email !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$' then raise exception 'invalid email'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'name required'; end if;
  if p_role not in ('receptionist','lab_tech','verifier','signatory','accountant') then raise exception 'invalid role'; end if;
  if not _valid_perms(p_perms) then raise exception 'invalid permission'; end if;
  if exists (select 1 from auth.users u join profiles pr on pr.id = u.id where lower(u.email) = v_email) then
    raise exception 'this email already belongs to a lab'; end if;
  if exists (select 1 from staff_invites where lower(email) = v_email) then raise exception 'this email is already invited'; end if;
  insert into staff_invites (lab_id, email, full_name, role, designation, perms)
  values (v_lab, v_email, trim(p_name), p_role, nullif(trim(p_designation), ''), p_perms) returning id into v_id;
  return v_id;
end $$;

-- called by the app after login when the user has no lab yet: joins the lab that invited this (verified) email
create function claim_invite() returns boolean language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_email text; i staff_invites%rowtype;
begin
  if v_uid is null or exists (select 1 from profiles where id = v_uid) then return false; end if;
  select lower(u.email) into v_email from auth.users u where u.id = v_uid and u.email_confirmed_at is not null;
  if v_email is null then return false; end if;
  select * into i from staff_invites where lower(email) = v_email;
  if not found then return false; end if;
  insert into profiles (id, lab_id, full_name, role, designation, perms) values (v_uid, i.lab_id, i.full_name, i.role, i.designation, i.perms);
  delete from staff_invites where id = i.id;
  return true;
end $$;

create function staff_list()
returns table (kind text, id uuid, full_name text, email text, role text, designation text, is_active boolean,
               perms text[], role_defaults text[], is_self boolean)
language plpgsql stable security definer set search_path = public as $$
declare v_lab uuid := _lab_admin();
begin
  if v_lab is null then raise exception 'not allowed'; end if;
  return query
    select 'member'::text, pr.id, pr.full_name, u.email::text, pr.role, pr.designation, pr.is_active,
           case when pr.role <> 'admin' and pr.perms is not null then pr.perms
                else coalesce((select array_agg(rp.permission order by rp.permission) from role_permissions rp where rp.role = pr.role), '{}') end,
           coalesce((select array_agg(rp.permission order by rp.permission) from role_permissions rp where rp.role = pr.role), '{}'),
           pr.id = auth.uid()
    from profiles pr join auth.users u on u.id = pr.id where pr.lab_id = v_lab
    union all
    select 'invite'::text, i.id, i.full_name, i.email, i.role, i.designation, true,
           coalesce(i.perms, coalesce((select array_agg(rp.permission order by rp.permission) from role_permissions rp where rp.role = i.role), '{}')),
           coalesce((select array_agg(rp.permission order by rp.permission) from role_permissions rp where rp.role = i.role), '{}'),
           false
    from staff_invites i where i.lab_id = v_lab;
end $$;

create function staff_set_perms(p_user uuid, p_perms text[] default null) returns void
language plpgsql security definer set search_path = public as $$
declare v_lab uuid := _lab_admin();
begin
  if v_lab is null then raise exception 'not allowed'; end if;
  if not _valid_perms(p_perms) then raise exception 'invalid permission'; end if;
  update profiles set perms = p_perms where id = p_user and lab_id = v_lab and role <> 'admin';
  if not found then raise exception 'staff member not found'; end if;
end $$;

create function staff_set_active(p_user uuid, p_active boolean) returns void
language plpgsql security definer set search_path = public as $$
declare v_lab uuid := _lab_admin();
begin
  if v_lab is null then raise exception 'not allowed'; end if;
  update profiles set is_active = p_active where id = p_user and lab_id = v_lab and role <> 'admin';
  if not found then raise exception 'staff member not found'; end if;
end $$;

create function staff_cancel_invite(p_invite uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_lab uuid := _lab_admin();
begin
  if v_lab is null then raise exception 'not allowed'; end if;
  delete from staff_invites where id = p_invite and lab_id = v_lab;
end $$;

revoke all on function _lab_admin(), _valid_perms(text[]) from public, anon, authenticated;
revoke all on function staff_invite(text,text,text,text,text[]), claim_invite(), staff_list(), staff_set_perms(uuid,text[]),
  staff_set_active(uuid,boolean), staff_cancel_invite(uuid), my_permissions() from public, anon;
grant execute on function staff_invite(text,text,text,text,text[]), claim_invite(), staff_list(), staff_set_perms(uuid,text[]),
  staff_set_active(uuid,boolean), staff_cancel_invite(uuid), my_permissions() to authenticated;

