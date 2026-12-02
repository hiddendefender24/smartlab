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
