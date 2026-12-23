import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import '../models/app_models.dart';
import 'app_state_service.dart';
import 'location_service.dart';
import 'supabase_auth_service.dart';
import 'supabase_realtime_watcher.dart';

enum AlertLoadStatus { idle, loading, loaded, empty, networkUnavailable, serverError }

/// Live Supabase disaster alerts service with PostGIS targeting, offline caching,
/// and reference-counted Realtime watcher lifecycle.
class AlertSyncService extends ChangeNotifier {
  AlertSyncService._();
  static final AlertSyncService instance = AlertSyncService._();

  static const String _cacheKey = 'cached_alerts_v1';
  static const String _cacheTsKey = 'cached_alerts_ts_v1';

  final List<AlertNotice> _alerts = [];
  AlertLoadStatus _loadStatus = AlertLoadStatus.idle;
  String? _errorMessage;
  DateTime? _lastUpdatedAt;
  bool _isUsingCachedData = false;
  bool _isRefreshing = false;
  int _activeObservers = 0;
  int _generation = 0;

  late final SupabaseRealtimeWatcher _watcher = SupabaseRealtimeWatcher(
    table: 'alerts',
    onPostgresChange: handleRealtimePayloadForTest,
    onPollOrReconnect: refreshAlerts,
    shouldWatch: () =>
        _activeObservers > 0 && SupabaseAuthService.instance.hasSession,
    onConnectionChanged: notifyListeners,
  );

  List<AlertNotice> get alerts => List.unmodifiable(_alerts);
  AlertLoadStatus get loadStatus => _loadStatus;
  String? get errorMessage => _errorMessage;
  DateTime? get lastUpdatedAt => _lastUpdatedAt;
  bool get isUsingCachedData => _isUsingCachedData;
  bool get isRealtimeConnected => _watcher.isConnected;

  @visibleForTesting
  bool get hasActiveTimersForTest => _watcher.hasActiveTimer;

  @visibleForTesting
  void setWebSocketConnectorForTest(RealtimeWebSocketConnector? connector) {
    _watcher.setConnectorForTest(connector);
  }

  void acquireWatch() {
    _activeObservers++;
    reconcileWatcher();
  }

  void releaseWatch() {
    if (_activeObservers > 0) _activeObservers--;
    if (_activeObservers <= 0) {
      _activeObservers = 0;
      _watcher.stop(notify: false);
    }
  }

  void reconcileWatcher() {
    final state = AppStateService.instance;
    final supa = SupabaseAuthService.instance;
    if (_activeObservers > 0 &&
        !state.isOffline &&
        supa.isConfigured &&
        supa.hasSession) {
      _watcher.ensureWatching();
    } else {
      _watcher.stop(notify: _watcher.isConnected || _watcher.hasActiveTimer);
    }
  }

  void clearOnLogout() {
    _generation++;
    _activeObservers = 0;
    _watcher.stop(notify: false);
    _alerts.clear();
    _loadStatus = AlertLoadStatus.idle;
    _errorMessage = null;
    _lastUpdatedAt = null;
    _isUsingCachedData = false;
    _isRefreshing = false;
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    clearOnLogout();
    _watcher.setConnectorForTest(null);
  }

  Future<void> loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      final ts = prefs.getString(_cacheTsKey);
      _lastUpdatedAt = DateTime.tryParse(ts ?? '')?.toUtc();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _alerts
            ..clear()
            ..addAll(
              decoded
                  .whereType<Map<String, dynamic>>()
                  .map((r) => AlertNotice.fromJson(r)),
            );
          _isUsingCachedData = _alerts.isNotEmpty;
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  Future<void> _persistCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode(_alerts.map((a) => a.toJson()).toList()),
      );
      if (_lastUpdatedAt != null) {
        await prefs.setString(_cacheTsKey, _lastUpdatedAt!.toIso8601String());
      }
    } catch (_) {}
  }

  Future<void> refreshAlerts({bool includeHistorical = false}) async {
    if (_isRefreshing) return;
    final opGen = _generation;
    final state = AppStateService.instance;
    final supa = SupabaseAuthService.instance;
    if (!supa.isConfigured || !supa.hasSession) return;

    if (state.isOffline) {
      await loadCache();
      _loadStatus = AlertLoadStatus.networkUnavailable;
      _errorMessage = _isUsingCachedData
          ? 'Offline — showing cached alerts.'
          : 'Offline — no cached alerts stored.';
      notifyListeners();
      return;
    }

    _isRefreshing = true;
    _loadStatus = AlertLoadStatus.loading;
    notifyListeners();

    try {
      final loc = LocationService.instance;
      final SupabaseHttpResponse res;
      if (ApiConfig.isFastApiConfigured) {
        res = await ApiConfig.request(
          'POST',
          '/api/v1/alerts/active',
          token: supa.session?.accessToken,
          body: {
            if (loc.hasLiveFix) 'lat': loc.currentLatLng.latitude,
            if (loc.hasLiveFix) 'lng': loc.currentLatLng.longitude,
            'include_historical': includeHistorical,
          },
        );
      } else {
        res = await supa.sendAuthenticatedRest(
          'POST',
          '/rest/v1/rpc/get_active_alerts_for_location',
          body: {
            if (loc.hasLiveFix) 'p_lat': loc.currentLatLng.latitude,
            if (loc.hasLiveFix) 'p_lng': loc.currentLatLng.longitude,
            'p_include_historical': includeHistorical,
          },
        );
      }
      if (opGen != _generation) return;

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        final parsed = <AlertNotice>[];
        if (decoded is List) {
          for (final raw in decoded) {
            if (raw is Map<String, dynamic>) {
              parsed.add(AlertNotice.fromServerRow(raw));
            }
          }
        }
        _alerts
          ..clear()
          ..addAll(parsed);
        _lastUpdatedAt = DateTime.now().toUtc();
        _isUsingCachedData = false;
        _loadStatus =
            parsed.isEmpty ? AlertLoadStatus.empty : AlertLoadStatus.loaded;
        _errorMessage = null;
        unawaited(_persistCache());
        reconcileWatcher();
        notifyListeners();
        return;
      }

      _loadStatus = AlertLoadStatus.serverError;
      _errorMessage = 'Failed to load alerts (${res.statusCode}).';
      notifyListeners();
    } on SocketException catch (_) {
      if (opGen != _generation) return;
      _loadStatus = AlertLoadStatus.networkUnavailable;
      _errorMessage = 'Network unavailable.';
      notifyListeners();
    } catch (e) {
      if (opGen != _generation) return;
      _loadStatus = AlertLoadStatus.serverError;
      _errorMessage = e.toString();
      notifyListeners();
    } finally {
      _isRefreshing = false;
    }
  }

  @visibleForTesting
  void handleRealtimePayloadForTest(Map<String, dynamic> payload) {
    final data = payload['data'] is Map<String, dynamic>
        ? payload['data'] as Map<String, dynamic>
        : payload;
    final record = data['record'] is Map<String, dynamic>
        ? data['record'] as Map<String, dynamic>
        : (data['new'] is Map<String, dynamic>
            ? data['new'] as Map<String, dynamic>
            : null);
    if (record == null) return;
    final item = AlertNotice.fromServerRow(record);
    if (item.id.isEmpty) return;

    final idx = _alerts.indexWhere((a) => a.id == item.id);
    if (idx != -1) {
      _alerts[idx] = item;
    } else {
      _alerts.insert(0, item);
    }
    _lastUpdatedAt = DateTime.now().toUtc();
    _loadStatus = AlertLoadStatus.loaded;
    unawaited(_persistCache());
    notifyListeners();
  }
}
