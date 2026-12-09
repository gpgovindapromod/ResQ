import 'package:flutter/foundation.dart';

/// Supported deployment environments configured at build time via `--dart-define`.
enum AppFlavor { dev, staging, prod }

/// Feature gates for progressive rollouts and future optional modules
/// (analytics, real-time sockets, offline SQLite sync, subscriptions).
@immutable
class FeatureFlags {
  final bool offlineModeFirst;
  final bool liveMapTileCaching;
  final bool realtimeUpdatesEnabled;
  final bool pushNotificationsEnabled;
  final bool analyticsEnabled;
  final bool subscriptionsEnabled;

  const FeatureFlags({
    this.offlineModeFirst = true,
    this.liveMapTileCaching = true,
    this.realtimeUpdatesEnabled = false,
    this.pushNotificationsEnabled = false,
    this.analyticsEnabled = false,
    this.subscriptionsEnabled = false,
  });
}

/// Centralized, immutable runtime configuration read from compile-time `--dart-define`s.
@immutable
class AppConfig {
  final AppFlavor flavor;
  final String apiBaseUrl;
  final String graphQlEndpoint;
  final Duration networkTimeout;
  final FeatureFlags features;

  const AppConfig({
    required this.flavor,
    required this.apiBaseUrl,
    required this.graphQlEndpoint,
    required this.networkTimeout,
    required this.features,
  });

  static AppConfig _current = AppConfig.fromEnvironment();

  static AppConfig get current => _current;

  bool get hasConfiguredBackend => apiBaseUrl.trim().isNotEmpty;

  factory AppConfig.fromEnvironment() {
    const rawEnv = String.fromEnvironment('APP_ENV', defaultValue: 'dev');
    const apiBase = String.fromEnvironment('API_BASE_URL');
    const gqlPath = String.fromEnvironment('GRAPHQL_ENDPOINT');
    const timeoutMs = int.fromEnvironment('REQUEST_TIMEOUT_MS', defaultValue: 10000);
    const liveTiles = bool.fromEnvironment('ENABLE_LIVE_MAP_TILES', defaultValue: true);
    const analytics = bool.fromEnvironment('ENABLE_ANALYTICS', defaultValue: false);
    const realtime = bool.fromEnvironment('ENABLE_REALTIME', defaultValue: false);
    const push = bool.fromEnvironment('ENABLE_PUSH_NOTIFICATIONS', defaultValue: false);
    const subs = bool.fromEnvironment('ENABLE_SUBSCRIPTIONS', defaultValue: false);

    final flavor = AppFlavor.values.firstWhere(
      (f) => f.name == rawEnv.toLowerCase(),
      orElse: () => AppFlavor.dev,
    );

    return AppConfig(
      flavor: flavor,
      apiBaseUrl: apiBase,
      graphQlEndpoint: gqlPath,
      networkTimeout: Duration(milliseconds: timeoutMs.clamp(1000, 60000)),
      features: FeatureFlags(
        offlineModeFirst: apiBase.isEmpty,
        liveMapTileCaching: liveTiles,
        realtimeUpdatesEnabled: realtime,
        pushNotificationsEnabled: push,
        analyticsEnabled: analytics,
        subscriptionsEnabled: subs,
      ),
    );
  }

  /// Overrides the active configuration in tests without restarting the isolate.
  @visibleForTesting
  static void configureForTest(AppConfig config) {
    _current = config;
  }

  /// Restores environment-derived configuration after tests.
  @visibleForTesting
  static void reset() {
    _current = AppConfig.fromEnvironment();
  }
}
