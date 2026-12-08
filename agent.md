# ResQ Agent Guide (`agent.md`)

Instructions and architectural conventions for AI coding agents and contributors working in the **ResQ** monorepo.

---

## 1. Repository Isolation & Monorepo Layout

```text
ResQ/
├── mobile/      # Flutter app (Android, iOS, Web, Desktop)
├── backend/     # API server, database models, auth & ML inference endpoints
└── ml/          # Flood-risk ML notebooks, training scripts & model artifacts
```

### Rules
* **Strict separation**: Keep Flutter code inside `mobile/`, backend server code inside `backend/`, and ML training/experiments inside `ml/`. Never place Python/Node/Docker dependencies or datasets inside `mobile/`.
* **Flutter CLI working directory**: Always run `flutter pub get`, `flutter analyze`, `flutter test`, `flutter run`, and `flutter build` inside `mobile/`.
* **Server-first ML**: Serve flood-risk predictions from `backend/` (`FloodRiskInfo`) rather than shipping heavy ML runtimes inside `mobile/`, so low-end Android phones stay fast and lightweight.

---

## 2. Mobile Architecture (`mobile/`)

### Folder Organization
* `mobile/lib/core/`:
  * `theme/` (`app_colors.dart`, `app_theme.dart`) — Kerala Backwaters Material 3 palette, semantic tokens (`ResqSemanticColors`), header tokens (`headerBg`, `onHeader`, etc.), and spacing/radius tokens (`AppTokens`).
  * `models/` (`app_models.dart`) — Canonical domain models (`FloodRiskInfo`, `ShelterInfo`, `RoadRoute`, `RouteStep`, `IncidentItem`, `AlertNotice`, `VolunteerTask`, `DonationCampaign`, `UserRole`, `RiskLevel`).
  * `services/` (`app_state_service.dart`, `location_service.dart`, `theme_service.dart`, `language_service.dart`, `auth_service.dart`).
  * `data/` (`mock_data.dart`) — Offline/mock Kerala datasets (Kollam/Ashtamudi Basin).
  * `localization/` (`app_localizations.dart`) & `routes/` (`app_router.dart`).
* `mobile/lib/shared/widgets/`:
  * `app_shell.dart` — Responsive shell (`IndexedStack`, `ConnectivityBanner`, detached floating center-SOS dock `<840dp`, `NavigationRail` `>=840dp`).
  * `universal_header.dart` — Distinct deep-teal top bar (`headerBg`), translucent circular `HeaderActionButton`s, and `28dp` curved body transition.
  * `resq_card.dart` — Elevated `ResqCard`, `SectionHeader`, `CapacityBar`, `ResqSearchField`.
  * `sos_sheet.dart`, `status_badges.dart`, `state_views.dart`, `language_dialog.dart`.
* `mobile/lib/features/`: Feature-first modules (`home`, `map`, `report`, `shelters`, `help`, `auth`, `profile`, `alerts`, `safety`, `donations`, `volunteer`, `dashboard`, `onboarding`, `splash`).

---

## 3. UI, Theme & Accessibility Standards (Strict)

1. **No Inline Style Literals Outside `mobile/lib/core/theme/`**
   * Never write `Color(0x...)`, `Colors.*`, `TextStyle(`, `fontSize:`, or `BorderRadius.circular(` in widgets/screens outside `mobile/lib/core/theme/`.
   * Always use `Theme.of(context).colorScheme`, `Theme.of(context).textTheme`, `context.resqColors`, and `AppTokens` (`borderRadiusSm/Md/Lg/Pill`, `s4/s8/s12/s16/s24/s32`).
2. **Default Theme**
   * `ThemeService` defaults to `ThemeMode.light` unless dark mode is explicitly saved under `user_theme_mode`. Preserve high WCAG AA contrast (`>= 4.5:1`) in both light and dark modes.
3. **Accessibility & Touch Targets**
   * All interactive controls must meet `AppTokens.minTouchTarget` (`48dp`).
   * Use `ResqSearchField` instead of Flutter's raw `SearchBar` (whose internal semantics box can fail Android tap-target guidelines).
   * Always pair risk indicators with **color + icon + text** (never color alone).
   * Keep `"AI-assisted classification, not an exact prediction"` visible and readable on the Home flood-risk card.
4. **Role Hygiene & Navigation**
   * Do not show a `"Citizen"` role badge on `HomeScreen` or citizen-mode `HelpHubScreen`.
   * Keep the bottom navigation bar detached from the screen bottom edge without `extendBody` covering scrollable content, preserving the 5-slot layout (`Home | Map | SOS | Help | Profile`).
5. **Location Behavior (`LocationService`)**
   * Use shared `LocationService.instance` across `SplashScreen`, `AppShell`, `HomeScreen`, `MapScreen`, and `ReportScreen`.
   * **Never prompt** settings or permissions when location services & permissions are already enabled. Only open settings on startup if GPS is disabled, and guard against repeated prompts on `AppLifecycleState.resumed`.

---

## 4. Verification Checklist (`mobile/`)

Before concluding any change in `mobile/`, run and verify all three checks with zero errors:

```powershell
# 1. Enforce zero inline colors/textStyles/fontSizes/BorderRadius.circular outside core/theme
Get-ChildItem -Path mobile/lib -Recurse -Filter *.dart |
  Where-Object { $_.FullName -notmatch '\\lib\\core\\theme\\' } |
  Select-String -Pattern 'Color\(0x|\bColors\.|TextStyle\(|fontSize:|BorderRadius\.circular\('

# 2. Static analyzer (expect 0 issues)
cd mobile
flutter analyze

# 3. Full matrix + accessibility guidelines test suite
flutter test
```

* Avoid adding new dependencies to `mobile/pubspec.yaml` unless explicitly requested.
* When moving/integrating backend endpoints, keep [app_models.dart](mobile/lib/core/models/app_models.dart) and [backend/README.md](backend/README.md) schemas aligned, and keep offline cached fallbacks working when network requests fail.
