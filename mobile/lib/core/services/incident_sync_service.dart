import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import '../auth/rbac.dart';
import '../config/api_config.dart';
import '../models/app_models.dart';
import 'app_state_service.dart';
import 'location_service.dart';
import 'supabase_auth_service.dart';
import 'supabase_realtime_watcher.dart';

/// Offline-first, idempotent Supabase incident reporting & Realtime sync service.
/// Reuses [SupabaseAuthService.sendAuthenticatedRest] and [SupabaseRealtimeWatcher].
class IncidentSyncService extends ChangeNotifier {
  IncidentSyncService._();
  static final IncidentSyncService instance = IncidentSyncService._();

  static const int _maxPhotoBytes = 10 * 1024 * 1024;
  static const Set<String> _terminalStatuses = {'resolved', 'rejected'};
  static final Random _rand = Random.secure();

  bool _isFlushing = false;
  bool _isRefreshing = false;
  int _generation = 0;
  Timer? _retryTimer;

  bool _isGenuinePendingDraft(IncidentItem i) =>
      i.savedOffline &&
      (i.clientRequestId ?? '').trim().isNotEmpty &&
      i.status != 'Blocked';

  bool _isGenuineActiveServerIncident(IncidentItem i) =>
      !i.savedOffline &&
      ((i.reporterId ?? '').trim().isNotEmpty ||
          (i.clientRequestId ?? '').trim().isNotEmpty) &&
      !_terminalStatuses.contains(i.status.trim().toLowerCase());

  /// True only when there are genuine client-initiated drafts or active
  /// server-backed incidents requiring observation (ignores static MockData).
  bool get hasWatchableIncidents => AppStateService.instance.incidents.any(
        (i) => _isGenuinePendingDraft(i) || _isGenuineActiveServerIncident(i),
      );

  late final SupabaseRealtimeWatcher _watcher = SupabaseRealtimeWatcher(
    table: 'incidents',
    onPostgresChange: handleRealtimePayloadForTest,
    onPollOrReconnect: refreshFromCloud,
    shouldWatch: () =>
        SupabaseAuthService.instance.hasSession && hasWatchableIncidents,
    onConnectionChanged: notifyListeners,
  );

  bool get isRealtimeConnected => _watcher.isConnected;

  @visibleForTesting
  bool get hasActiveTimersForTest =>
      (_retryTimer?.isActive ?? false) || _watcher.hasActiveTimer;

  @visibleForTesting
  void setWebSocketConnectorForTest(RealtimeWebSocketConnector? connector) {
    _watcher.setConnectorForTest(connector);
  }

  void clearOnLogout() {
    _generation++;
    _watcher.stop();
    _retryTimer?.cancel();
    _retryTimer = null;
    _isFlushing = false;
    _isRefreshing = false;
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    clearOnLogout();
    _watcher.setConnectorForTest(null);
  }

  String _generateClientRequestId() {
    final ts = DateTime.now().toUtc().microsecondsSinceEpoch.toRadixString(36);
    final hex = List.generate(8, (_) => _rand.nextInt(16).toRadixString(16)).join();
    return 'inc_${ts}_$hex';
  }

  /// Creates an incident draft in [AppStateService] (`savedOffline = true`) and
  /// uploads photo + submits via `rpc/submit_incident_report` when online & signed in.
  /// Never marks an item synced unless Supabase confirms receipt with a server row ID.
  Future<IncidentItem?> submitIncidentReport({
    required IncidentType type,
    required String area,
    required String description,
    required LatLng location,
    String severity = 'medium',
    String? photoPath,
    PhotoGeoTag? photoGeoTag,
  }) async {
    final state = AppStateService.instance;
    if (!state.hasPermission(AppPermission.reportIncident)) {
      return null;
    }

    final supa = SupabaseAuthService.instance;
    final uid = supa.session?.userId;
    final cleanReqId = _generateClientRequestId();
    final now = DateTime.now().toUtc();
    final cleanDesc = description.trim();

    final draft = IncidentItem(
      id: cleanReqId,
      clientRequestId: cleanReqId,
      reporterId: uid,
      type: type,
      title: '${type.label} Reported',
      area: area.trim().isEmpty ? LocationService.formatCoordinates(location) : area.trim(),
      description: cleanDesc.isEmpty ? 'Field alert reported via ResQ app.' : cleanDesc,
      timestamp: now.toLocal().toString().substring(0, 16),
      location: location,
      verification: VerificationStatus.unverified,
      savedOffline: true,
      status: 'Queued Offline',
      photoPath: photoPath,
      photoGeoTag: photoGeoTag,
      clientCreatedAt: now,
    );

    if (!state.addIncident(draft)) {
      return null;
    }

    if (state.isOffline || !supa.isConfigured) {
      return _findIncident(cleanReqId) ?? draft;
    }

    if (!supa.hasSession) {
      final needsAuth = draft.copyWith(
        savedOffline: true,
        status: 'Queued Offline',
        syncError: 'Sign in with a verified account to upload incident reports.',
      );
      state.upsertIncident(needsAuth);
      return needsAuth;
    }

    return _sendItem(draft, severity: severity);
  }

  Future<IncidentItem> _sendItem(
    IncidentItem target, {
    String severity = 'medium',
  }) async {
    final opGen = _generation;
    final state = AppStateService.instance;
    final supa = SupabaseAuthService.instance;
    final uid = supa.session?.userId ?? '';
    final clientReqId = (target.clientRequestId ?? target.id).trim();
    if (uid.isEmpty || clientReqId.isEmpty) {
      return target;
    }

    try {
      var uploadedPaths = List<String>.from(target.imagePaths);
      if (target.photoPath != null &&
          target.photoPath!.trim().isNotEmpty &&
          uploadedPaths.isEmpty) {
        final photoFile = File(target.photoPath!);
        if (await photoFile.exists()) {
          final bytes = await photoFile.readAsBytes();
          if (bytes.length > _maxPhotoBytes) {
            final tooLarge = target.copyWith(
              savedOffline: true,
              syncError: 'Photo exceeds 10 MB upload limit.',
            );
            state.upsertIncident(tooLarge);
            return tooLarge;
          }
          final lower = photoFile.path.toLowerCase();
          final (ext, mime) = lower.endsWith('.png')
              ? ('png', 'image/png')
              : (lower.endsWith('.webp')
                  ? ('webp', 'image/webp')
                  : ('jpg', 'image/jpeg'));
          final objectPath = '$uid/$clientReqId/evidence.$ext';

          final uploadRes = await supa.sendAuthenticatedRest(
            'POST',
            '/storage/v1/object/incident-images/$objectPath',
            extraHeaders: {
              'Content-Type': mime,
              'x-upsert': 'true',
            },
            body: bytes,
          );
          if (opGen != _generation) return target;

          if (uploadRes.statusCode >= 200 && uploadRes.statusCode < 300) {
            uploadedPaths = [objectPath];
            state.upsertIncident(target.copyWith(imagePaths: uploadedPaths));
          } else {
            return await _markQueuedForRetry(
              target,
              'Photo upload pending (${uploadRes.statusCode})',
            );
          }
        }
      }

      final res = ApiConfig.isFastApiConfigured
          ? await ApiConfig.request(
              'POST',
              '/api/v1/incidents',
              token: supa.session?.accessToken,
              body: {
                'client_request_id': clientReqId,
                'type': target.type.name,
                'title': target.title,
                'area': target.area,
                'description': target.description,
                'latitude': target.location.latitude,
                'longitude': target.location.longitude,
                'severity': severity,
                'image_paths': uploadedPaths,
                'geotag_meta': target.photoGeoTag?.toJson(),
                'client_created_at':
                    (target.clientCreatedAt ?? DateTime.now().toUtc())
                        .toIso8601String(),
              },
            )
          : await supa.sendAuthenticatedRest(
              'POST',
              '/rest/v1/rpc/submit_incident_report',
              body: {
                'p_client_request_id': clientReqId,
                'p_type': target.type.name,
                'p_title': target.title,
                'p_area': target.area,
                'p_description': target.description,
                'p_latitude': target.location.latitude,
                'p_longitude': target.location.longitude,
                'p_severity': severity,
                'p_image_paths': uploadedPaths,
                'p_geotag_meta': target.photoGeoTag?.toJson(),
                'p_client_created_at':
                    (target.clientCreatedAt ?? DateTime.now().toUtc())
                        .toIso8601String(),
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
          final confirmed = IncidentItem.fromServerRow(
            row,
            localFallback: target.copyWith(
              imagePaths: uploadedPaths,
              clearSyncError: true,
            ),
          );
          state.replaceQueuedIncident(clientReqId, confirmed);
          reconcileWatcher();
          notifyListeners();
          return confirmed;
        }
      }

      final errMsg = _extractRpcError(res);
      if (res.statusCode == 401 || res.statusCode == 403 || res.body.contains('42501')) {
        final blocked = target.copyWith(
          savedOffline: true,
          status: 'Blocked',
          syncError: errMsg,
        );
        state.upsertIncident(blocked);
        notifyListeners();
        return blocked;
      }

      return await _markQueuedForRetry(target, errMsg);
    } on SupabaseAuthException catch (e) {
      return await _markQueuedForRetry(target, e.message);
    } catch (e) {
      return await _markQueuedForRetry(target, e.toString());
    }
  }

  Future<IncidentItem> _markQueuedForRetry(
    IncidentItem target,
    String errorMsg,
  ) async {
    final queued = target.copyWith(
      savedOffline: true,
      status: 'Queued Offline',
      syncError: errorMsg,
    );
    AppStateService.instance.upsertIncident(queued);
    notifyListeners();
    _scheduleRetry();
    return queued;
  }

  void _scheduleRetry() {
    if (_retryTimer != null && _retryTimer!.isActive) return;
    if (AppStateService.instance.isOffline ||
        !SupabaseAuthService.instance.isConfigured ||
        !SupabaseAuthService.instance.hasSession ||
        !AppStateService.instance.incidents.any(_isGenuinePendingDraft)) {
      return;
    }
    final timerGen = _generation;
    _retryTimer = Timer(const Duration(seconds: 6), () {
      if (timerGen != _generation) return;
      unawaited(flushQueue());
    });
  }

  /// Retries all unsent offline incident drafts using their original `clientRequestId`.
  Future<int> flushQueue() async {
    if (_isFlushing) return 0;
    final opGen = _generation;
    final state = AppStateService.instance;
    final supa = SupabaseAuthService.instance;
    if (state.isOffline || !supa.isConfigured || !supa.hasSession) {
      return 0;
    }
    final initialPending = state.incidents.where(_isGenuinePendingDraft).toList();
    if (initialPending.isEmpty) return 0;

    _isFlushing = true;
    var flushed = 0;
    try {
      final valid = await supa.restoreAndValidateSession(isOffline: false);
      if (!valid || opGen != _generation) return 0;

      final pending = state.incidents
          .where(_isGenuinePendingDraft)
          .toList()
          .reversed
          .toList();

      for (final item in pending) {
        if (opGen != _generation || state.isOffline) break;
        final res = await _sendItem(item);
        if (opGen != _generation) break;
        if (!res.savedOffline) {
          flushed++;
        }
      }
    } finally {
      _isFlushing = false;
    }
    return flushed;
  }

  /// Fetches server-authorized incidents from `public.incidents` (only user's own
  /// plus verified non-rejected public incidents) and reconciles verification/status.
  Future<void> refreshFromCloud() async {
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
              '/api/v1/incidents',
              token: supa.session?.accessToken,
            )
          : await supa.sendAuthenticatedRest(
              'GET',
              '/rest/v1/incidents',
              queryParameters: {
                'select': '*',
                'order': 'created_at.desc',
                'limit': '50',
              },
            );
      if (opGen != _generation ||
          state.isOffline ||
          !supa.hasSession) {
        return;
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          final parsed = <IncidentItem>[];
          for (final raw in decoded) {
            if (raw is! Map<String, dynamic>) continue;
            final item = IncidentItem.fromServerRow(raw);
            // Enforce client-side defense in depth alongside PostgreSQL RLS:
            // non-authorities display only verified non-rejected public incidents or own reports.
            final isOwner = item.reporterId == uid;
            final isAuth = state.hasPermission(AppPermission.verifyAndDispatchIncident);
            if (isAuth || isOwner || item.isPublicVerified) {
              parsed.add(item);
            }
          }
          if (opGen != _generation) return;
          state.mergeCloudIncidents(parsed);
          reconcileWatcher();
          notifyListeners();
        }
      }
    } catch (_) {
    } finally {
      _isRefreshing = false;
    }
  }

  /// Authority verification / dispatch / resolve / reject RPC helper for Flutter command view.
  Future<IncidentItem?> reviewIncidentAuthority({
    required String incidentId,
    required String action,
    String assignedTeam = '',
    String note = '',
  }) async {
    final opGen = _generation;
    final supa = SupabaseAuthService.instance;
    if (!supa.isConfigured || !supa.hasSession) return null;
    try {
      final res = ApiConfig.isFastApiConfigured
          ? await ApiConfig.request(
              'POST',
              '/api/v1/incidents/${Uri.encodeComponent(incidentId)}/review',
              token: supa.session?.accessToken,
              body: {
                'action': action,
                'assigned_team': assignedTeam,
                'note': note,
              },
            )
          : await supa.sendAuthenticatedRest(
              'POST',
              '/rest/v1/rpc/review_incident_report',
              body: {
                'p_incident_id': incidentId,
                'p_action': action,
                'p_assigned_team': assignedTeam,
                'p_note': note,
              },
            );
      if (opGen != _generation) return null;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          final updated = IncidentItem.fromServerRow(decoded);
          AppStateService.instance.upsertIncident(updated);
          reconcileWatcher();
          notifyListeners();
          return updated;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> onConnectivityRestored() async {
    final opGen = _generation;
    final hadPending =
        AppStateService.instance.incidents.any(_isGenuinePendingDraft);
    if (hadPending) {
      await flushQueue();
      if (opGen != _generation) return;
    }
    if (hasWatchableIncidents || hadPending) {
      await refreshFromCloud();
      if (opGen != _generation) return;
      reconcileWatcher();
    } else {
      _watcher.stop();
    }
  }

  Future<void> onAppResumed() async {
    final opGen = _generation;
    if (AppStateService.instance.isOffline) return;
    final hasQueued =
        AppStateService.instance.incidents.any(_isGenuinePendingDraft);
    if (hasQueued) {
      await flushQueue();
      if (opGen != _generation) return;
    }
    if (SupabaseAuthService.instance.hasSession &&
        (hasWatchableIncidents || hasQueued)) {
      await refreshFromCloud();
      if (opGen != _generation) return;
      reconcileWatcher();
    } else {
      _watcher.stop();
    }
  }

  void reconcileWatcher() {
    if (!AppStateService.instance.isOffline &&
        SupabaseAuthService.instance.isConfigured &&
        SupabaseAuthService.instance.hasSession &&
        hasWatchableIncidents) {
      _watcher.ensureWatching();
    } else {
      _watcher.stop();
    }
  }

  void ensureWatching() {
    reconcileWatcher();
  }

  void stopWatching() {
    _watcher.stop();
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

    final uid = SupabaseAuthService.instance.session?.userId ?? '';
    final state = AppStateService.instance;
    final existing = _findIncident((record['client_request_id'] as String? ?? '').trim()) ??
        _findIncident((record['id'] as String? ?? '').trim());
    final item = IncidentItem.fromServerRow(record, localFallback: existing);

    final isOwner = uid.isNotEmpty && item.reporterId == uid;
    final isAuth = state.hasPermission(AppPermission.verifyAndDispatchIncident);
    if (!isAuth && !isOwner && !item.isPublicVerified) {
      return;
    }

    final reqKey = (item.clientRequestId ?? '').trim();
    if (reqKey.isNotEmpty) {
      state.replaceQueuedIncident(reqKey, item);
    } else {
      state.upsertIncident(item);
    }
    reconcileWatcher();
    notifyListeners();
  }

  IncidentItem? _findIncident(String key) {
    if (key.isEmpty) return null;
    for (final item in AppStateService.instance.incidents) {
      if (item.id == key || item.clientRequestId == key) return item;
    }
    return null;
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
