import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../config/api_config.dart';
import '../models/app_models.dart';
import 'app_state_service.dart';
import 'location_service.dart';
import 'supabase_auth_service.dart';
import 'supabase_realtime_watcher.dart';

enum ShelterLoadStatus {
  idle,
  loading,
  loaded,
  empty,
  networkUnavailable,
  serverError,
}

/// Live Supabase + PostGIS (`nearby_shelters` RPC) & Realtime watcher for
/// relief shelters with explicit offline-cache awareness and reference-counted
/// subscription lifecycle.
class ShelterSyncService extends ChangeNotifier {
  ShelterSyncService._();
  static final ShelterSyncService instance = ShelterSyncService._();

  ShelterLoadStatus _loadStatus = ShelterLoadStatus.idle;
  String? _errorMessage;
  bool _isRefreshing = false;
  int _activeObservers = 0;
  int _generation = 0;

  late final SupabaseRealtimeWatcher _watcher = SupabaseRealtimeWatcher(
    table: 'shelters',
    onPostgresChange: handleRealtimePayloadForTest,
    onPollOrReconnect: refreshShelters,
    shouldWatch: () =>
        _activeObservers > 0 && SupabaseAuthService.instance.hasSession,
    onConnectionChanged: notifyListeners,
  );

  ShelterLoadStatus get loadStatus => _loadStatus;
  String? get errorMessage => _errorMessage;
  bool get isRealtimeConnected => _watcher.isConnected;
  bool get isUsingCachedData => AppStateService.instance.sheltersUsingCachedData;
  DateTime? get lastUpdatedAt => AppStateService.instance.sheltersLastSyncedAt;
  bool get isWatching => _activeObservers > 0 && _watcher.hasActiveTimer;

  @visibleForTesting
  bool get hasActiveTimersForTest => _watcher.hasActiveTimer;

  @visibleForTesting
  void setWebSocketConnectorForTest(RealtimeWebSocketConnector? connector) {
    _watcher.setConnectorForTest(connector);
  }

  /// Registers an active UI observer (e.g., ShelterScreen / ShelterDetailsScreen)
  /// and starts Realtime/fallback observation only when authenticated and online.
  void acquireWatch() {
    _activeObservers++;
    reconcileWatcher();
  }

  /// Releases a UI observer and immediately cancels timers & sockets when none remain.
  void releaseWatch() {
    if (_activeObservers > 0) {
      _activeObservers--;
    }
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

  void stopWatching() {
    _activeObservers = 0;
    _watcher.stop();
  }

  void clearOnLogout() {
    _generation++;
    _activeObservers = 0;
    _watcher.stop();
    _isRefreshing = false;
    _loadStatus = ShelterLoadStatus.idle;
    _errorMessage = null;
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    clearOnLogout();
    _watcher.setConnectorForTest(null);
  }

  /// Loads live shelters from Supabase (using PostGIS `nearby_shelters` RPC
  /// when live GPS is available and [useNearbyRpc] is true, or direct RLS-filtered
  /// table read otherwise). Never treats static MockData as live DB records.
  Future<void> refreshShelters({
    bool useNearbyRpc = true,
    double radiusKm = 100.0,
  }) async {
    if (_isRefreshing) return;
    final opGen = _generation;
    final state = AppStateService.instance;
    final supa = SupabaseAuthService.instance;
    final loc = LocationService.instance;

    if (!supa.isConfigured || !supa.hasSession) {
      if (state.isOffline) {
        _loadStatus = ShelterLoadStatus.networkUnavailable;
        _errorMessage = state.sheltersUsingCachedData
            ? 'Offline mode — displaying cached shelter data.'
            : 'Offline mode — sign in online to load verified relief camps.';
        notifyListeners();
      }
      return;
    }

    if (state.isOffline) {
      if (!state.sheltersUsingCachedData) {
        state.replaceSyncedShelters(const [], isFromCache: false);
      } else {
        state.markSheltersCached();
      }
      _loadStatus = ShelterLoadStatus.networkUnavailable;
      _errorMessage = state.sheltersUsingCachedData
          ? 'Network unavailable — showing cached shelter data.'
          : 'Network unavailable and no cached shelter data stored yet.';
      notifyListeners();
      return;
    }

    _isRefreshing = true;
    _loadStatus = ShelterLoadStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      final usePostGis = useNearbyRpc && loc.hasLiveFix;
      final SupabaseHttpResponse res;
      if (ApiConfig.isFastApiConfigured) {
        final token = supa.session?.accessToken;
        res = usePostGis
            ? await ApiConfig.request(
                'POST',
                '/api/v1/shelters/nearby',
                token: token,
                body: {
                  'lat': loc.currentLatLng.latitude,
                  'lng': loc.currentLatLng.longitude,
                  'radius_km': radiusKm,
                },
              )
            : await ApiConfig.request(
                'GET',
                '/api/v1/shelters',
                token: token,
              );
      } else if (usePostGis) {
        res = await supa.sendAuthenticatedRest(
          'POST',
          '/rest/v1/rpc/nearby_shelters',
          body: {
            'p_lat': loc.currentLatLng.latitude,
            'p_lng': loc.currentLatLng.longitude,
            'p_radius_km': radiusKm,
          },
        );
      } else {
        res = await supa.sendAuthenticatedRest(
          'GET',
          '/rest/v1/shelters',
          queryParameters: {
            'select':
                'id,name,description,address,district,latitude,longitude,current_occupancy,max_capacity,operational_status,verification_status,amenities,resources,has_medical,pets_allowed,phone,contact_name,intake_note,critical_note,is_active,updated_at',
            'order': 'name.asc',
            'limit': '100',
          },
        );
      }

      if (opGen != _generation || !supa.hasSession || state.isOffline) {
        return;
      }

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        final parsed = <ShelterInfo>[];
        if (decoded is List) {
          final origin = loc.hasLiveFix ? loc.currentLatLng : null;
          for (final raw in decoded) {
            if (raw is! Map<String, dynamic>) continue;
            final item = ShelterInfo.fromServerRow(raw, userLocation: origin);
            if (item.id.isNotEmpty) {
              parsed.add(item);
            }
          }
        }
        state.replaceSyncedShelters(
          parsed,
          syncedAt: DateTime.now().toUtc(),
          isFromCache: false,
        );
        _loadStatus =
            parsed.isEmpty ? ShelterLoadStatus.empty : ShelterLoadStatus.loaded;
        _errorMessage = null;
        reconcileWatcher();
        notifyListeners();
        return;
      }

      if (state.sheltersUsingCachedData && state.shelters.isNotEmpty) {
        state.markSheltersCached();
      } else {
        state.replaceSyncedShelters(const [], isFromCache: false);
      }
      _loadStatus = ShelterLoadStatus.serverError;
      _errorMessage = _extractError(res);
      notifyListeners();
    } on SocketException catch (_) {
      if (opGen != _generation) return;
      _handleNetworkFailure();
    } on TimeoutException catch (_) {
      if (opGen != _generation) return;
      _handleNetworkFailure();
    } catch (e) {
      if (opGen != _generation) return;
      if (state.sheltersUsingCachedData && state.shelters.isNotEmpty) {
        state.markSheltersCached();
      } else {
        state.replaceSyncedShelters(const [], isFromCache: false);
      }
      _loadStatus = ShelterLoadStatus.serverError;
      _errorMessage = e.toString();
      notifyListeners();
    } finally {
      _isRefreshing = false;
    }
  }

  void _handleNetworkFailure() {
    final state = AppStateService.instance;
    if (state.sheltersUsingCachedData && state.shelters.isNotEmpty) {
      state.markSheltersCached();
      _errorMessage = 'Network unavailable — showing cached shelter data.';
    } else {
      state.replaceSyncedShelters(const [], isFromCache: false);
      _errorMessage = 'Network unavailable. Check your connection and retry.';
    }
    _loadStatus = ShelterLoadStatus.networkUnavailable;
    notifyListeners();
  }

  Future<void> onConnectivityRestored() async {
    final opGen = _generation;
    if (AppStateService.instance.isOffline) return;
    if (!SupabaseAuthService.instance.hasSession ||
        !SupabaseAuthService.instance.isConfigured) {
      return;
    }
    if (_activeObservers <= 0 && !AppStateService.instance.sheltersSyncedFromCloud) {
      return;
    }
    await refreshShelters();
    if (opGen != _generation) return;
    reconcileWatcher();
  }

  @visibleForTesting
  void handleRealtimePayloadForTest(Map<String, dynamic> payload) {
    final data = payload['data'] is Map<String, dynamic>
        ? payload['data'] as Map<String, dynamic>
        : payload;
    final eventType =
        (data['type'] as String? ?? payload['event'] as String? ?? '').toUpperCase();
    final oldRecord = data['old_record'] is Map<String, dynamic>
        ? data['old_record'] as Map<String, dynamic>
        : null;
    if (eventType == 'DELETE' && oldRecord != null) {
      final deletedId = (oldRecord['id'] as String? ?? '').trim();
      if (deletedId.isNotEmpty) {
        AppStateService.instance.removeSyncedShelter(deletedId);
        notifyListeners();
      }
      return;
    }

    final record = data['record'] is Map<String, dynamic>
        ? data['record'] as Map<String, dynamic>
        : (data['new'] is Map<String, dynamic>
            ? data['new'] as Map<String, dynamic>
            : null);
    if (record == null) return;

    final item = ShelterInfo.fromServerRow(
      record,
      userLocation: LocationService.instance.hasLiveFix
          ? LocationService.instance.currentLatLng
          : null,
    );
    if (item.id.isEmpty) return;

    if (!item.isActive ||
        item.verification != VerificationStatus.verified ||
        item.operationalStatus == 'standby') {
      AppStateService.instance.removeSyncedShelter(item.id);
    } else {
      AppStateService.instance.upsertSyncedShelter(item);
    }
    _loadStatus = AppStateService.instance.shelters.isEmpty
        ? ShelterLoadStatus.empty
        : ShelterLoadStatus.loaded;
    notifyListeners();
  }

  String _extractError(SupabaseHttpResponse res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final msg = decoded['message'] ?? decoded['error'] ?? decoded['details'];
        if (msg is String && msg.trim().isNotEmpty) return msg.trim();
      }
    } catch (_) {}
    return 'Failed to load shelters (${res.statusCode})';
  }
}
