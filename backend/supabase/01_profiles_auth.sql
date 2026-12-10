-- ResQ Supabase Setup: Step 1 (Free Email OTP Auth + Complete User Profiles)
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
alter table public.profiles add column if not exists role_detail text not null default '';
alter table public.profiles add column if not exists avatar_url text not null default '';
alter table public.profiles add column if not exists email_verified boolean not null default false;
alter table public.profiles add column if not exists emergency_alerts boolean not null default true;
alter table public.profiles add column if not exists nearby_alerts boolean not null default true;
alter table public.profiles add column if not exists shelter_updates boolean not null default true;
alter table public.profiles add column if not exists preferred_language text not null default 'en';
alter table public.profiles add column if not exists dark_mode boolean not null default false;

create index if not exists idx_profiles_role on public.profiles (role);

-- 2. Automatically keep updated_at current on profile edits
create or replace function public.set_profiles_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
before update on public.profiles
for each row execute function public.set_profiles_updated_at();

-- 3. Auto-create or sync profile row when a user registers or verifies Email OTP
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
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
    requested_role,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'role_detail'), ''), ''),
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
        role_detail = excluded.role_detail,
        email_verified = (public.profiles.email_verified or excluded.email_verified);

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert or update of email_confirmed_at on auth.users
for each row execute function public.handle_new_user();

-- 4. Grant Data API access & Row Level Security: users can read and update only their own profile
grant usage on schema public to anon, authenticated;
grant select, insert, update on table public.profiles to authenticated;

alter table public.profiles enable row level security;

drop policy if exists "Users can view own profile" on public.profiles;
create policy "Users can view own profile"
on public.profiles
for select
to authenticated
using (auth.uid() = id);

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

-- 5. Storage bucket for user profile pictures (`avatars/<uid>/...`)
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
