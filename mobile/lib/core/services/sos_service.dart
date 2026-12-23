import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/rbac.dart';
import '../config/api_config.dart';
import '../config/app_config.dart';
import '../models/sos_models.dart';
import 'app_state_service.dart';
import 'auth_service.dart';
import 'location_service.dart';
import 'supabase_auth_service.dart';

/// Lightweight WebSocket abstraction enabling deterministic tests for Realtime.
abstract interface class SosRealtimeSocket {
  Stream<dynamic> get stream;
  void add(String data);
  Future<void> close();
}

class _IoSosRealtimeSocket implements SosRealtimeSocket {
  final WebSocket _socket;
  _IoSosRealtimeSocket(this._socket);

  @override
  Stream<dynamic> get stream => _socket;

  @override
  void add(String data) => _socket.add(data);

  @override
  Future<void> close() => _socket.close();
}

typedef SosWebSocketConnector = Future<SosRealtimeSocket> Function(Uri uri);

/// Offline-first, idempotent, Realtime + polling-fallback SOS service backed by
/// Supabase `public.sos_events` and `submit_sos_event` RPC.
class SosService extends ChangeNotifier {
  SosService._();
  static final SosService instance = SosService._();

  static const String _storageKey = 'offline_sos_requests_v1';
  static final Random _rand = Random.secure();

  final List<SosRequestItem> _requests = [];
  bool _initialized = false;
  bool _isFlushing = false;
  bool _isRefreshing = false;
  bool _realtimeConnected = false;
  bool _disposedWatch = false;
  int _refCounter = 1;
  int _reconnectAttempts = 0;
  int _generation = 0;

  SosRealtimeSocket? _socket;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _heartbeatTimer;
  Timer? _pollingTimer;
  Timer? _reconnectTimer;
  Timer? _retryQueueTimer;
  SosWebSocketConnector? _socketConnectorForTest;

  List<SosRequestItem> get requests => List.unmodifiable(_requests);

  int get unsentCount => _requests.where((r) => r.isUnsentOffline).length;

  bool get isRealtimeConnected => _realtimeConnected;

  bool get hasActiveConfirmedSos => _requests.any(
        (r) => r.syncState.isServerConfirmed && !r.serverStatus.isTerminal,
      );

  bool get _needsWatching => unsentCount > 0 || hasActiveConfirmedSos;

  @visibleForTesting
  bool get hasActiveTimersForTest =>
      (_pollingTimer?.isActive ?? false) ||
      (_reconnectTimer?.isActive ?? false) ||
      (_heartbeatTimer?.isActive ?? false) ||
      (_retryQueueTimer?.isActive ?? false);

  SosRequestItem? get latestRequest => _requests.isEmpty ? null : _requests.first;

  @visibleForTesting
  void setWebSocketConnectorForTest(SosWebSocketConnector? connector) {
    _socketConnectorForTest = connector;
  }

  @visibleForTesting
  Future<void> resetForTest({bool clearPrefs = true}) async {
    _generation++;
    stopWatching();
    _retryQueueTimer?.cancel();
    _retryQueueTimer = null;
    _requests.clear();
    _initialized = false;
    _isFlushing = false;
    _isRefreshing = false;
    _socketConnectorForTest = null;
    if (clearPrefs) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_storageKey);
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Hydrates locally persisted SOS queue/history across app restarts.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final loaded = <SosRequestItem>[];
          final seenKeys = <String>{};
          for (final entry in decoded) {
            if (entry is Map) {
              final item =
                  SosRequestItem.fromJson(Map<String, dynamic>.from(entry));
              if (item.clientRequestId.isNotEmpty &&
                  seenKeys.add(item.clientRequestId)) {
                loaded.add(item);
              }
            }
          }
          _requests
            ..clear()
            ..addAll(loaded);
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(_requests.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  String _generateClientRequestId() {
    final ts = DateTime.now().toUtc().microsecondsSinceEpoch.toRadixString(36);
    final hex = List.generate(
      8,
      (_) => _rand.nextInt(16).toRadixString(16),
    ).join();
    return 'sos_${ts}_$hex';
  }

  /// Creates an SOS locally immediately and attempts cloud confirmation via
  /// `rpc/submit_sos_event`. Never reports confirmed unless Supabase returns a row.
  Future<SosRequestItem?> submitSos({
    required SosEmergencyType emergencyType,
    String details = '',
  }) async {
    await init();
    final state = AppStateService.instance;
    if (!state.hasPermission(AppPermission.triggerSos)) {
      return null;
    }

    final supa = SupabaseAuthService.instance;
    final loc = LocationService.instance;
    final coords = loc.currentLatLng;
    final resolvedLocality = loc.hasLiveFix && loc.locationName.trim().isNotEmpty
        ? loc.locationName.trim()
        : (state.userLocation.trim().isNotEmpty
            ? state.userLocation.trim()
            : 'Kollam, Kerala');

    final userId = supa.session?.userId ??
        (AuthService.isGuestSync ? 'guest' : 'local-user');

    final initial = SosRequestItem(
      clientRequestId: _generateClientRequestId(),
      userId: userId,
      latitude: coords.latitude,
      longitude: coords.longitude,
      locality: resolvedLocality,
      emergencyType: emergencyType,
      details: details.trim(),
      clientCreatedAt: DateTime.now().toUtc(),
      syncState: SosSyncState.queuedOffline,
    );

    _requests.insert(0, initial);
    await _persist();
    notifyListeners();

    if (state.isOffline || !supa.isConfigured) {
      return latestRequest;
    }

    if (!supa.hasSession) {
      _replaceItem(
        initial.copyWith(
          syncState: SosSyncState.authRequired,
          lastError: 'Sign in with a verified account to send SOS to control room.',
        ),
      );
      await _persist();
      notifyListeners();
      return _findByClientId(initial.clientRequestId);
    }

    return _sendItem(initial);
  }

  Future<SosRequestItem> _sendItem(SosRequestItem target) async {
    final opGen = _generation;
    final supa = SupabaseAuthService.instance;
    final sending = target.copyWith(
      syncState: SosSyncState.sending,
      clearError: true,
    );
    _replaceItem(sending);
    notifyListeners();

    try {
      final res = ApiConfig.isFastApiConfigured
          ? await ApiConfig.request(
              'POST',
              '/api/v1/sos',
              token: supa.session?.accessToken,
              body: {
                'client_request_id': target.clientRequestId,
                'latitude': target.latitude,
                'longitude': target.longitude,
                'locality': target.locality,
                'emergency_type': target.emergencyType.dbKey,
                'details': target.details,
                'client_created_at':
                    target.clientCreatedAt.toUtc().toIso8601String(),
              },
            )
          : await supa.sendAuthenticatedRest(
              'POST',
              '/rest/v1/rpc/submit_sos_event',
              body: {
                'p_client_request_id': target.clientRequestId,
                'p_latitude': target.latitude,
                'p_longitude': target.longitude,
                'p_locality': target.locality,
                'p_emergency_type': target.emergencyType.dbKey,
                'p_details': target.details,
                'p_client_created_at':
                    target.clientCreatedAt.toUtc().toIso8601String(),
              },
            );
      if (opGen != _generation) return target;

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        Map<String, dynamic>? row;
        if (decoded is Map<String, dynamic>) {
          row = decoded;
        } else if (decoded is List &&
            decoded.isNotEmpty &&
            decoded.first is Map<String, dynamic>) {
          row = decoded.first as Map<String, dynamic>;
        }
        if (row != null && (row['id'] as String? ?? '').trim().isNotEmpty) {
          final confirmed = SosRequestItem.fromServerRow(row, localFallback: target);
          _replaceItem(confirmed);
          await _persist();
          notifyListeners();
          ensureWatching();
          return confirmed;
        }
      }

      final errMsg = _extractRpcError(res);
      if (res.statusCode == 401 || res.statusCode == 403 || res.body.contains('42501')) {
        final blocked = target.copyWith(
          syncState: res.statusCode == 401
              ? SosSyncState.authRequired
              : SosSyncState.rejectedByServer,
          lastError: errMsg,
          retryCount: target.retryCount + 1,
        );
        _replaceItem(blocked);
        await _persist();
        notifyListeners();
        return blocked;
      }

      return await _markWaitingForRetry(target, errMsg);
    } on SupabaseAuthException catch (e) {
      return _markWaitingForRetry(target, e.message);
    } catch (e) {
      return _markWaitingForRetry(target, e.toString());
    }
  }

  Future<SosRequestItem> _markWaitingForRetry(
    SosRequestItem target,
    String errorMessage,
  ) async {
    final queued = target.copyWith(
      syncState: SosSyncState.queuedOffline,
      lastError: errorMessage,
      retryCount: target.retryCount + 1,
    );
    _replaceItem(queued);
    await _persist();
    notifyListeners();
    _scheduleQueueRetry();
    return queued;
  }

  void _scheduleQueueRetry() {
    if (_retryQueueTimer != null && _retryQueueTimer!.isActive) return;
    if (AppStateService.instance.isOffline ||
        !SupabaseAuthService.instance.isConfigured ||
        !SupabaseAuthService.instance.hasSession ||
        unsentCount == 0) {
      return;
    }
    final timerGen = _generation;
    _retryQueueTimer = Timer(const Duration(seconds: 6), () {
      if (timerGen != _generation) return;
      unawaited(flushQueue());
    });
  }

  /// Retries all unsent/queued SOS requests in chronological order using their
  /// original `clientRequestId` so server uniqueness prevents duplicate rows.
  Future<int> flushQueue() async {
    final opGen = _generation;
    await init();
    if (opGen != _generation || _isFlushing) return 0;
    final state = AppStateService.instance;
    final supa = SupabaseAuthService.instance;
    if (state.isOffline || !supa.isConfigured || !supa.hasSession || unsentCount == 0) {
      return 0;
    }

    _isFlushing = true;
    var sentNow = 0;
    try {
      final valid = await supa.restoreAndValidateSession(isOffline: false);
      if (!valid || opGen != _generation) return 0;

      // Flush oldest queued items first so emergency sequence stays accurate.
      final pending = _requests
          .where(
            (r) =>
                r.syncState == SosSyncState.queuedOffline ||
                r.syncState == SosSyncState.authRequired,
          )
          .toList()
          .reversed
          .toList();

      for (final item in pending) {
        if (opGen != _generation || state.isOffline) break;
        final res = await _sendItem(item);
        if (opGen != _generation) break;
        if (res.syncState.isServerConfirmed) {
          sentNow++;
        }
      }
    } finally {
      _isFlushing = false;
    }
    return sentNow;
  }

  /// Cancels a server-confirmed SOS while it is still `open` or `acknowledged`.
  Future<bool> cancelConfirmedSos(String serverId) async {
    final supa = SupabaseAuthService.instance;
    if (!supa.isConfigured || !supa.hasSession || serverId.trim().isEmpty) {
      return false;
    }
    try {
      final res = ApiConfig.isFastApiConfigured
          ? await ApiConfig.request(
              'POST',
              '/api/v1/sos/${Uri.encodeComponent(serverId)}/cancel',
              token: supa.session?.accessToken,
            )
          : await supa.sendAuthenticatedRest(
              'PATCH',
              '/rest/v1/sos_events',
              queryParameters: {'id': 'eq.$serverId'},
              extraHeaders: const {'Prefer': 'return=representation'},
              body: {'status': 'cancelled'},
            );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is List &&
            decoded.isNotEmpty &&
            decoded.first is Map<String, dynamic>) {
          final updated = SosRequestItem.fromServerRow(
            decoded.first as Map<String, dynamic>,
            localFallback: _findByServerId(serverId),
          );
          _replaceItem(updated);
          await _persist();
          if (!_needsWatching) {
            stopWatching();
          } else {
            notifyListeners();
          }
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  /// Fetches the user's latest server SOS rows (`GET /rest/v1/sos_events`) and
  /// reconciles confirmed status updates. Used both as safe polling fallback
  /// and on Realtime reconnect recovery.
  Future<void> refreshActiveStatuses() async {
    await init();
    if (_isRefreshing) return;
    final opGen = _generation;
    final state = AppStateService.instance;
    final supa = SupabaseAuthService.instance;
    final uid = supa.session?.userId ?? '';
    if (state.isOffline || !supa.isConfigured || !supa.hasSession || uid.isEmpty) {
      return;
    }

    _isRefreshing = true;
    try {
      final res = ApiConfig.isFastApiConfigured
          ? await ApiConfig.request(
              'GET',
              '/api/v1/sos',
              token: supa.session?.accessToken,
            )
          : await supa.sendAuthenticatedRest(
              'GET',
              '/rest/v1/sos_events',
              queryParameters: {
                'user_id': 'eq.$uid',
                'select': '*',
                'order': 'created_at.desc',
                'limit': '10',
              },
            );
      if (opGen != _generation) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          var changed = false;
          for (final rawRow in decoded) {
            if (rawRow is! Map<String, dynamic>) continue;
            final clientReqId = (rawRow['client_request_id'] as String? ?? '').trim();
            final serverId = (rawRow['id'] as String? ?? '').trim();
            final existing = (clientReqId.isNotEmpty ? _findByClientId(clientReqId) : null) ??
                (serverId.isNotEmpty ? _findByServerId(serverId) : null);
            final updated =
                SosRequestItem.fromServerRow(rawRow, localFallback: existing);
            if (existing != null) {
              _replaceItem(updated);
              changed = true;
            } else if (_requests.length < 15) {
              _requests.add(updated);
              changed = true;
            }
          }
          if (changed) {
            _requests.sort((a, b) => b.clientCreatedAt.compareTo(a.clientCreatedAt));
            await _persist();
            if (!_needsWatching) {
              stopWatching();
            } else {
              notifyListeners();
            }
          } else if (!_needsWatching && hasActiveTimersForTest) {
            stopWatching();
          }
        }
      }
    } catch (_) {
    } finally {
      _isRefreshing = false;
    }
  }

  /// Called when connectivity is restored or user switches back online.
  Future<void> onConnectivityRestored() async {
    final opGen = _generation;
    await flushQueue();
    if (opGen != _generation) return;
    if (!_needsWatching) {
      stopWatching();
      return;
    }
    await refreshActiveStatuses();
    if (opGen != _generation) return;
    if (_needsWatching) {
      ensureWatching();
    } else {
      stopWatching();
    }
  }

  /// Called when the app returns to the foreground.
  Future<void> onAppResumed() async {
    final opGen = _generation;
    if (AppStateService.instance.isOffline) return;
    if (unsentCount > 0) {
      await flushQueue();
      if (opGen != _generation) return;
    }
    if (_needsWatching) {
      await refreshActiveStatuses();
      if (opGen != _generation) return;
      ensureWatching();
    } else {
      stopWatching();
    }
  }

  /// Starts Supabase Realtime subscription when enabled, with automatic safe
  /// polling fallback while offline/disconnected or reconnecting.
  void ensureWatching() {
    final config = AppConfig.current;
    final state = AppStateService.instance;
    final supa = SupabaseAuthService.instance;
    if (state.isOffline ||
        !supa.isConfigured ||
        !supa.hasSession ||
        !_needsWatching) {
      if (hasActiveTimersForTest || _socket != null || _realtimeConnected) {
        stopWatching();
      }
      return;
    }

    _disposedWatch = false;
    _ensurePollingFallback();

    if (config.features.realtimeUpdatesEnabled &&
        !_realtimeConnected &&
        _socket == null) {
      unawaited(_connectRealtime(_generation));
    }
  }

  void _ensurePollingFallback() {
    if (_disposedWatch ||
        AppStateService.instance.isOffline ||
        !SupabaseAuthService.instance.hasSession ||
        !_needsWatching) {
      return;
    }
    if (_pollingTimer != null && _pollingTimer!.isActive) return;
    final timerGen = _generation;
    _pollingTimer = Timer.periodic(const Duration(seconds: 8), (t) {
      if (_disposedWatch ||
          timerGen != _generation ||
          AppStateService.instance.isOffline ||
          !SupabaseAuthService.instance.hasSession ||
          !_needsWatching) {
        stopWatching();
        return;
      }
      if (!_realtimeConnected) {
        unawaited(refreshActiveStatuses());
      }
    });
  }

  Future<void> _connectRealtime(int opGen) async {
    final config = AppConfig.current;
    final supa = SupabaseAuthService.instance;
    final session = supa.session;
    if (_disposedWatch ||
        opGen != _generation ||
        !_needsWatching ||
        session == null ||
        session.accessToken.isEmpty ||
        session.userId.isEmpty ||
        !config.hasConfiguredSupabase) {
      return;
    }

    try {
      final base = Uri.parse(config.supabaseUrl.trim());
      final scheme = base.scheme == 'http' ? 'ws' : 'wss';
      final wsUri = base.replace(
        scheme: scheme,
        path: '/realtime/v1/websocket',
        queryParameters: {
          'apikey': config.supabaseAnonKey.trim(),
          'vsn': '1.0.0',
        },
      );

      final connector = _socketConnectorForTest ??
          ((Uri u) async => _IoSosRealtimeSocket(
              await WebSocket.connect(u.toString()).timeout(config.networkTimeout)));
      final sock = await connector(wsUri);
      if (_disposedWatch ||
          opGen != _generation ||
          AppStateService.instance.isOffline ||
          !supa.hasSession ||
          !_needsWatching) {
        await sock.close();
        return;
      }

      _socket = sock;
      _socketSub = sock.stream.listen(
        (raw) {
          if (_disposedWatch || opGen != _generation) return;
          if (raw is String) {
            _onRealtimeMessage(raw, opGen);
          }
        },
        onError: (_) {
          if (_disposedWatch || opGen != _generation) return;
          _handleSocketDisconnected(opGen);
        },
        onDone: () {
          if (_disposedWatch || opGen != _generation) return;
          _handleSocketDisconnected(opGen);
        },
      );

      final joinRef = (_refCounter++).toString();
      sock.add(
        jsonEncode({
          'topic': 'realtime:public:sos_events',
          'event': 'phx_join',
          'payload': {
            'config': {
              'broadcast': {'self': false},
              'presence': {'key': ''},
              'postgres_changes': [
                {
                  'event': '*',
                  'schema': 'public',
                  'table': 'sos_events',
                  'filter': 'user_id=eq.${session.userId}',
                }
              ],
            },
            'access_token': session.accessToken,
          },
          'ref': joinRef,
        }),
      );

      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (t) {
        if (_disposedWatch || opGen != _generation) {
          t.cancel();
          return;
        }
        final s = _socket;
        if (s == null) return;
        try {
          s.add(
            jsonEncode({
              'topic': 'phoenix',
              'event': 'heartbeat',
              'payload': const <String, dynamic>{},
              'ref': (_refCounter++).toString(),
            }),
          );
        } catch (_) {
          _handleSocketDisconnected(opGen);
        }
      });
    } catch (_) {
      if (_disposedWatch || opGen != _generation) return;
      _handleSocketDisconnected(opGen);
    }
  }

  void _onRealtimeMessage(String raw, int opGen) {
    if (_disposedWatch || opGen != _generation) return;
    try {
      final msg = jsonDecode(raw);
      if (msg is! Map<String, dynamic>) return;
      final event = msg['event'] as String? ?? '';
      final payload = msg['payload'];

      if (event == 'phx_reply' && payload is Map<String, dynamic>) {
        if (payload['status'] == 'ok') {
          _realtimeConnected = true;
          _reconnectAttempts = 0;
          notifyListeners();
          // Reconcile any missed updates while disconnected.
          unawaited(refreshActiveStatuses());
        } else {
          _handleSocketDisconnected(opGen);
        }
        return;
      }

      if (event == 'postgres_changes' && payload is Map<String, dynamic>) {
        handleRealtimePayloadForTest(payload);
      }
    } catch (_) {}
  }

  /// Processes a `postgres_changes` payload (`data.record`) and updates matching
  /// confirmed SOS records reactively.
  @visibleForTesting
  void handleRealtimePayloadForTest(Map<String, dynamic> payload) {
    final data = payload['data'] is Map<String, dynamic>
        ? payload['data'] as Map<String, dynamic>
        : payload;
    final record = data['record'] is Map<String, dynamic>
        ? data['record'] as Map<String, dynamic>
        : (data['new'] is Map<String, dynamic> ? data['new'] as Map<String, dynamic> : null);
    if (record == null) return;

    final serverId = (record['id'] as String? ?? '').trim();
    final clientReqId = (record['client_request_id'] as String? ?? '').trim();
    if (serverId.isEmpty && clientReqId.isEmpty) return;

    final existing = (clientReqId.isNotEmpty ? _findByClientId(clientReqId) : null) ??
        (serverId.isNotEmpty ? _findByServerId(serverId) : null);
    final updated = SosRequestItem.fromServerRow(record, localFallback: existing);

    if (existing != null) {
      _replaceItem(updated);
    } else {
      _requests.insert(0, updated);
    }
    unawaited(_persist());
    if (!_needsWatching) {
      stopWatching();
    } else {
      notifyListeners();
    }
  }

  void _handleSocketDisconnected(int opGen) {
    _realtimeConnected = false;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _socketSub?.cancel();
    _socketSub = null;
    _socket = null;
    notifyListeners();

    if (_disposedWatch ||
        opGen != _generation ||
        AppStateService.instance.isOffline ||
        !SupabaseAuthService.instance.hasSession ||
        !_needsWatching) {
      if (!_needsWatching && hasActiveTimersForTest) {
        stopWatching();
      }
      return;
    }

    _ensurePollingFallback();
    if (_reconnectTimer != null && _reconnectTimer!.isActive) return;

    final delaySec = min(30, 2 << min(_reconnectAttempts, 4));
    _reconnectAttempts++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (_disposedWatch || opGen != _generation) return;
      ensureWatching();
    });
  }

  void stopWatching() {
    _generation++;
    _disposedWatch = true;
    _realtimeConnected = false;
    _reconnectAttempts = 0;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _socketSub?.cancel();
    _socketSub = null;
    final sock = _socket;
    _socket = null;
    if (sock != null) {
      unawaited(sock.close());
    }
    notifyListeners();
  }

  Future<void> clearOnLogout() async {
    _generation++;
    stopWatching();
    _retryQueueTimer?.cancel();
    _retryQueueTimer = null;
    _requests.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {}
    notifyListeners();
  }

  SosRequestItem? _findByClientId(String clientId) {
    for (final item in _requests) {
      if (item.clientRequestId == clientId) return item;
    }
    return null;
  }

  SosRequestItem? _findByServerId(String serverId) {
    for (final item in _requests) {
      if (item.serverId == serverId) return item;
    }
    return null;
  }

  void _replaceItem(SosRequestItem next) {
    final idx = _requests.indexWhere(
      (r) =>
          r.clientRequestId == next.clientRequestId ||
          (next.serverId != null && r.serverId == next.serverId),
    );
    if (idx != -1) {
      _requests[idx] = next;
    } else {
      _requests.insert(0, next);
    }
  }

  String _extractRpcError(SupabaseHttpResponse res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final msg = decoded['message'] ?? decoded['error'] ?? decoded['details'];
        if (msg is String && msg.trim().isNotEmpty) return msg.trim();
      }
    } catch (_) {}
    return 'Server error (${res.statusCode})';
  }
}
