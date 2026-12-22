# ResQ Backend & Supabase PostgreSQL Foundation

Production-oriented cloud PostgreSQL schema, Row Level Security (RLS), PostGIS spatial indexing, trusted RPC transactions, audit logging, and Storage policies for ResQ.

> **Important:** Flutter client code uses only the publishable/anon key (`SUPABASE_ANON_KEY`). Never bundle `service_role` credentials into the Flutter app.

---

## 1. Versioned SQL Migrations

Run in strict numerical order in **Supabase Dashboard -> SQL Editor** (or Supabase CLI):

1. [`backend/supabase/01_profiles_auth.sql`](supabase/01_profiles_auth.sql)
   - `public.profiles` (1-to-1 with `auth.users`), `public.role_verification_requests`, `handle_new_user()` OTP confirmation trigger, `protect_profile_security_fields()` anti-escalation trigger, and initial `avatars` bucket.
2. [`backend/supabase/02_flood_risk_zones.sql`](supabase/02_flood_risk_zones.sql)
   - `public.risk_zones` for ML/telemetry flood risk polygons and advisories.
3. [`backend/supabase/03_rbac_and_audit.sql`](supabase/03_rbac_and_audit.sql)
   - `public.organizations`, `public.audit_logs`, RBAC helper functions (`is_active_user`, `is_approved_volunteer`, `is_verified_ngo`, `is_verified_authority`, etc.), operational domain tables (`shelters`, `alerts`, `incidents`, `volunteer_tasks`, `ngo_campaigns`, `donations`, `sos_events`), and core administrative RPCs (`approve_role_verification`, `set_user_account_status`, `verify_and_dispatch_incident`, `publish_alert`).
4. [`backend/supabase/04_phase1a_database_foundation.sql`](supabase/04_phase1a_database_foundation.sql) *(Phase 1A)*
   - Enables PostGIS (`extensions` schema) & `pg_trgm`.
   - Resolves Supabase Security & Performance Advisor findings (`set search_path = public, extensions`, revokes `/rest/v1/rpc/` `EXECUTE` on internal/trigger `SECURITY DEFINER` functions, replaces `auth.role()`, caches `(select auth.uid())` in RLS initplans, removes overlapping `FOR ALL` + `FOR SELECT` policies).
   - Completes all 7 operational module schemas, CHECK constraints, foreign keys, B-tree/GIN/GIST spatial indexes, field-protection triggers, audit triggers, multi-record atomic RPC transactions (`record_donation`, `update_donation_status`, `update_shelter_occupancy`, `verify_ngo_campaign`, `dispatch_sos_event`, `resolve_sos_event`), PostGIS proximity RPCs (`nearby_shelters`, `nearby_incidents`), hardens `avatars`, and provisions 3 private Storage buckets (`incident-images`, `verification-documents`, `organization-documents`).
5. [`backend/supabase/05_sos_realtime_and_idempotency.sql`](supabase/05_sos_realtime_and_idempotency.sql) *(Phase 2, Step 1 — Staging)*
   - Extends `public.sos_events` with `client_request_id` (`ux_sos_events_user_client_request` partial unique index for idempotent offline retries), `details`, `client_created_at`, `acknowledged_by`, `acknowledged_at`, and `resolution_note`.
   - Adds `submit_sos_event(...)` (`SECURITY INVOKER` idempotent insert-or-return RPC) and `acknowledge_sos_event(...)` (`SECURITY DEFINER` authority RPC), hardens `dispatch_sos_event` / `resolve_sos_event`, sets `REPLICA IDENTITY FULL`, and adds `public.sos_events` to the `supabase_realtime` publication.
6. **Reversible Rollbacks:** [`backend/supabase/04_phase1a_database_foundation_down.sql`](supabase/04_phase1a_database_foundation_down.sql) and [`backend/supabase/05_sos_realtime_and_idempotency_down.sql`](supabase/05_sos_realtime_and_idempotency_down.sql).
7. **Pre-Deployment Backup & Local Validator:**
   - Pre-deployment remote DDL + data snapshot: [`backend/supabase/backups/pre_phase1a_remote_backup.sql`](supabase/backups/pre_phase1a_remote_backup.sql)
   - Local static syntax, privilege, and forward/rollback dependency validator: [`backend/supabase/validate_migrations.py`](supabase/validate_migrations.py)

---

## 2. Entity & Foreign-Key Relationships

- **`auth.users (1) -> (1) public.profiles`**: Root identity row; cascades delete from Auth. Non-citizen/non-donor signups (`volunteer`, `ngo`, `authority`) start as `role = 'citizen'`, `account_status = 'pending'`, `verification_status = 'pending'`.
- **`public.profiles (1) -> (N) public.role_verification_requests`**: Pending applications with `document_paths` referencing `verification-documents`; unique partial index limits each user to one open `'pending'` request (`ux_role_verif_pending_user`).
- **`public.organizations (1) -> (N) public.profiles`**: Verified NGO members link via `profiles.organization_id`. Only verified authorities can set `organizations.verified = true` or link users via `approve_role_verification()`.
- **`public.profiles (1) -> (N) public.incidents`**: Citizen/responder reports (`reporter_id`), geo-tagged coordinates + PostGIS `location` (`geography(Point, 4326)`), `severity`, `image_paths` (`incident-images` private paths), `verification_status`, and moderator `verified_by`.
- **`public.profiles (1) -> (N) public.shelters`**: Official shelters (`managed_by`, `verified_by`) with capacity check (`0 <= current_occupancy <= max_capacity`), `operational_status`, and PostGIS `location`.
- **`public.profiles (1) -> (N) public.alerts`**: Authority alerts (`published_by`) with `geographic_coverage` GeoJSON + PostGIS `coverage_geom`, `publication_status` (`draft | published | expired | archived`), and `expires_at > created_at`.
- **`public.organizations (1) -> (N) public.volunteer_tasks`** & **`public.profiles (1) -> (N) public.volunteer_tasks`**: Issued by an organization (`organization_id`) or authority (`authority_issuer_id` / `created_by`), claimed by `assigned_to`, storing `required_skills` (`text[]` GIN-indexed), PostGIS `location`, and `completed_by` / `completed_at`.
- **`public.organizations (1) -> (N) public.ngo_campaigns`**: Org-scoped campaigns with target `goal_inr > 0`, `raised_inr >= 0`, `verification_status` (`pending | verified | rejected`), and `campaign_status`.
- **`public.ngo_campaigns (1) -> (N) public.donations`** & **`public.profiles (1) -> (N) public.donations`**: Scoped to `donor_id` and `campaign_id`; unique `payment_ref` prevents replay. Inserted and reconciled inside transactions (`record_donation`, `update_donation_status`) that lock the parent campaign row and update `raised_inr` atomically.
- **`public.profiles (1) -> (N) public.sos_events`**: Requester `user_id`, dispatcher `dispatched_by`, and responder `assigned_responder`, with `emergency_type`, `status`, `resolved_at`, and PostGIS `location`.
- **`public.audit_logs`**: Append-only audit trail written exclusively by internal triggers and trusted `SECURITY DEFINER` RPCs via `log_audit_event()`. Direct client inserts/updates/deletes are blocked.

---

## 3. Role-Wise RLS Permission Matrix

*(Suspended accounts fail `(select public.is_active_user())` and `current_user_status() <> 'suspended'` across all operational tables.)*

| Table | Anon | Citizen / Donor (Active) | Approved Volunteer | Verified NGO (Own Org) | Verified Authority |
| --- | --- | --- | --- | --- | --- |
| `profiles` | None | SELECT/UPDATE own profile (guarded fields locked) | Same | Same | SELECT all; manage status/roles via RPC |
| `role_verification_requests` | None | SELECT/INSERT own requests | Same | Same | SELECT all; approve/reject via RPC |
| `organizations` | None | SELECT verified orgs | SELECT verified orgs | SELECT + UPDATE non-privileged info for own org | Full CRUD |
| `incidents` | None | SELECT active; INSERT own `'Submitted'`; UPDATE/DELETE own unverified `'Submitted'` | Same | Same | Full moderation, verify & dispatch via RPC |
| `shelters` | SELECT verified | SELECT verified | SELECT verified | SELECT verified | Full CRUD + `update_shelter_occupancy()` RPC |
| `alerts` | SELECT active published | SELECT active published | SELECT active published | SELECT active published | Full CRUD (incl. drafts/expired) + `publish_alert()` RPC |
| `volunteer_tasks` | None | None | SELECT open/own; claim/update status/completion on own task | Full CRUD on own org's tasks | Full CRUD across all tasks |
| `ngo_campaigns` | None | SELECT public verified active/completed | Same | Create (`pending`) & UPDATE own org's non-privileged fields | Full CRUD + `verify_ngo_campaign()` RPC |
| `donations` | None | SELECT own; insert via `record_donation()` RPC | Same | SELECT donations for own org's campaigns | SELECT all + `update_donation_status()` RPC |
| `sos_events` | None | SELECT/INSERT own; cancel own `'open'` SOS | SELECT/UPDATE own SOS or assigned SOS (`assigned_responder`) | Same | SELECT all; `dispatch_sos_event()` & `resolve_sos_event()` RPCs |
| `risk_zones` | SELECT | SELECT | SELECT | SELECT | SELECT (writes via service/authorized pipeline) |
| `audit_logs` | None | None | None | None | SELECT only (append-only via internal triggers/RPCs) |

---

## 4. Storage Buckets & Signed URLs

| Bucket | Public | Size Limit | Allowed MIME Types | Access Model |
| --- | :---: | :---: | --- | --- |
| `avatars` | Yes | 5 MB | `image/jpeg`, `image/png`, `image/webp` | Public read; non-suspended user manages only `<uid>/*` |
| `incident-images` | **No** | 10 MB | `image/jpeg`, `image/png`, `image/webp` | Private Signed URLs; non-suspended active uploader manages `<uid>/<incident_id>/*`; Authority reads/moderates all |
| `verification-documents` | **No** | 10 MB | `application/pdf`, `image/jpeg`, `image/png`, `image/webp` | Private Signed URLs; applicant reads/uploads `<uid>/<request_id>/*`; Authority reads/deletes all |
| `organization-documents` | **No** | 15 MB | `application/pdf`, `image/jpeg`, `image/png`, `image/webp` | Private Signed URLs; verified NGO members read/upload `<organization_id>/*`; Authority reads/manages all |

For private buckets, Flutter clients must request short-lived signed URLs (`createSignedUrl`) using the user's JWT so Supabase Storage evaluates the `storage.objects` `SELECT` RLS policy on every download.

---

## 5. Deployment Instructions & Post-Deploy Checklist

1. **Pre-check Supabase Auth Settings** in Supabase Dashboard:
   - **Authentication -> Providers -> Email**: keep **Confirm email** enabled.
   - **Authentication -> Email Templates -> Confirm signup**: include `{{ .Token }}`.
   - **Authentication -> Security / Attack Protection**: enable **Leaked Password Protection** (HaveIBeenPwned check) to clear the Auth security advisor warning.
2. **Apply Migrations in Order** (Supabase Dashboard -> SQL Editor):
   - Run `01_profiles_auth.sql`
   - Run `02_flood_risk_zones.sql`
   - Run `03_rbac_and_audit.sql`
   - Run `04_phase1a_database_foundation.sql`
   - Run `05_sos_realtime_and_idempotency.sql`
3. **Bootstrap First Authority Account** (Supabase Dashboard -> SQL Editor as `postgres`; works with zero existing authorities, handles both citizen-signed and authority-requested accounts, closes any pending `role_verification_requests` row, logs an audit entry, and cannot be invoked by ordinary `authenticated` clients):
   ```sql
   do $$
   declare
     v_uid uuid;
   begin
     select id into v_uid
     from public.profiles
     where lower(email) = lower('your-admin@example.com');

     if v_uid is null then
       raise exception 'Profile not found for email';
     end if;

     perform set_config('resq.trusted_role_change', 'on', true);

     update public.profiles
     set role = 'authority',
         requested_role = 'authority',
         account_status = 'active',
         verification_status = 'verified',
         verified_at = now(),
         updated_at = now()
     where id = v_uid;

     update public.role_verification_requests
     set status = 'approved',
         reviewer_note = 'Initial authority bootstrap via postgres SQL Editor',
         reviewed_at = now(),
         updated_at = now()
     where user_id = v_uid
       and status = 'pending';

     perform public.log_audit_event(
       'first_authority_bootstrapped',
       'profiles',
       v_uid::text,
       jsonb_build_object('email', 'your-admin@example.com')
     );
   end $$;
   ```
4. **Verify Advisors**:
   - Run Supabase **Database -> Advisors (Security & Performance)** after applying `04_phase1a_database_foundation.sql`.
5. **Run Flutter App**:
   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_PUBLISHABLE_KEY
   ```
   Without `--dart-define`, ResQ runs in offline/local guest mode.
