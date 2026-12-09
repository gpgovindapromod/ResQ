# ResQ Flutter Frontend Architecture Guide

This document defines the scalable module, state, routing, networking, and performance conventions for `mobile/`. Every team member adding new features or backend integrations should follow these boundaries so modules scale independently without cross-feature coupling.

---

## 1. Layer & Feature Boundaries

```text
mobile/lib/
├── core/
│   ├── config/          # Build-time AppConfig & FeatureFlags (--dart-define)
│   ├── models/          # Immutable domain models + JSON codecs
│   ├── network/         # ApiClient, AuthTokenProvider, ApiResult<T>, PageRequest/PagedResult<T>
│   ├── repositories/    # Feature repository contracts + RepositoryRegistry DI container
│   ├── routes/          # AppRouter, RouteGuardPolicy (RBAC), deep-link parser, dynamic feature routes
│   ├── state/           # AsyncValue<T> & PaginatedListController<T>
│   ├── services/        # Stateful client services (AppStateService, LocationService, GeoTagService, Auth, Theme, Language)
│   ├── localization/    # Synchronous pure-Dart AppLocalizations engine
│   └── theme/           # Material 3 tokens (AppColors, AppTokens, ResqSemanticColors)
├── shared/
│   └── widgets/         # Design-system primitives (ResqCard, ResponsiveContent, ResponsiveLayoutBuilder, showResqModalSheet, AppShell)
└── features/
    └── <feature>/       # Isolated screens & feature-private widgets/controllers
```

### Dependency Rules
1. **UI screens never call HTTP clients or import `MockData` directly.** Read/write data through `RepositoryRegistry.instance.<domain>` (or a `PaginatedListController<T>`).
2. **Features do not import private widgets from other features.** Reusable UI lives in `mobile/lib/shared/widgets/` and routes communicate via `AppRouter`.
3. **Inline style tokens live strictly in `mobile/lib/core/theme/`.** Screens consume `Theme.of(context).colorScheme`, `textTheme`, `context.resqColors`, and `AppTokens`.

---

## 2. State Management & Rebuild Hygiene

- Use **`AsyncValue<T>`** (`AsyncInitial`, `AsyncLoading`, `AsyncData`, `AsyncEmpty`, `AsyncError`) and **`PaginatedListController<T>`** for list/detail screens backed by paginated or filtered repositories.
- Use **fine-grained `ValueListenableBuilder`** against slices on `AppStateService` (`roleListenable`, `offlineListenable`, `viewStateListenable`, `riskLevelListenable`, `navShelterListenable`, `navTravelModeListenable`) instead of rebuilding an entire `Scaffold` tree on global state mutations.
- When wrapping large nested subtrees (such as `IndexedStack` in `AppShell`), pass the expensive subtree via `AnimatedBuilder.child` so it is preserved across rebuilds.

---

## 3. API & Future Feature Readiness

- **Environments**: Configure builds via `--dart-define`:
  - `APP_ENV` (`dev` | `staging` | `prod`)
  - `API_BASE_URL`, `GRAPHQL_ENDPOINT`, `REQUEST_TIMEOUT_MS`
  - Feature flags: `ENABLE_LIVE_MAP_TILES`, `ENABLE_ANALYTICS`, `ENABLE_REALTIME`, `ENABLE_PUSH_NOTIFICATIONS`, `ENABLE_SUBSCRIPTIONS`
- **Transport**: `RestApiClient` wraps `dart:io` `HttpClient` with centralized timeouts, bearer token injection via `AuthTokenProvider`, 401 refresh retry, and `ApiResult<T>` (`NetworkException` typed errors). Swap `Local*Repository` implementations inside `RepositoryRegistry` with remote REST/GraphQL implementations without changing UI screens.
- **Future Module Extension Points**:
  - *Auth & Profiles*: Implement `AuthTokenProvider` backed by secure token storage.
  - *Real-time & Notifications*: Gate WebSocket/push listeners behind `AppConfig.current.features` pushing updates into domain repositories / `ValueNotifier` slices.
  - *Local Database*: Replace `SharedPreferences` JSON storage inside `LocalIncidentRepository` / local data sources with SQLite/Drift cleanly behind the same repository interface.

---

## 4. Routing, Guards & Deep Links

- Register new module routes via `AppRouter.registerFeatureRoute('/path', builder)` without modifying central `switch` logic across parallel teams.
- Declare route authorization with `RouteGuardPolicy` (`RouteAccessLevel.public`, `authenticated`, or `roleRestricted` with `allowedRoles`) and evaluate via `AppRouter.evaluateGuard(...)` or `AppRouter.generateRoute(..., enforceGuards: true)`.
- Parse external links and query parameters (`resq://app/shell?tab=1`) with `AppRouter.normalizeRoutePath`.

---

## 5. Performance & Multi-Device Standards

- **60 / 120 Hz List Virtualization**: Always use `ListView.separated`, `ListView.builder`, or `CustomScrollView` + `SliverList.separated` for feeds; avoid eager `.map(...).toList()` spreads inside scrollable `Column`/`ListView` children.
- **Responsive Breakpoints**: Use `ResponsiveContent` and `ResponsiveLayoutBuilder` (`DeviceSizeClass.compact < 600dp`, `medium 600–839dp`, `expanded >= 840dp`) across phones, tablets, foldables, desktop, and web.
- **Independent Testing**: Override `RepositoryRegistry.configureForTest(...)` and `AppConfig.configureForTest(...)` in tests and reset them in `addTearDown`.
