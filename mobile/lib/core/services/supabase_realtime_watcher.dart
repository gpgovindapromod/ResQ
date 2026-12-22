import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../config/app_config.dart';
import 'app_state_service.dart';
import 'supabase_auth_service.dart';

/// Lightweight WebSocket abstraction allowing deterministic testing.
abstract interface class RealtimeSocket {
  Stream<dynamic> get stream;
  void add(String data);
  Future<void> close();
}

class _IoRealtimeSocket implements RealtimeSocket {
  final WebSocket _socket;
  _IoRealtimeSocket(this._socket);

  @override
  Stream<dynamic> get stream => _socket;

  @override
  void add(String data) => _socket.add(data);

  @override
  Future<void> close() => _socket.close();
}

typedef RealtimeWebSocketConnector = Future<RealtimeSocket> Function(Uri uri);

/// Reusable Supabase Realtime WebSocket watcher (Phoenix Channels v2) with
/// automatic exponential-backoff reconnect and safe polling fallback.
class SupabaseRealtimeWatcher {
  final String table;
  final String? filter;
  final void Function(Map<String, dynamic> payload) onPostgresChange;
  final Future<void> Function() onPollOrReconnect;
  final bool Function() shouldWatch;
  final VoidCallback? onConnectionChanged;

  SupabaseRealtimeWatcher({
    required this.table,
    this.filter,
    required this.onPostgresChange,
    required this.onPollOrReconnect,
    required this.shouldWatch,
    this.onConnectionChanged,
  });

  bool _connected = false;
  bool _disposed = false;
  int _refCounter = 1;
  int _reconnectAttempts = 0;
  int _generation = 0;

  RealtimeSocket? _socket;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _heartbeatTimer;
  Timer? _pollingTimer;
  Timer? _reconnectTimer;
  RealtimeWebSocketConnector? _connectorForTest;

  bool get isConnected => _connected;

  bool get hasActiveTimer =>
      (_pollingTimer?.isActive ?? false) ||
      (_reconnectTimer?.isActive ?? false) ||
      (_heartbeatTimer?.isActive ?? false);

  void setConnectorForTest(RealtimeWebSocketConnector? connector) {
    _connectorForTest = connector;
  }

  void ensureWatching() {
    final config = AppConfig.current;
    final state = AppStateService.instance;
    final supa = SupabaseAuthService.instance;

    if (state.isOffline || !supa.isConfigured || !supa.hasSession || !shouldWatch()) {
      if (hasActiveTimer || _socket != null || _connected) {
        stop();
      }
      return;
    }

    _disposed = false;
    _ensurePollingFallback();

    if (config.features.realtimeUpdatesEnabled && !_connected && _socket == null) {
      unawaited(_connect(_generation));
    }
  }

  void _ensurePollingFallback() {
    if (_disposed ||
        AppStateService.instance.isOffline ||
        !SupabaseAuthService.instance.hasSession ||
        !shouldWatch()) {
      return;
    }
    if (_pollingTimer != null && _pollingTimer!.isActive) return;
    final timerGen = _generation;
    _pollingTimer = Timer.periodic(const Duration(seconds: 8), (t) {
      if (_disposed ||
          timerGen != _generation ||
          AppStateService.instance.isOffline ||
          !SupabaseAuthService.instance.hasSession ||
          !shouldWatch()) {
        stop();
        return;
      }
      if (!_connected) {
        unawaited(onPollOrReconnect());
      }
    });
  }

  Future<void> _connect(int opGen) async {
    final config = AppConfig.current;
    final session = SupabaseAuthService.instance.session;
    if (_disposed ||
        opGen != _generation ||
        !shouldWatch() ||
        session == null ||
        session.accessToken.isEmpty ||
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

      final connector = _connectorForTest ??
          ((Uri u) async => _IoRealtimeSocket(
              await WebSocket.connect(u.toString()).timeout(config.networkTimeout)));
      final sock = await connector(wsUri);
      if (_disposed ||
          opGen != _generation ||
          AppStateService.instance.isOffline ||
          !SupabaseAuthService.instance.hasSession ||
          !shouldWatch()) {
        await sock.close();
        return;
      }

      _socket = sock;
      _socketSub = sock.stream.listen(
        (raw) {
          if (_disposed || opGen != _generation) return;
          if (raw is String) _onMessage(raw, opGen);
        },
        onError: (_) {
          if (_disposed || opGen != _generation) return;
          _onDisconnect(opGen);
        },
        onDone: () {
          if (_disposed || opGen != _generation) return;
          _onDisconnect(opGen);
        },
      );

      final changeConfig = <String, dynamic>{
        'event': '*',
        'schema': 'public',
        'table': table,
        if (filter != null && filter!.trim().isNotEmpty) 'filter': filter,
      };

      sock.add(
        jsonEncode({
          'topic': 'realtime:public:$table',
          'event': 'phx_join',
          'payload': {
            'config': {
              'broadcast': {'self': false},
              'presence': {'key': ''},
              'postgres_changes': [changeConfig],
            },
            'access_token': session.accessToken,
          },
          'ref': (_refCounter++).toString(),
        }),
      );

      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (t) {
        if (_disposed || opGen != _generation) {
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
          _onDisconnect(opGen);
        }
      });
    } catch (_) {
      if (_disposed || opGen != _generation) return;
      _onDisconnect(opGen);
    }
  }

  void _onMessage(String raw, int opGen) {
    if (_disposed || opGen != _generation) return;
    try {
      final msg = jsonDecode(raw);
      if (msg is! Map<String, dynamic>) return;
      final event = msg['event'] as String? ?? '';
      final payload = msg['payload'];

      if (event == 'phx_reply' && payload is Map<String, dynamic>) {
        if (payload['status'] == 'ok') {
          _connected = true;
          _reconnectAttempts = 0;
          onConnectionChanged?.call();
          unawaited(onPollOrReconnect());
        } else {
          _onDisconnect(opGen);
        }
        return;
      }

      if (event == 'postgres_changes' && payload is Map<String, dynamic>) {
        onPostgresChange(payload);
      }
    } catch (_) {}
  }

  void _onDisconnect(int opGen) {
    _connected = false;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _socketSub?.cancel();
    _socketSub = null;
    _socket = null;
    onConnectionChanged?.call();

    if (_disposed ||
        opGen != _generation ||
        AppStateService.instance.isOffline ||
        !SupabaseAuthService.instance.hasSession ||
        !shouldWatch()) {
      if (!shouldWatch() && hasActiveTimer) {
        stop();
      }
      return;
    }

    _ensurePollingFallback();
    if (_reconnectTimer != null && _reconnectTimer!.isActive) return;

    final delaySec = min(30, 2 << min(_reconnectAttempts, 4));
    _reconnectAttempts++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (_disposed || opGen != _generation) return;
      ensureWatching();
    });
  }

  void stop({bool notify = true}) {
    _generation++;
    _disposed = true;
    _connected = false;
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
    if (notify) {
      onConnectionChanged?.call();
    }
  }
}
