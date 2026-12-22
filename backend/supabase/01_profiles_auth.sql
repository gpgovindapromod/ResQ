-- ResQ Supabase Setup: Step 1 (Free Email OTP Auth + Complete User Profiles + Hardened RBAC)
-- Safe to re-run cleanly in Supabase Dashboard -> SQL Editor.

-- 1. Profiles table linked 1-to-1 with Supabase Auth users
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  email text not null default '',
  phone text not null default '',
  contact text not null default '',
  area text not null default 'Thevally, Kollam',
  emergency_contact text not null default '',
  blood_group text not null default 'Unknown',
  role text not null default 'citizen'
    check (role in ('citizen', 'volunteer', 'ngo', 'authority', 'donor')),
  requested_role text not null default ''
    check (requested_role in ('', 'citizen', 'volunteer', 'ngo', 'authority', 'donor')),
  account_status text not null default 'active'
    check (account_status in ('active', 'pending', 'rejected', 'suspended')),
  verification_status text not null default 'not_required'
    check (verification_status in ('not_required', 'pending', 'verified', 'rejected')),
  organization_id uuid,
  verified_by uuid references auth.users(id) on delete set null,
  verified_at timestamptz,
  role_detail text not null default '',
  avatar_url text not null default '',
  email_verified boolean not null default false,
  location_sharing boolean not null default true,
  emergency_alerts boolean not null default true,
  nearby_alerts boolean not null default true,
  shelter_updates boolean not null default true,
  preferred_language text not null default 'en',
  dark_mode boolean not null default false,
  offline_data boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Idempotent column upgrades if table already existed from an earlier run
alter table public.profiles add column if not exists email text not null default '';
alter table public.profiles add column if not exists phone text not null default '';
alter table public.profiles add column if not exists emergency_contact text not null default '';
alter table public.profiles add column if not exists blood_group text not null default 'Unknown';
alter table public.profiles add column if not exists requested_role text not null default '';
alter table public.profiles add column if not exists account_status text not null default 'active';
alter table public.profiles add column if not exists verification_status text not null default 'not_required';
alter table public.profiles add column if not exists organization_id uuid;
alter table public.profiles add column if not exists verified_by uuid references auth.users(id) on delete set null;
alter table public.profiles add column if not exists verified_at timestamptz;
alter table public.profiles add column if not exists role_detail text not null default '';
alter table public.profiles add column if not exists avatar_url text not null default '';
alter table public.profiles add column if not exists email_verified boolean not null default false;
alter table public.profiles add column if not exists emergency_alerts boolean not null default true;
alter table public.profiles add column if not exists nearby_alerts boolean not null default true;
alter table public.profiles add column if not exists shelter_updates boolean not null default true;
alter table public.profiles add column if not exists preferred_language text not null default 'en';
alter table public.profiles add column if not exists dark_mode boolean not null default false;

create index if not exists idx_profiles_role on public.profiles (role);
create index if not exists idx_profiles_verification_status on public.profiles (verification_status);
create index if not exists idx_profiles_account_status on public.profiles (account_status);
create index if not exists idx_profiles_org on public.profiles (organization_id);

-- 2. Verification queue for Volunteer, NGO, and Authority applications
-- Note: widens check constraint idempotently to cover 'volunteer', 'ngo', 'authority'.
create table if not exists public.role_verification_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  requested_role text not null check (requested_role in ('volunteer', 'ngo', 'authority')),
  organization_name text not null default '',
  jurisdiction_or_reg_no text not null default '',
  supporting_notes text not null default '',
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reviewer_note text not null default '',
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Upgrade earlier check constraint if table existed with ('ngo', 'authority') only
do $$
declare
  cname text;
begin
  select c.conname into cname
  from pg_constraint c
  join pg_class t on c.conrelid = t.oid
  join pg_namespace n on t.relnamespace = n.oid
  where n.nspname = 'public'
    and t.relname = 'role_verification_requests'
    and c.contype = 'c'
    and pg_get_constraintdef(c.oid) like '%requested_role%';
  if cname is not null then
    execute format('alter table public.role_verification_requests drop constraint %I', cname);
  end if;
  alter table public.role_verification_requests
    add constraint chk_role_verification_requested_role
    check (requested_role in ('volunteer', 'ngo', 'authority'));
exception when duplicate_object then
  null;
end $$;

create unique index if not exists ux_role_verif_pending_user
  on public.role_verification_requests (user_id)
  where (status = 'pending');

create index if not exists idx_role_verif_status
  on public.role_verification_requests (status, created_at desc);

-- 3. Automatically keep updated_at current on edits
create or replace function public.set_profiles_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

revoke all on function public.set_profiles_updated_at() from public, anon, authenticated;

drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
before update on public.profiles
for each row execute function public.set_profiles_updated_at();

drop trigger if exists trg_role_verif_updated_at on public.role_verification_requests;
create trigger trg_role_verif_updated_at
before update on public.role_verification_requests
for each row execute function public.set_profiles_updated_at();

-- 4. Security guard trigger: block ANY client-side role, account_status, or verification spoofing
create or replace function public.protect_profile_security_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  is_trusted boolean;
begin
  is_trusted :=
    coalesce(auth.jwt() ->> 'role', '') = 'service_role'
    or (
      coalesce(auth.jwt() ->> 'role', '') = ''
      and session_user in ('postgres', 'supabase_admin', 'supabase_auth_admin', 'cli_login_postgres')
    )
    or current_setting('resq.trusted_role_change', true) = 'on';

  if is_trusted then
    return new;
  end if;

  if tg_op = 'INSERT' then
    -- Public registration can only create active 'citizen' or 'donor' profiles.
    -- Requests for 'volunteer', 'ngo', or 'authority' start as citizen + pending verification.
    if new.role in ('volunteer', 'ngo', 'authority') then
      new.requested_role := new.role;
      new.role := 'citizen';
      new.verification_status := 'pending';
      new.account_status := 'pending';
    else
      if new.role not in ('citizen', 'donor') then
        new.role := 'citizen';
      end if;
      new.verification_status := 'not_required';
      new.account_status := 'active';
    end if;
    new.organization_id := null;
    new.email_verified := false;
    new.verified_by := null;
    new.verified_at := null;
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if old.account_status = 'suspended' then
      raise exception 'Suspended accounts cannot modify profile data'
        using errcode = '42501';
    end if;

    if new.role is distinct from old.role
       or new.account_status is distinct from old.account_status
       or new.verification_status is distinct from old.verification_status
       or new.organization_id is distinct from old.organization_id
       or new.email_verified is distinct from old.email_verified
       or new.verified_by is distinct from old.verified_by
       or new.verified_at is distinct from old.verified_at then
      raise exception 'Cannot directly modify protected role, status, or verification fields'
        using errcode = '42501';
    end if;

    return new;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_protect_profile_security_fields on public.profiles;
create trigger trg_protect_profile_security_fields
before insert or update on public.profiles
for each row execute function public.protect_profile_security_fields();

revoke all on function public.protect_profile_security_fields() from public, anon, authenticated;

-- 5. Auto-create or sync profile row when a user registers or verifies Email OTP
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  req_role text;
  effective_role text;
  verif_status text;
  acct_status text;
  clean_role_detail text;
begin
  perform set_config('resq.trusted_role_change', 'on', true);

  req_role := coalesce(new.raw_user_meta_data ->> 'role', 'citizen');
  if req_role not in ('citizen', 'volunteer', 'ngo', 'authority', 'donor') then
    req_role := 'citizen';
  end if;

  if req_role in ('volunteer', 'ngo', 'authority') then
    -- Volunteer, NGO, and Authority registrations start as citizen + pending verification.
    effective_role := 'citizen';
    verif_status := 'pending';
    acct_status := 'pending';
  else
    effective_role := req_role;
    verif_status := 'not_required';
    acct_status := 'active';
  end if;

  clean_role_detail := coalesce(nullif(trim(new.raw_user_meta_data ->> 'role_detail'), ''), '');

  insert into public.profiles (
    id,
    full_name,
    email,
    phone,
    contact,
    area,
    emergency_contact,
    blood_group,
    role,
    requested_role,
    account_status,
    verification_status,
    role_detail,
    email_verified
  )
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), 'ResQ User'),
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'email'), ''), coalesce(new.email, '')),
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'phone'), ''), ''),
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'contact'), ''), coalesce(new.email, '')),
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'area'), ''), 'Thevally, Kollam'),
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'emergency_contact'), ''), ''),
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'blood_group'), ''), 'Unknown'),
    effective_role,
    case when req_role in ('volunteer', 'ngo', 'authority') then req_role else '' end,
    acct_status,
    verif_status,
    clean_role_detail,
    (new.email_confirmed_at is not null)
  )
  on conflict (id) do update
    set full_name = case
          when nullif(trim(public.profiles.full_name), '') is not null
               and public.profiles.full_name <> 'ResQ User'
            then public.profiles.full_name
          else excluded.full_name
        end,
        email = coalesce(nullif(trim(public.profiles.email), ''), excluded.email),
        phone = coalesce(nullif(trim(public.profiles.phone), ''), excluded.phone),
        contact = coalesce(nullif(trim(public.profiles.contact), ''), excluded.contact),
        area = case
          when nullif(trim(public.profiles.area), '') is not null
               and public.profiles.area <> 'Thevally, Kollam'
            then public.profiles.area
          else coalesce(nullif(trim(excluded.area), ''), public.profiles.area)
        end,
        emergency_contact = coalesce(
          nullif(trim(public.profiles.emergency_contact), ''),
          excluded.emergency_contact
        ),
        blood_group = case
          when nullif(trim(public.profiles.blood_group), '') is not null
               and public.profiles.blood_group <> 'Unknown'
            then public.profiles.blood_group
          else coalesce(nullif(trim(excluded.blood_group), ''), public.profiles.blood_group)
        end,
        role_detail = coalesce(
          nullif(trim(public.profiles.role_detail), ''),
          excluded.role_detail
        ),
        email_verified = (public.profiles.email_verified or excluded.email_verified);

  if req_role in ('volunteer', 'ngo', 'authority') then
    insert into public.role_verification_requests (
      user_id,
      requested_role,
      organization_name,
      supporting_notes,
      status
    )
    values (
      new.id,
      req_role,
      clean_role_detail,
      'Requested during ResQ signup',
      'pending'
    )
    on conflict (user_id) where (status = 'pending') do update
      set requested_role = excluded.requested_role,
          organization_name = coalesce(nullif(excluded.organization_name, ''), public.role_verification_requests.organization_name);
  end if;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert or update of email_confirmed_at on auth.users
for each row execute function public.handle_new_user();

revoke all on function public.handle_new_user() from public, anon, authenticated;

-- 6. Grant Data API access & Row Level Security
grant usage on schema public to anon, authenticated;
grant select, insert, update on table public.profiles to authenticated;
grant select, insert on table public.role_verification_requests to authenticated;

alter table public.profiles enable row level security;
alter table public.role_verification_requests enable row level security;

drop policy if exists "Users can view own profile" on public.profiles;
create policy "Users can view own profile"
on public.profiles
for select
to authenticated
using (
  auth.uid() = id
  or exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'authority'
      and p.account_status = 'active'
      and p.verification_status = 'verified'
  )
);

drop policy if exists "Users can insert own profile" on public.profiles;
create policy "Users can insert own profile"
on public.profiles
for insert
to authenticated
with check (
  auth.uid() = id
  and role in ('citizen', 'donor')
  and account_status in ('active', 'pending')
  and email_verified = false
  and verification_status in ('not_required', 'pending')
  and organization_id is null
  and verified_by is null
  and verified_at is null
);

drop policy if exists "Users can update own profile" on public.profiles;
create policy "Users can update own profile"
on public.profiles
for update
to authenticated
using (
  auth.uid() = id
  and account_status <> 'suspended'
)
with check (
  auth.uid() = id
  and account_status <> 'suspended'
);

drop policy if exists "Users view own role requests and verified authorities view all" on public.role_verification_requests;
create policy "Users view own role requests and verified authorities view all"
on public.role_verification_requests
for select
to authenticated
using (
  auth.uid() = user_id
  or exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'authority'
      and p.account_status = 'active'
      and p.verification_status = 'verified'
  )
);

drop policy if exists "Users can submit pending role verification request" on public.role_verification_requests;
create policy "Users can submit pending role verification request"
on public.role_verification_requests
for insert
to authenticated
with check (
  auth.uid() = user_id
  and status = 'pending'
  and reviewed_by is null
  and reviewed_at is null
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.account_status <> 'suspended'
  )
);

-- 7. Storage bucket for user profile pictures (`avatars/<uid>/...`)
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do nothing;

drop policy if exists "Public read access for avatars" on storage.objects;
create policy "Public read access for avatars"
on storage.objects
for select
to public
using (bucket_id = 'avatars');

drop policy if exists "Users can upload own avatar" on storage.objects;
create policy "Users can upload own avatar"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "Users can update own avatar" on storage.objects;
create policy "Users can update own avatar"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
)
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "Users can delete own avatar" on storage.objects;
create policy "Users can delete own avatar"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
);
