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
