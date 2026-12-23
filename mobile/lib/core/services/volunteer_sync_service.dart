import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import 'supabase_auth_service.dart';

class VolunteerTaskItem {
  final String id;
  final String title;
  final String description;
  final String area;
  final String category;
  final String priority;
  final String skillRequired;
  final String status;
  final String? assignedTo;
  final String? relatedSosId;
  final String? relatedIncidentId;
  final String? relatedShelterId;
  final String? deadline;
  final String? progressNote;
  final DateTime? updatedAt;

  const VolunteerTaskItem({
    required this.id,
    required this.title,
    required this.description,
    required this.area,
    required this.category,
    required this.priority,
    required this.skillRequired,
    required this.status,
    this.assignedTo,
    this.relatedSosId,
    this.relatedIncidentId,
    this.relatedShelterId,
    this.deadline,
    this.progressNote,
    this.updatedAt,
  });

  factory VolunteerTaskItem.fromJson(Map<String, dynamic> json) {
    return VolunteerTaskItem(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Untitled Task').toString(),
      description: (json['description'] ?? '').toString(),
      area: (json['area'] ?? '').toString(),
      category: (json['category'] ?? 'general').toString(),
      priority: (json['priority'] ?? json['urgency'] ?? 'medium').toString(),
      skillRequired: (json['skill_required'] ?? 'General').toString(),
      status: (json['status'] ?? 'open').toString(),
      assignedTo: json['assigned_to']?.toString(),
      relatedSosId: json['related_sos_id']?.toString(),
      relatedIncidentId: json['related_incident_id']?.toString(),
      relatedShelterId: json['related_shelter_id']?.toString(),
      deadline: json['deadline']?.toString(),
      progressNote: json['progress_note']?.toString(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'area': area,
        'category': category,
        'priority': priority,
        'skill_required': skillRequired,
        'status': status,
        'assigned_to': assignedTo,
        'related_sos_id': relatedSosId,
        'related_incident_id': relatedIncidentId,
        'related_shelter_id': relatedShelterId,
        'deadline': deadline,
        'progress_note': progressNote,
        'updated_at': updatedAt?.toIso8601String(),
      };

  bool get isTerminal => status == 'completed' || status == 'cancelled';
}

class PendingVolunteerAction {
  final String clientRequestId;
  final String taskId;
  final String action; // 'claim', 'start', 'complete', 'reject', 'progress'
  final String note;
  final DateTime queuedAt;

  const PendingVolunteerAction({
    required this.clientRequestId,
    required this.taskId,
    required this.action,
    required this.note,
    required this.queuedAt,
  });

  factory PendingVolunteerAction.fromJson(Map<String, dynamic> json) {
    return PendingVolunteerAction(
      clientRequestId: (json['client_request_id'] ?? '').toString(),
      taskId: (json['task_id'] ?? '').toString(),
      action: (json['action'] ?? '').toString(),
      note: (json['note'] ?? '').toString(),
      queuedAt: DateTime.tryParse((json['queued_at'] ?? '').toString()) ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() => {
        'client_request_id': clientRequestId,
        'task_id': taskId,
        'action': action,
        'note': note,
        'queued_at': queuedAt.toIso8601String(),
      };
}

typedef VolunteerTasksFetcher = Future<List<Map<String, dynamic>>> Function();
typedef VolunteerClaimCaller = Future<Map<String, dynamic>> Function(
  String taskId,
  String clientRequestId,
);
typedef VolunteerTransitionCaller = Future<Map<String, dynamic>> Function(
  String taskId,
  String action,
  String clientRequestId,
  String note,
);

class VolunteerSyncService extends ChangeNotifier {
  static const _cacheKey = 'resq_volunteer_tasks_cache_v1';
  static const _queueKey = 'resq_volunteer_pending_actions_v1';

  final VolunteerTasksFetcher? _fetchTasks;
  final VolunteerClaimCaller? _claimTask;
  final VolunteerTransitionCaller? _transitionTask;

  final List<VolunteerTaskItem> _tasks = [];
  final List<PendingVolunteerAction> _pendingQueue = [];

  bool _loading = false;
  bool _syncing = false;
  String? _lastError;

  VolunteerSyncService({
    VolunteerTasksFetcher? fetchTasks,
    VolunteerClaimCaller? claimTask,
    VolunteerTransitionCaller? transitionTask,
  })  : _fetchTasks = fetchTasks, // ignore: prefer_initializing_formals
        _claimTask = claimTask, // ignore: prefer_initializing_formals
        _transitionTask = transitionTask; // ignore: prefer_initializing_formals

  /// Live authenticated Supabase/FastAPI transport using [SupabaseAuthService].
  factory VolunteerSyncService.supabase() {
    final supa = SupabaseAuthService.instance;
    return VolunteerSyncService(
      fetchTasks: () async {
        if (!supa.isConfigured || !supa.hasSession) return [];
        final res = ApiConfig.isFastApiConfigured
            ? await ApiConfig.request(
                'GET',
                '/api/v1/volunteers/tasks',
                token: supa.session?.accessToken,
              )
            : await supa.sendAuthenticatedRest(
                'GET',
                '/rest/v1/volunteer_tasks?select=*&order=created_at.desc&limit=100',
              );
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw Exception('Failed to load volunteer tasks (${res.statusCode})');
        }
        final decoded = jsonDecode(res.body);
        if (decoded is! List) return [];
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      },
      claimTask: (taskId, clientRequestId) async {
        if (!supa.isConfigured || !supa.hasSession) {
          throw Exception('Authentication required to claim a task');
        }
        final res = ApiConfig.isFastApiConfigured
            ? await ApiConfig.request(
                'POST',
                '/api/v1/volunteers/tasks/${Uri.encodeComponent(taskId)}/claim',
                token: supa.session?.accessToken,
                body: {'client_request_id': clientRequestId},
              )
            : await supa.sendAuthenticatedRest(
                'POST',
                '/rest/v1/rpc/claim_volunteer_task',
                body: {
                  'p_task_id': taskId,
                  'p_client_request_id': clientRequestId,
                },
              );
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw Exception('Claim failed (${res.statusCode}): ${res.body}');
        }
        return Map<String, dynamic>.from(jsonDecode(res.body) as Map);
      },
      transitionTask: (taskId, action, clientRequestId, note) async {
        if (!supa.isConfigured || !supa.hasSession) {
          throw Exception('Authentication required to update a task');
        }
        final res = ApiConfig.isFastApiConfigured
            ? await ApiConfig.request(
                'POST',
                '/api/v1/volunteers/tasks/${Uri.encodeComponent(taskId)}/transition',
                token: supa.session?.accessToken,
                body: {
                  'action': action,
                  'client_request_id': clientRequestId,
                  'note': note,
                },
              )
            : await supa.sendAuthenticatedRest(
                'POST',
                '/rest/v1/rpc/transition_volunteer_task',
                body: {
                  'p_task_id': taskId,
                  'p_action': action,
                  'p_client_request_id': clientRequestId,
                  'p_note': note,
                },
              );
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw Exception('Transition failed (${res.statusCode}): ${res.body}');
        }
        return Map<String, dynamic>.from(jsonDecode(res.body) as Map);
      },
    );
  }

  List<VolunteerTaskItem> get tasks => List.unmodifiable(_tasks);
  List<PendingVolunteerAction> get pendingActions =>
      List.unmodifiable(_pendingQueue);
  int get pendingCount => _pendingQueue.length;
  bool get isLoading => _loading;
  bool get isSyncing => _syncing;
  String? get lastError => _lastError;

  static String generateClientRequestId(String prefix) {
    final micros = DateTime.now().microsecondsSinceEpoch;
    return '$prefix-$micros';
  }

  Future<void> loadCache() async {
    final prefs = await SharedPreferences.getInstance();
    final rawCache = prefs.getString(_cacheKey);
    if (rawCache != null && rawCache.isNotEmpty) {
      final decoded = jsonDecode(rawCache);
      if (decoded is List) {
        _tasks
          ..clear()
          ..addAll(
            decoded
                .whereType<Map>()
                .map((e) => VolunteerTaskItem.fromJson(Map<String, dynamic>.from(e))),
          );
      }
    }

    final rawQueue = prefs.getString(_queueKey);
    if (rawQueue != null && rawQueue.isNotEmpty) {
      final decoded = jsonDecode(rawQueue);
      if (decoded is List) {
        _pendingQueue
          ..clear()
          ..addAll(
            decoded
                .whereType<Map>()
                .map((e) => PendingVolunteerAction.fromJson(Map<String, dynamic>.from(e))),
          );
      }
    }
    notifyListeners();
  }

  Future<void> _persistCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cacheKey,
      jsonEncode(_tasks.map((t) => t.toJson()).toList()),
    );
    await prefs.setString(
      _queueKey,
      jsonEncode(_pendingQueue.map((a) => a.toJson()).toList()),
    );
  }

  Future<void> fetchTasks() async {
    final fetcher = _fetchTasks;
    if (fetcher == null) return;
    _loading = true;
    _lastError = null;
    notifyListeners();
    try {
      final rows = await fetcher();
      _tasks
        ..clear()
        ..addAll(rows.map(VolunteerTaskItem.fromJson));
      await _persistCache();
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<VolunteerTaskItem?> claimTask(String taskId, {String? requestId}) async {
    final caller = _claimTask;
    final reqId = requestId ?? generateClientRequestId('claim');
    if (caller == null) {
      await _enqueue(taskId, 'claim', reqId, 'Offline claim');
      return null;
    }
    try {
      final result = await caller(taskId, reqId);
      final updated = VolunteerTaskItem.fromJson(result);
      _upsertTask(updated);
      await _persistCache();
      _lastError = null;
      notifyListeners();
      return updated;
    } catch (e) {
      _lastError = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<VolunteerTaskItem?> transitionTask(
    String taskId,
    String action, {
    String note = '',
    String? requestId,
  }) async {
    final caller = _transitionTask;
    final reqId = requestId ?? generateClientRequestId(action);
    if (caller == null) {
      await _enqueue(taskId, action, reqId, note);
      return null;
    }
    try {
      final result = await caller(taskId, action, reqId, note);
      final updated = VolunteerTaskItem.fromJson(result);
      _upsertTask(updated);
      await _persistCache();
      _lastError = null;
      notifyListeners();
      return updated;
    } catch (e) {
      _lastError = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> _enqueue(
    String taskId,
    String action,
    String requestId,
    String note,
  ) async {
    final exists = _pendingQueue.any((a) => a.clientRequestId == requestId);
    if (exists) return;
    _pendingQueue.add(
      PendingVolunteerAction(
        clientRequestId: requestId,
        taskId: taskId,
        action: action,
        note: note,
        queuedAt: DateTime.now().toUtc(),
      ),
    );
    await _persistCache();
    notifyListeners();
  }

  Future<int> flushPendingQueue() async {
    if (_syncing || _pendingQueue.isEmpty) return 0;
    if (_claimTask == null && _transitionTask == null) return 0;
    _syncing = true;
    notifyListeners();
    var flushed = 0;
    final remaining = <PendingVolunteerAction>[];
    for (final action in List<PendingVolunteerAction>.from(_pendingQueue)) {
      VolunteerTaskItem? result;
      if (action.action == 'claim') {
        result = await claimTask(
          action.taskId,
          requestId: action.clientRequestId,
        );
      } else {
        result = await transitionTask(
          action.taskId,
          action.action,
          note: action.note,
          requestId: action.clientRequestId,
        );
      }
      if (result != null) {
        flushed++;
      } else {
        remaining.add(action);
      }
    }
    _pendingQueue
      ..clear()
      ..addAll(remaining);
    await _persistCache();
    _syncing = false;
    notifyListeners();
    return flushed;
  }

  void _upsertTask(VolunteerTaskItem updated) {
    final idx = _tasks.indexWhere((t) => t.id == updated.id);
    if (idx >= 0) {
      _tasks[idx] = updated;
    } else {
      _tasks.insert(0, updated);
    }
  }
}
