# ResQ — Developer Handoff & Current Development Documentation

**Last updated:** 2026-12-23  
**Purpose:** Everything a teammate needs to clone, run, test, and continue developing ResQ safely without breaking staging or production.

---

## 1. Architecture Overview

ResQ is a flood-risk monitoring and disaster-relief monorepo for **Kollam, Kerala**:

```text
Flutter Mobile (mobile/)  ──┐
                            ├──► Python + FastAPI (backend/app/) ──► Supabase PostgreSQL + PostGIS (RLS + RPCs)
React Dashboard (web/)    ──┘

Direct Supabase Infrastructure (intentionally kept direct):
  • Supabase Auth (JWT sign-in, OTP, token refresh)
  • Supabase Realtime (live subscriptions for SOS, incidents, shelters, alerts, volunteers)
  • Supabase Storage (avatars, incident-images, verification-documents, organization-documents)
  • Supabase Edge Function: dispatch-alert-fcm (sole FCM push sender)
```

| Layer | Path | Stack |
|---|---|---|
| Mobile client | `mobile/` | Flutter / Dart, Material 3, `flutter_map`, `image_cropper`, Firebase/FCM |
| Authority web dashboard | `web/` | React + Vite + TypeScript |
| Application backend | `backend/` | Python + FastAPI (`backend/app.py`, `backend/app/api/v1/`) |
| Database & infrastructure | `backend/supabase/` | PostgreSQL + PostGIS, SQL migrations `01`–`11`, RLS policies, RPCs, Edge Functions |
| ML pipeline | `ml/` | Flood-risk training scripts, datasets & exported models |

---

## 2. Supabase Environments (CRITICAL)

| Environment | Project Ref | Status |
|---|---|---|
| **Staging** | `njmzcgbwevpnwazcbafj` | Active development & testing. Migrations `01`–`11` applied. `avatars` bucket (`public: true`) and all 4 RLS policies exist. |
| **Production** | `ktjrzkucdxjgkraiqoyz` | **Completely untouched** (`migrations: []`, no buckets). **Do NOT mutate or run migrations against production.** |

---

## 3. FastAPI Backend Migration Status

All six application modules have been migrated from direct Supabase REST/RPC calls to Python + FastAPI with **caller JWT forwarding** (preserving PostgreSQL RLS):

| Module | FastAPI Router | Key Endpoints | Status |
|---|---|---|---|
| **Shelters** | `backend/app/api/v1/shelters.py` | `GET /shelters`, `POST /shelters/nearby`, `GET /shelters/{id}`, `POST /shelters`, `PATCH /shelters/{id}`, `POST /shelters/{id}/occupancy`, `POST /shelters/{id}/toggle-active` | Migrated (React + Flutter) |
| **Volunteers** | `backend/app/api/v1/volunteers.py` | `GET /volunteers/profiles`, `GET /volunteers/tasks`, `POST /volunteers/tasks`, `POST /volunteers/tasks/{id}/claim`, `POST /volunteers/tasks/{id}/transition` | Migrated (React + Flutter) |
| **Incidents** | `backend/app/api/v1/incidents.py` | `GET /incidents` (with reporter profile join), `POST /incidents` (`submit_incident_report` RPC, idempotent), `POST /incidents/{id}/review` | Migrated (React + Flutter) |
| **Alerts** | `backend/app/api/v1/alerts.py` | `GET /alerts`, `POST /alerts/active`, `GET /alerts/outbox` (authority-only via RLS), `POST /alerts/publish`, `POST /alerts/{id}/cancel` | Migrated (React + Flutter) |
| **SOS** | `backend/app/api/v1/sos.py` | `GET /sos` (with requester join), `POST /sos` (`submit_sos_event` RPC), `POST /sos/{id}/acknowledge`, `POST /sos/{id}/dispatch`, `POST /sos/{id}/resolve`, `POST /sos/{id}/cancel` | Migrated (React + Flutter) |
| **NGOs** | `backend/app/api/v1/ngos.py` | `GET /ngos/organizations`, `GET/POST /ngos/campaigns`, `GET/POST /ngos/inventory`, `GET/POST /ngos/distributions` (hardened by migration `11_ngo_distribution_auth_order.sql`) | Migrated (React) |

**Shared HTTP clients:**
- **Flutter:** `mobile/lib/core/config/api_config.dart` (`ApiConfig.request(...)`) — used by all 5 migrated Flutter sync services (`shelter`, `volunteer`, `incident`, `alert`, `sos`).
- **React:** `web/src/lib/apiClient.ts` — attaches the current Supabase access token and fails closed (no silent direct-Supabase fallback when FastAPI is configured).

---

## 4. Local Setup & Running Everything

### Files to share securely with teammates (gitignored — NOT in Git)
1. `backend/.env`
2. `web/.env`
3. `mobile/.env`
4. `mobile/android/app/google-services.json` (Android FCM config for `org.resq.kerala`)
5. *(Backend/ops only)* Firebase Admin service account JSON (`*-firebase-adminsdk-*.json`) — stored in Supabase Edge Functions Secrets as `FCM_SERVICE_ACCOUNT_JSON`.

> **Never** commit `.env` files, `google-services.json`, or `service_role` keys to Git. Never place `service_role` keys in `mobile/` or `web/`.

### Environment templates

**`backend/.env`**
```env
SUPABASE_URL=https://njmzcgbwevpnwazcbafj.supabase.co
SUPABASE_ANON_KEY=<staging-anon-or-publishable-key>
CORS_ORIGINS=http://localhost:5173,http://127.0.0.1:5173
```

**`web/.env`**
```env
VITE_SUPABASE_URL=https://njmzcgbwevpnwazcbafj.supabase.co
VITE_SUPABASE_ANON_KEY=<staging-anon-or-publishable-key>
VITE_API_BASE_URL=http://127.0.0.1:8000
```

**`mobile/.env`**
```env
SUPABASE_URL=https://njmzcgbwevpnwazcbafj.supabase.co
SUPABASE_ANON_KEY=<staging-anon-or-publishable-key>
# Android Emulator: http://10.0.2.2:8000 | Physical Android phone: http://<PC_LAN_IP>:8000
API_BASE_URL=http://<PC_LAN_IP>:8000
```

**Why are Supabase credentials in `mobile/.env`?**  
The Flutter app talks directly to Supabase for:
- **Auth** (login, signup, email OTP, token refresh)
- **Storage** (profile avatars, incident photos, verification docs)
- **Realtime** (live updates for SOS, incidents, shelters, alerts, volunteers)

Only the **public** project URL and **anon/publishable key** go here (safe for clients because PostgreSQL RLS enforces access control). **Never** put a `service_role` key in `mobile/.env` or `web/.env`.

### Start all 3 services (step-by-step with `.env`)

#### Step 1 — Find your PC's LAN IP (only if using a physical Android phone)
```powershell
ipconfig
```
Copy the **IPv4 Address** under your active Wi-Fi adapter (e.g. `192.168.1.8`) and use it for `API_BASE_URL` in `mobile/.env`:

| Where Flutter runs | `API_BASE_URL` in `mobile/.env` |
|---|---|
| Android Emulator | `http://10.0.2.2:8000` |
| Physical Android phone (same Wi-Fi) | `http://<YOUR_PC_LAN_IP>:8000` |
| Flutter Web on same PC | `http://127.0.0.1:8000` |

#### Step 2 — Start the 3 terminals

```powershell
# Terminal 1 — FastAPI backend (loads backend/.env automatically)
cd backend
python app.py
# Verify: http://127.0.0.1:8000/health -> {"status":"ok","env":"staging"}

# Terminal 2 — React Authority Dashboard (loads web/.env automatically)
cd web
npm install
npm run dev
# Opens at http://localhost:5173

# Terminal 3 — Flutter mobile app (MUST pass --dart-define-from-file=.env)
cd mobile
flutter pub get
flutter run --dart-define-from-file=.env
```

> **Important:** Always launch Flutter with `--dart-define-from-file=.env`. Without it, `mobile/lib/core/config/app_config.dart` falls back to its compile-time default URL (`ktjrzkucdxjgkraiqoyz.supabase.co`), which is the unmigrated production project.

#### Step 3 — Quick `.env` troubleshooting
- **Avatar upload says `"Bucket not found"` or `"saved locally"`:** You launched Flutter without `--dart-define-from-file=.env`. Stop the app and re-run `flutter run --dart-define-from-file=.env`.
- **Physical phone cannot reach FastAPI:** Ensure phone and PC are on the same Wi-Fi, `mobile/.env` uses your current `ipconfig` IPv4 address, and Windows Firewall allows inbound TCP on port `8000`.
- **Web dashboard shows CORS error:** Check the browser URL matches `CORS_ORIGINS` in `backend/.env` (`http://localhost:5173` or `http://127.0.0.1:5173`). Restart `python app.py` after editing `backend/.env`.

---

## 5. Verification Commands

```powershell
# Backend tests & migration safety validator
cd backend
python -m pytest -v
python supabase/validate_migrations.py

# Web typecheck & production build
cd web
npm run build

# Flutter static analysis & tests
cd mobile
flutter analyze
flutter test
```

Last verified baseline:
- Backend pytest: **14/14 passed** (exit `0`)
- Migration validator: **`ALL_PHASE_1A2_SAFETY_CHECKS_PASSED`** (exit `0`)
- Web build (`tsc --noEmit && vite build`): **passed** (exit `0`)
- Flutter analyze: **No issues found!** (exit `0`)

---

## 6. Known Open Issues & Next Steps

1. **Flutter profile picture upload shows `"Profile photo saved locally on device"`**
   - **Root cause:** App was launched without `--dart-define-from-file=.env`, so it defaulted to `ktjrzkucdxjgkraiqoyz.supabase.co` (production, no `avatars` bucket) instead of staging `njmzcgbwevpnwazcbafj.supabase.co` (where `avatars` exists and is `public: true`).
   - **Fix:** Stop the app and re-run `flutter run --dart-define-from-file=.env`. Log out/in once so the session token belongs to staging.
   - **Cleanup:** Once confirmed working, remove the temporary `debugPrint` in `mobile/lib/core/services/supabase_auth_service.dart` (`uploadAvatarBytes`).

2. **Flutter Map screen looks blank cream outside Kollam**
   - **Root cause:** The 167 bundled offline tiles in `mobile/assets/map_tiles/` and the fallback water/road vectors in `mobile/lib/shared/widgets/offline_map_tile_provider.dart` only cover **Kollam / Karicode**. When GPS/saved location is elsewhere (e.g. Vettikkavala) and live OpenStreetMap tile fetches time out or offline mode is active, `_renderFallbackTile` draws solid cream.
   - **Workaround:** Search `"Kollam"` or `"shelter"` in the map search bar to jump to bundled coverage.
   - **Recommended improvement:** Add a subtle grid/message on fallback tiles and log failed OSM tile fetches.

3. **React dashboard stuck at `(0)` on all tabs with `POLLING FALLBACK`**
   - FastAPI `/health` returns `200 ok` and CORS preflight for `http://localhost:5173` returns `200`.
   - **Next check:** Inspect Browser DevTools (`F12` → Network/Console) for the exact status code on `/api/v1/incidents` and check the FastAPI terminal output. Also confirm the browser URL matches `CORS_ORIGINS` (`localhost:5173` or `127.0.0.1:5173`).

4. **Browser E2E testing**
   - Live browser E2E verification across all 6 dashboard tabs has not yet been formally completed.

---

## 7. Team Safety Rules

- **Never** modify or run migrations against production Supabase (`ktjrzkucdxjgkraiqoyz`).
- Always use **forward-only SQL migrations** in `backend/supabase/` — never edit historical migrations (`01`–`11`).
- Never disable RLS or use `service_role` credentials for user-scoped FastAPI endpoints.
- Keep `dispatch-alert-fcm` Edge Function as the **sole FCM sender**.
- Always run `flutter analyze`, `python -m pytest -v`, and `npm run build` before merging PRs.
