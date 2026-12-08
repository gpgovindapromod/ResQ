# ResQ

ResQ is a flood-risk monitoring and disaster relief platform built for citizens, volunteers, NGOs, donors, and disaster authorities in **Kollam, Kerala**. Designed for readability during rain, low connectivity, and urgent situations on low-end Android phones, the project is structured as a clean single-repository monorepo isolating the mobile app, backend API, and ML flood-risk pipeline.

---

## 📁 Repository Structure

```text
ResQ/
├── mobile/      # Flutter client app (Android, iOS, Web, Desktop)
├── backend/     # Backend API, database models, auth & inference endpoints
└── ml/          # Flood-risk ML training scripts, datasets & exported models
```

### Mobile Client (`mobile/`)
* `mobile/lib/core/`: Kerala Backwaters Material 3 theme (`app_theme.dart`, `app_colors.dart`), data models (`app_models.dart`), routing (`app_router.dart`), localization (`en` / `ml` / `hi` / `ta`), mock data, and shared services (`AppStateService`, `LocationService`, `ThemeService`, `LanguageService`, `AuthService`).
* `mobile/lib/shared/`: Persistent responsive shell (`AppShell`), detached floating center-SOS navigation bar (`Home | Map | SOS | Help | Profile`), distinct deep-teal curved header (`UniversalHeader`), elevated cards (`ResqCard`), status/offline badges, and emergency SOS bottom sheet.
* `mobile/lib/features/`: Feature-first modules:
  * `home/` — Flood-risk wave hero card (`Low` / `Medium` / `High` + AI-assisted disclaimer), "What to do now" actions, Risk Map preview, quick actions, and recent alerts/shelters.
  * `map/` — Interactive Kerala flood map (`flutter_map`) with risk zones, shelters, blocked roads, incidents, road-following shelter routing, turn-by-turn directions (`Walk` / `Drive`), and external Google Maps launch.
  * `report/` — Crowd-sourced incident reporting with type selector, GPS tagger, camera/gallery photo picker, and offline report queuing.
  * `help/` — Role-aware Help & Relief Hub filtering tools cleanly for Citizen, Volunteer, NGO Relief, Authority, and Donor roles.
  * `shelters/`, `alerts/`, `safety/`, `donations/`, `volunteer/`, `dashboard/`, `auth/`, `profile/`, `onboarding/`, `splash/`.

See [backend/README.md](backend/README.md) and [ml/README.md](ml/README.md) for backend and ML isolation boundaries.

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

3. **Run the app**
   ```bash
   flutter run
   ```
   If multiple devices are connected:
   ```bash
   flutter run -d <device_id>
   ```

---

## 🧪 Verification & Builds

Run static analysis and the widget/layout/accessibility test suite inside `mobile/`:

```bash
cd mobile
flutter analyze
flutter test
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
