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
