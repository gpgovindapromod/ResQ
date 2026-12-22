-- ResQ Supabase Migration 08: Disaster Alerts Lifecycle, PostGIS Targeting, FCM Outbox & Token Registry
-- Version: 08_disaster_alerts_fcm
-- Prerequisites: Run AFTER 07_shelter_management.sql.
-- Reversibility: Companion rollback script -> 08_disaster_alerts_fcm_down.sql

-- ============================================================================
-- 1. EXTEND public.alerts FOR CATEGORIES, LIFECYCLE & GEOGRAPHIC TARGETING
-- ============================================================================
alter table public.alerts add column if not exists category text not null default 'general';
alter table public.alerts add column if not exists district text not null default '';
alter table public.alerts add column if not exists coverage_type text not null default 'all';
alter table public.alerts add column if not exists target_lat double precision;
alter table public.alerts add column if not exists target_lng double precision;
alter table public.alerts add column if not exists target_radius_km double precision;
alter table public.alerts add column if not exists starts_at timestamptz not null default now();
alter table public.alerts add column if not exists cancelled_at timestamptz;
alter table public.alerts add column if not exists cancelled_by uuid references public.profiles(id) on delete set null;
alter table public.alerts add column if not exists cancellation_reason text not null default '';
alter table public.alerts add column if not exists notification_metadata jsonb not null default '{}'::jsonb;

alter table public.alerts drop constraint if exists chk_alerts_severity;
alter table public.alerts drop constraint if exists chk_alerts_publication_status;
alter table public.alerts drop constraint if exists chk_alerts_expiry_window;
alter table public.alerts drop constraint if exists chk_alerts_category;
alter table public.alerts drop constraint if exists chk_alerts_coverage_type;
alter table public.alerts drop constraint if exists chk_alerts_target_coords;

alter table public.alerts
  add constraint chk_alerts_severity
    check (severity in ('low', 'medium', 'high', 'critical', 'informational', 'warning', 'severe')),
  add constraint chk_alerts_publication_status
    check (publication_status in ('draft', 'published', 'expired', 'cancelled', 'archived')),
  add constraint chk_alerts_expiry_window
    check (expires_at is null or expires_at > starts_at),
  add constraint chk_alerts_category
    check (category in ('flood', 'landslide', 'heavy_rain', 'cyclone', 'storm', 'evacuation', 'general')),
  add constraint chk_alerts_coverage_type
    check (coverage_type in ('all', 'district', 'radius', 'polygon')),
  add constraint chk_alerts_target_coords
    check (
      (target_lat is null and target_lng is null and target_radius_km is null)
      or (
        coverage_type = 'radius'
        and target_lat is not null and target_lat between -90 and 90
        and target_lng is not null and target_lng between -180 and 180
        and target_radius_km is not null and target_radius_km between 0.1 and 500
      )
      or (
        coverage_type <> 'radius'
        and (target_lat is null or target_lat between -90 and 90)
        and (target_lng is null or target_lng between -180 and 180)
      )
    );

create index if not exists idx_alerts_active_time
  on public.alerts (publication_status, starts_at, expires_at);

create index if not exists idx_alerts_category_district
  on public.alerts (category, district, publication_status);

-- ============================================================================
-- 2. PRIVATE DEVICE PUSH TOKEN REGISTRY (PER-USER RLS)
-- ============================================================================
create table if not exists public.device_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  token text not null,
  platform text not null check (platform in ('android', 'ios', 'web')),
  device_id text not null default '',
  is_active boolean not null default true,
  last_latitude double precision check (last_latitude is null or last_latitude between -90 and 90),
  last_longitude double precision check (last_longitude is null or last_longitude between -180 and 180),
  last_district text not null default '',
  last_location extensions.geography(Point, 4326),
  invalidated_at timestamptz,
  invalidation_reason text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, token)
);

create index if not exists idx_device_push_tokens_active_user
  on public.device_push_tokens (user_id, is_active)
  where is_active = true;

create index if not exists idx_device_push_tokens_location_gist
  on public.device_push_tokens using gist (last_location);

drop trigger if exists trg_device_push_tokens_updated_at on public.device_push_tokens;
create trigger trg_device_push_tokens_updated_at
before update on public.device_push_tokens
for each row execute function public.set_updated_at();

alter table public.device_push_tokens enable row level security;

drop policy if exists "Users read own push tokens" on public.device_push_tokens;
drop policy if exists "Users insert own push tokens" on public.device_push_tokens;
drop policy if exists "Users update own push tokens" on public.device_push_tokens;
drop policy if exists "Users delete own push tokens" on public.device_push_tokens;

create policy "Users read own push tokens"
on public.device_push_tokens
for select
to authenticated
using (user_id = (select auth.uid()));

create policy "Users insert own push tokens"
on public.device_push_tokens
for insert
to authenticated
with check (
  user_id = (select auth.uid())
  and (select public.is_active_user())
);

create policy "Users update own push tokens"
on public.device_push_tokens
for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create policy "Users delete own push tokens"
on public.device_push_tokens
for delete
to authenticated
using (user_id = (select auth.uid()));

revoke all on table public.device_push_tokens from public, anon;
grant select, insert, update, delete on table public.device_push_tokens to authenticated;
grant all on table public.device_push_tokens to service_role;

-- ============================================================================
-- 3. USER NOTIFICATION PREFERENCES (PER-USER RLS)
-- ============================================================================
create table if not exists public.user_notification_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  push_enabled boolean not null default true,
  allow_critical boolean not null default true,
  allow_severe boolean not null default true,
  allow_warning boolean not null default true,
  allow_informational boolean not null default true,
  location_based_only boolean not null default false,
  categories text[] not null default array['flood','landslide','heavy_rain','cyclone','storm','evacuation','general']::text[],
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_user_notif_prefs_updated_at on public.user_notification_preferences;
create trigger trg_user_notif_prefs_updated_at
before update on public.user_notification_preferences
for each row execute function public.set_updated_at();

alter table public.user_notification_preferences enable row level security;

drop policy if exists "Users read own notification preferences" on public.user_notification_preferences;
drop policy if exists "Users upsert own notification preferences" on public.user_notification_preferences;
drop policy if exists "Users update own notification preferences" on public.user_notification_preferences;

create policy "Users read own notification preferences"
on public.user_notification_preferences
for select
to authenticated
using (user_id = (select auth.uid()));

create policy "Users upsert own notification preferences"
on public.user_notification_preferences
for insert
to authenticated
with check (user_id = (select auth.uid()));

create policy "Users update own notification preferences"
on public.user_notification_preferences
for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

revoke all on table public.user_notification_preferences from public, anon;
grant select, insert, update on table public.user_notification_preferences to authenticated;
grant all on table public.user_notification_preferences to service_role;

-- ============================================================================
-- 4. IDEMPOTENT ALERT NOTIFICATION OUTBOX & DELIVERY LOG
-- ============================================================================
create table if not exists public.alert_notification_outbox (
  id uuid primary key default gen_random_uuid(),
  alert_id uuid not null references public.alerts(id) on delete cascade,
  event_type text not null check (event_type in ('published', 'updated', 'cancelled')),
  status text not null default 'pending' check (status in ('pending', 'processing', 'sent', 'failed', 'skipped')),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  max_attempts integer not null default 5 check (max_attempts between 1 and 10),
  last_error text not null default '',
  requested_count integer not null default 0,
  accepted_count integer not null default 0,
  failed_count integer not null default 0,
  next_retry_at timestamptz not null default now(),
  processed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (alert_id, event_type)
);

create index if not exists idx_alert_outbox_pending
  on public.alert_notification_outbox (status, next_retry_at)
  where status in ('pending', 'failed');

drop trigger if exists trg_alert_outbox_updated_at on public.alert_notification_outbox;
create trigger trg_alert_outbox_updated_at
before update on public.alert_notification_outbox
for each row execute function public.set_updated_at();

alter table public.alert_notification_outbox enable row level security;

drop policy if exists "Authorities view alert outbox" on public.alert_notification_outbox;
create policy "Authorities view alert outbox"
on public.alert_notification_outbox
for select
to authenticated
using ((select public.is_verified_authority()));

revoke all on table public.alert_notification_outbox from public, anon, authenticated;
grant select on table public.alert_notification_outbox to authenticated;
grant all on table public.alert_notification_outbox to service_role;

create table if not exists public.alert_notification_deliveries (
  id uuid primary key default gen_random_uuid(),
  outbox_id uuid not null references public.alert_notification_outbox(id) on delete cascade,
  token_id uuid not null references public.device_push_tokens(id) on delete cascade,
  status text not null check (status in ('accepted', 'failed', 'invalid_token', 'skipped')),
  fcm_message_id text not null default '',
  error_code text not null default '',
  error_message text not null default '',
  attempted_at timestamptz not null default now(),
  unique (outbox_id, token_id)
);

alter table public.alert_notification_deliveries enable row level security;

drop policy if exists "Authorities view delivery summaries" on public.alert_notification_deliveries;
create policy "Authorities view delivery summaries"
on public.alert_notification_deliveries
for select
to authenticated
using ((select public.is_verified_authority()));

revoke all on table public.alert_notification_deliveries from public, anon, authenticated;
grant select (id, outbox_id, status, fcm_message_id, error_code, error_message, attempted_at)
  on table public.alert_notification_deliveries to authenticated;
grant all on table public.alert_notification_deliveries to service_role;

-- Enqueue outbox event automatically when an alert transitions to published or cancelled
create or replace function public.enqueue_alert_notification_outbox()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if tg_op = 'INSERT' and new.publication_status = 'published' then
    insert into public.alert_notification_outbox (alert_id, event_type, status)
    values (new.id, 'published', 'pending')
    on conflict (alert_id, event_type) do nothing;
  elsif tg_op = 'UPDATE' then
    if new.publication_status = 'published' and old.publication_status is distinct from 'published' then
      insert into public.alert_notification_outbox (alert_id, event_type, status)
      values (new.id, 'published', 'pending')
      on conflict (alert_id, event_type) do nothing;
    elsif new.publication_status = 'cancelled' and old.publication_status is distinct from 'cancelled' then
      insert into public.alert_notification_outbox (alert_id, event_type, status)
      values (new.id, 'cancelled', 'pending')
      on conflict (alert_id, event_type) do nothing;
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.enqueue_alert_notification_outbox() from public, anon, authenticated;

drop trigger if exists trg_alerts_enqueue_outbox on public.alerts;
create trigger trg_alerts_enqueue_outbox
after insert or update of publication_status on public.alerts
for each row execute function public.enqueue_alert_notification_outbox();

-- ============================================================================
-- 5. HARDENED ALERTS RLS & REALTIME
-- ============================================================================
drop policy if exists "Anyone can read alerts" on public.alerts;
drop policy if exists "Anon read active public alerts" on public.alerts;
drop policy if exists "Authenticated read permitted alerts" on public.alerts;

create policy "Authenticated read permitted alerts"
on public.alerts
for select
to authenticated
using (
  (select public.is_verified_authority())
  or (
    publication_status in ('published', 'expired', 'cancelled')
    and coalesce(
      (select p.account_status from public.profiles p where p.id = (select auth.uid())),
      'suspended'
    ) <> 'suspended'
  )
);

create policy "Anon read active public alerts"
on public.alerts
for select
to anon
using (
  publication_status = 'published'
  and (expires_at is null or expires_at > now())
);

alter table public.alerts replica identity full;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'alerts'
  ) then
    alter publication supabase_realtime add table public.alerts;
  end if;
end $$;

-- ============================================================================
-- 6. SECURE ALERT MANAGEMENT, POSTGIS TARGETING & TOKEN RPCs
-- ============================================================================
create or replace function public.cancel_alert(
  p_alert_id uuid,
  p_reason text default ''
)
returns public.alerts
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_alert public.alerts;
begin
  if not (public.is_verified_authority() or public.is_service_or_admin_context()) then
    raise exception 'Only active verified authorities can cancel alerts'
      using errcode = '42501';
  end if;

  select * into v_alert
  from public.alerts
  where id = p_alert_id
  for update;

  if not found then
    raise exception 'Alert % not found', p_alert_id
      using errcode = 'P0002';
  end if;

  update public.alerts
  set publication_status = 'cancelled',
      cancelled_at = now(),
      cancelled_by = auth.uid(),
      cancellation_reason = left(trim(coalesce(p_reason, '')), 500),
      updated_at = now()
  where id = p_alert_id
  returning * into v_alert;

  perform public.log_audit_event(
    'alert_cancelled',
    'alerts',
    p_alert_id::text,
    jsonb_build_object('reason', v_alert.cancellation_reason)
  );

  return v_alert;
end;
$$;

create or replace function public.get_active_alerts_for_location(
  p_lat double precision default null,
  p_lng double precision default null,
  p_district text default null,
  p_include_historical boolean default false
)
returns setof public.alerts
language plpgsql
stable
security invoker
set search_path = public, extensions
as $$
declare
  v_point extensions.geography;
  v_district text;
begin
  if (p_lat is not null or p_lng is not null) then
    if p_lat is null or p_lng is null
       or p_lat < -90 or p_lat > 90
       or p_lng < -180 or p_lng > 180 then
      raise exception 'Invalid coordinates for alert query'
        using errcode = '22023';
    end if;
    v_point := extensions.ST_SetSRID(extensions.ST_MakePoint(p_lng, p_lat), 4326)::extensions.geography;
  end if;

  v_district := lower(trim(coalesce(p_district, '')));

  return query
  select a.*
  from public.alerts a
  where (
    (p_include_historical and a.publication_status in ('published', 'expired', 'cancelled'))
    or (
      not p_include_historical
      and a.publication_status = 'published'
      and a.starts_at <= now()
      and (a.expires_at is null or a.expires_at > now())
    )
  )
  and (
    a.coverage_type = 'all'
    or (
      a.coverage_type = 'district'
      and (
        v_district = ''
        or lower(a.district) = v_district
        or lower(a.area) like '%' || v_district || '%'
      )
    )
    or (
      a.coverage_type = 'radius'
      and v_point is not null
      and a.target_lat is not null
      and a.target_lng is not null
      and a.target_radius_km is not null
      and extensions.ST_DWithin(
        extensions.ST_SetSRID(extensions.ST_MakePoint(a.target_lng, a.target_lat), 4326)::extensions.geography,
        v_point,
        a.target_radius_km * 1000.0
      )
    )
    or (
      a.coverage_type = 'polygon'
      and v_point is not null
      and a.coverage_geom is not null
      and extensions.ST_Intersects(a.coverage_geom, v_point)
    )
  )
  order by a.published_at desc nulls last, a.created_at desc;
end;
$$;

create or replace function public.register_push_token(
  p_token text,
  p_platform text,
  p_device_id text default '',
  p_lat double precision default null,
  p_lng double precision default null,
  p_district text default ''
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_token text;
  v_id uuid;
  v_loc extensions.geography;
begin
  v_uid := auth.uid();
  if v_uid is null or not public.is_active_user() then
    raise exception 'Active authenticated user required to register push token'
      using errcode = '42501';
  end if;

  v_token := trim(coalesce(p_token, ''));
  if v_token = '' or char_length(v_token) > 4096 then
    raise exception 'Valid push token required'
      using errcode = '22023';
  end if;

  if p_platform not in ('android', 'ios', 'web') then
    raise exception 'Invalid push platform: %', p_platform
      using errcode = '22023';
  end if;

  if p_lat is not null and p_lng is not null then
    if p_lat < -90 or p_lat > 90 or p_lng < -180 or p_lng > 180 then
      raise exception 'Invalid coordinates for token registration'
        using errcode = '22023';
    end if;
    v_loc := extensions.ST_SetSRID(extensions.ST_MakePoint(p_lng, p_lat), 4326)::extensions.geography;
  end if;

  insert into public.device_push_tokens (
    user_id,
    token,
    platform,
    device_id,
    is_active,
    last_latitude,
    last_longitude,
    last_district,
    last_location,
    invalidated_at,
    invalidation_reason
  )
  values (
    v_uid,
    v_token,
    p_platform,
    left(trim(coalesce(p_device_id, '')), 128),
    true,
    p_lat,
    p_lng,
    left(trim(coalesce(p_district, '')), 100),
    v_loc,
    null,
    ''
  )
  on conflict (user_id, token) do update
  set platform = excluded.platform,
      device_id = excluded.device_id,
      is_active = true,
      last_latitude = coalesce(excluded.last_latitude, public.device_push_tokens.last_latitude),
      last_longitude = coalesce(excluded.last_longitude, public.device_push_tokens.last_longitude),
      last_district = case when excluded.last_district <> '' then excluded.last_district else public.device_push_tokens.last_district end,
      last_location = coalesce(excluded.last_location, public.device_push_tokens.last_location),
      invalidated_at = null,
      invalidation_reason = '',
      updated_at = now()
  returning id into v_id;

  return v_id;
end;
$$;

create or replace function public.unregister_push_token(
  p_token text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Authentication required'
      using errcode = '42501';
  end if;

  delete from public.device_push_tokens
  where user_id = v_uid
    and token = trim(coalesce(p_token, ''));

  return found;
end;
$$;

create or replace function public.record_notification_delivery(
  p_outbox_id uuid,
  p_token_id uuid,
  p_status text,
  p_fcm_message_id text default '',
  p_error_code text default '',
  p_error_message text default ''
)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_service_or_admin_context() then
    raise exception 'Only server-side notification dispatcher may record deliveries'
      using errcode = '42501';
  end if;

  insert into public.alert_notification_deliveries (
    outbox_id,
    token_id,
    status,
    fcm_message_id,
    error_code,
    error_message
  )
  values (
    p_outbox_id,
    p_token_id,
    p_status,
    left(coalesce(p_fcm_message_id, ''), 255),
    left(coalesce(p_error_code, ''), 100),
    left(coalesce(p_error_message, ''), 500)
  )
  on conflict (outbox_id, token_id) do nothing;

  if p_status = 'invalid_token' then
    update public.device_push_tokens
    set is_active = false,
        invalidated_at = now(),
        invalidation_reason = left(coalesce(p_error_code, 'invalid_token'), 100),
        updated_at = now()
    where id = p_token_id;
  end if;
end;
$$;

revoke all on function public.cancel_alert(uuid, text) from public, anon;
grant execute on function public.cancel_alert(uuid, text) to authenticated, service_role;

revoke all on function public.get_active_alerts_for_location(double precision, double precision, text, boolean) from public, anon;
grant execute on function public.get_active_alerts_for_location(double precision, double precision, text, boolean) to authenticated;

revoke all on function public.register_push_token(text, text, text, double precision, double precision, text) from public, anon;
grant execute on function public.register_push_token(text, text, text, double precision, double precision, text) to authenticated;

revoke all on function public.unregister_push_token(text) from public, anon;
grant execute on function public.unregister_push_token(text) to authenticated;

revoke all on function public.record_notification_delivery(uuid, uuid, text, text, text, text) from public, anon, authenticated;
grant execute on function public.record_notification_delivery(uuid, uuid, text, text, text, text) to service_role;
