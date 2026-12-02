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
