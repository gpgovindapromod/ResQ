-- ResQ Rollback Migration 08: Disaster Alerts Lifecycle, PostGIS Targeting & FCM Outbox
-- Target: Rollback of 08_disaster_alerts_fcm.sql back to Migration 07 baseline

do $$
begin
  if exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'alerts'
  ) then
    alter publication supabase_realtime drop table public.alerts;
  end if;
end $$;

drop trigger if exists trg_alerts_enqueue_outbox on public.alerts;
drop function if exists public.enqueue_alert_notification_outbox();

drop function if exists public.cancel_alert(uuid, text);
drop function if exists public.get_active_alerts_for_location(double precision, double precision, text, boolean);
drop function if exists public.register_push_token(text, text, text, double precision, double precision, text);
drop function if exists public.unregister_push_token(text);
drop function if exists public.record_notification_delivery(uuid, uuid, text, text, text, text);

drop table if exists public.alert_notification_deliveries;
drop table if exists public.alert_notification_outbox;
drop table if exists public.user_notification_preferences;
drop table if exists public.device_push_tokens;

drop policy if exists "Authenticated read permitted alerts" on public.alerts;
drop policy if exists "Anon read active public alerts" on public.alerts;
drop policy if exists "Anyone can read alerts" on public.alerts;

create policy "Anyone can read alerts"
on public.alerts
for select
to anon, authenticated
using (
  (
    publication_status = 'published'
    and (expires_at is null or expires_at > now())
  )
  or (select public.is_verified_authority())
);

drop index if exists public.idx_alerts_active_time;
drop index if exists public.idx_alerts_category_district;

alter table public.alerts drop constraint if exists chk_alerts_severity;
alter table public.alerts drop constraint if exists chk_alerts_publication_status;
alter table public.alerts drop constraint if exists chk_alerts_expiry_window;
alter table public.alerts drop constraint if exists chk_alerts_category;
alter table public.alerts drop constraint if exists chk_alerts_coverage_type;
alter table public.alerts drop constraint if exists chk_alerts_target_coords;

alter table public.alerts
  add constraint chk_alerts_severity
    check (severity in ('low', 'medium', 'high', 'critical')),
  add constraint chk_alerts_publication_status
    check (publication_status in ('draft', 'published', 'expired', 'archived')),
  add constraint chk_alerts_expiry_window
    check (expires_at is null or expires_at > created_at);

alter table public.alerts drop column if exists category;
alter table public.alerts drop column if exists district;
alter table public.alerts drop column if exists coverage_type;
alter table public.alerts drop column if exists target_lat;
alter table public.alerts drop column if exists target_lng;
alter table public.alerts drop column if exists target_radius_km;
alter table public.alerts drop column if exists starts_at;
alter table public.alerts drop column if exists cancelled_at;
alter table public.alerts drop column if exists cancelled_by;
alter table public.alerts drop column if exists cancellation_reason;
alter table public.alerts drop column if exists notification_metadata;
