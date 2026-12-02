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
