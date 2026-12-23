# ResQ

ResQ is a flood-risk monitoring and disaster relief platform built for citizens, volunteers, NGOs, donors, and disaster authorities in **Kollam, Kerala**. Designed for readability during rain, low connectivity, and urgent situations on low-end Android phones, the project is structured as a clean single-repository monorepo isolating the mobile app, backend API, and ML flood-risk pipeline.

---

## 📁 Repository Structure

```text
ResQ/
├── mobile/      # Flutter client app (Android, iOS, Web, Desktop)
├── web/         # React + Vite Authority Command Dashboard (live SOS triage & dispatch)
├── backend/     # Python + FastAPI API, Supabase SQL migrations (01–11), RLS, RPCs & tests
└── ml/          # Flood-risk ML training scripts, datasets & exported models
```

### Mobile Client (`mobile/`)
* `mobile/lib/core/`: Kerala Backwaters Material 3 theme (`app_theme.dart`, `app_colors.dart`), data models (`app_models.dart`), routing (`app_router.dart`), localization (`en` / `ml` / `hi` / `ta`), mock data, and shared services (`AppStateService`, `LocationService`, `ThemeService`, `LanguageService`, `AuthService`).
* `mobile/lib/shared/`: Persistent responsive shell (`AppShell`), detached floating center-SOS navigation bar (`Home | Map | SOS | Help | Profile`), distinct deep-teal curved header (`UniversalHeader`), elevated cards (`ResqCard`), status/offline badges, offline-queued + Realtime/polling SOS tracker (`SosService`), and emergency SOS bottom sheet (`sos_sheet.dart`).
* `mobile/lib/features/`: Feature-first modules (`home`, `map`, `report`, `help`, `shelters`, `alerts`, `safety`, `donations`, `volunteer`, `dashboard`, `auth`, `profile`, `onboarding`, `splash`).

### Authority Command Web Dashboard (`web/`)
* React + Vite + TypeScript dashboard (`web/src/App.tsx`, `web/src/components/`) for verified KSDMA/DDMA authorities with 6 live modules: **SOS Triage**, **Incidents**, **Shelters**, **Alerts**, **Volunteers**, and **NGOs** (campaigns, inventory & atomic relief distribution ledger).
* Standalone reusable sign-in component (`AuthSignInCard.tsx`) matching the Flutter app's warm-sand and deep-teal ResQ design system.
* Authenticates via Supabase Auth and enforces role/status gates (`role = 'authority'`, `account_status = 'active'`, `verification_status = 'verified'`) through PostgreSQL RLS and trusted RPCs.
* Subscribes to live changes via Supabase Realtime with an automatic polling fallback.

See [backend/README.md](backend/README.md) for the FastAPI backend, database schemas (`01`–`11`), RLS policies, migrations, and bootstrap instructions.

---

## ✨ Key App Capabilities

* **Kerala Backwaters Design**: Calm, high-contrast warm-sand and deep-teal palette with light mode enabled by default (`ThemeMode.light`) and full dark-mode support (`Night Backwater Slate`).
* **Smart Location Startup**: Automatically fetches GPS coordinates and locality when location & permission are enabled, and only prompts to enable location settings if GPS is turned off (without nagging on resume).
* **Offline Resilience**: Offline connectivity banner, queued incident reports with sync preview, and cached shelter/safety guide access.
* **Emergency 1-Tap SOS**: Always accessible from the center of the detached bottom dock (and navigation rail on tablets) with quick access to `112`, `1077`, and `108`.
* **Bilingual Accessibility**: Built-in English and Malayalam (`ml`) switching, scalable typography, and WCAG AA verified color contrast.

---

## 🛠️ Tech Stack (`mobile/`)

* **Framework**: Flutter & Dart (`sdk: ^3.12.0`, Material 3)
* **Maps & Geo**: `flutter_map`, `latlong2`, `geolocator`, `geocoding`
* **Persistence & Media**: `shared_preferences`, `image_picker`
* **Localization**: `flutter_localizations` + JSON asset bundles (`mobile/assets/i18n/`)

---

## 🚀 Getting Started

### Prerequisites
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (`stable` channel) and Dart SDK
* Android Studio / VS Code with Flutter & Dart plugins
* Android device or emulator (with USB debugging for physical devices)

### Setup & Run (`mobile/`)

1. **Clone the repository**
   ```bash
   git clone https://github.com/gpgovindapromod/ResQ.git
   cd ResQ/mobile
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Configure environment variables (`backend/.env`, `mobile/.env`, and `web/.env`, all gitignored)**
   ```env
   # backend/.env
   SUPABASE_URL=https://<your-project>.supabase.co
   SUPABASE_ANON_KEY=<your-publishable-or-anon-key>
   CORS_ORIGINS=http://localhost:5173,http://127.0.0.1:5173
   ```
   ```env
   # mobile/.env
   SUPABASE_URL=https://<your-project>.supabase.co
   SUPABASE_ANON_KEY=<your-publishable-or-anon-key>
   # Android emulator: http://10.0.2.2:8000 | Physical phone: http://<YOUR_PC_LAN_IP>:8000
   API_BASE_URL=http://<YOUR_PC_LAN_IP>:8000
   ```
   ```env
   # web/.env
   VITE_SUPABASE_URL=https://<your-project>.supabase.co
   VITE_SUPABASE_ANON_KEY=<your-publishable-or-anon-key>
   VITE_API_BASE_URL=http://127.0.0.1:8000
   ```
   *(Never place `service_role` keys in `mobile/` or `web/`.)*

4. **Firebase / FCM (Android, optional for background push notifications)**
   * Register Android package `org.resq.kerala` in Firebase Console.
   * Place `google-services.json` at `mobile/android/app/google-services.json` (gitignored).
   * Store the Firebase Admin service account JSON in **Supabase Edge Functions → Secrets** as `FCM_SERVICE_ACCOUNT_JSON`.

5. **Run the apps**
   ```powershell
   # Terminal 1 — Backend (Python + FastAPI)
   cd backend
   python app.py

   # Terminal 2 — Authority Web Dashboard (React + Vite)
   cd web
   npm install
   npm run dev

   # Terminal 3 — Mobile (Flutter)
   # Always pass --dart-define-from-file=.env so the app loads your staging/local config
   cd mobile
   flutter run --dart-define-from-file=.env
   ```

---

## 🧪 Verification & Builds

Run static analysis, tests, and builds across workspaces:

```bash
# Mobile (Flutter)
cd mobile
flutter analyze
flutter test

# Authority Web Dashboard (React + Vite)
cd web
npm install
npm test
npm run build

# Backend (FastAPI tests & SQL migration safety validator)
cd backend
python -m pytest -v
python supabase/validate_migrations.py
```

### Release Builds

* **Android APK**:
  ```bash
  cd mobile
  flutter build apk --release
  ```
* **iOS**:
  ```bash
  cd mobile
  flutter build ios --release
  ```

---

## 🤝 Contribution Guidelines

1. Fetch the latest changes from `main` before starting work.
2. Create a feature branch (`git checkout -b feature/your-feature-name`).
3. Keep mobile code in `mobile/`, API/DB code in `backend/`, and ML notebooks/models in `ml/`.
4. Ensure `flutter analyze` and `flutter test` pass inside `mobile/` before opening a pull request.
