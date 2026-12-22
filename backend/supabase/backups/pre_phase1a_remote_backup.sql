-- Pre-Deployment Complete DDL & Data Recovery Snapshot
-- Remote Project: ktjrzkucdxjgkraiqoyz (gpgovindapromod's Project, ap-southeast-2, Postgres 17.12.0.002)
-- Captured via read-only metadata queries prior to Phase 1A deployment.
--
-- ============================================================================
-- NON-RECOVERABLE DATA & PLATFORM LIMITATIONS (READ CAREFULLY BEFORE USE)
-- ============================================================================
-- 1. Supabase Free Tier has NO automated daily backups, NO Point-in-Time Recovery (PITR),
--    and NO database branching (list_branches = []).
-- 2. auth.users secrets & internal auth state CANNOT be backed up or restored via client SQL:
--      * encrypted_password hashes, confirmation_token, recovery_token, email_change_token
--      * auth.sessions, auth.refresh_tokens, auth.mfa_factors, auth.audit_log_entries
--      * Non-credential metadata observed on 1 auth.users record:
--          id: 126f8fae-33e7-4331-ad0c-0db1736c25f8
--          email: govindapromod@gmail.com
--          email_confirmed_at: 2026-12-10 14:56:10.065084+00
--          raw_app_meta_data: {"provider":"email","providers":["email"]}
-- 3. Restoring original DDL assumes auth.users row 126f8fae-33e7-4331-ad0c-0db1736c25f8 still exists.
-- ============================================================================

-- 1. Restore original pre-Phase-1A public.profiles table structure if needed
create table if not exists public.profiles (
  id uuid not null,
  full_name text not null,
  email text not null default ''::text,
  phone text not null default ''::text,
  contact text not null default ''::text,
  area text not null default 'Thevally, Kollam'::text,
  emergency_contact text not null default ''::text,
  blood_group text not null default 'Unknown'::text,
  role text not null default 'citizen'::text,
  email_verified boolean not null default false,
  location_sharing boolean not null default true,
  offline_data boolean not null default true,
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now(),
  constraint profiles_pkey primary key (id),
  constraint profiles_id_fkey foreign key (id) references auth.users(id) on delete cascade,
  constraint profiles_role_check check (role = any (array['citizen'::text, 'volunteer'::text, 'ngo'::text, 'authority'::text, 'donor'::text]))
);

create index if not exists idx_profiles_role on public.profiles using btree (role);

-- 2. Restore original pre-Phase-1A functions
create or replace function public.set_profiles_updated_at()
returns trigger
language plpgsql
as $function$
begin
  new.updated_at = now();
  return new;
end;
$function$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  requested_role text;
begin
  requested_role := coalesce(new.raw_user_meta_data ->> 'role', 'citizen');
  if requested_role not in ('citizen', 'volunteer', 'ngo', 'authority', 'donor') then
    requested_role := 'citizen';
  end if;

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
    requested_role,
    (new.email_confirmed_at is not null)
  )
  on conflict (id) do update
    set full_name = excluded.full_name,
        email = excluded.email,
        phone = excluded.phone,
        contact = excluded.contact,
        area = excluded.area,
        emergency_contact = excluded.emergency_contact,
        blood_group = excluded.blood_group,
        role = excluded.role,
        email_verified = (public.profiles.email_verified or excluded.email_verified);

  return new;
end;
$function$;

-- 3. Restore original pre-Phase-1A triggers
drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
before update on public.profiles
for each row execute function public.set_profiles_updated_at();

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert or update of email_confirmed_at on auth.users
for each row execute function public.handle_new_user();

-- 4. Restore original pre-Phase-1A RLS & exact observed table grants
alter table public.profiles enable row level security;

drop policy if exists "Users can insert own profile" on public.profiles;
create policy "Users can insert own profile"
on public.profiles
for insert
to authenticated
with check (auth.uid() = id);

drop policy if exists "Users can update own profile" on public.profiles;
create policy "Users can update own profile"
on public.profiles
for update
to authenticated
using (auth.uid() = id)
with check (auth.uid() = id);

drop policy if exists "Users can view own profile" on public.profiles;
create policy "Users can view own profile"
on public.profiles
for select
to authenticated
using (auth.uid() = id);

-- Note: remote baseline carried REFERENCES/TRIGGER/TRUNCATE grants shown below from initial project defaults;
-- for security hardening after Phase 1A, revoking TRUNCATE is strongly recommended.
grant usage on schema public to anon, authenticated, service_role;
grant references, trigger, truncate on table public.profiles to anon, service_role;
grant select, insert, update, references, trigger, truncate on table public.profiles to authenticated;

-- 5. Restore exact existing public.profiles row (1 row)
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
  email_verified,
  location_sharing,
  offline_data,
  created_at,
  updated_at
)
values (
  '126f8fae-33e7-4331-ad0c-0db1736c25f8',
  'Govind A Promod',
  'govindapromod@gmail.com',
  '9496070442',
  '9496070442',
  'Kannamkodu, Vettikkavala',
  '+91 94471 67890',
  'O+',
  'volunteer',
  true,
  true,
  true,
  '2026-12-10 14:52:04.647692+00',
  '2026-12-10 15:33:20.234054+00'
)
on conflict (id) do update
  set full_name = excluded.full_name,
      email = excluded.email,
      phone = excluded.phone,
      contact = excluded.contact,
      area = excluded.area,
      emergency_contact = excluded.emergency_contact,
      blood_group = excluded.blood_group,
      role = excluded.role,
      email_verified = excluded.email_verified,
      location_sharing = excluded.location_sharing,
      offline_data = excluded.offline_data,
      updated_at = excluded.updated_at;
