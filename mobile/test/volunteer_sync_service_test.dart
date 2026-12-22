import 'package:flutter_test/flutter_test.dart';
import 'package:resq/core/services/volunteer_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('VolunteerTaskItem', () {
    test('parses valid server JSON and identifies terminal statuses', () {
      final item = VolunteerTaskItem.fromJson({
        'id': 'task-1',
        'title': 'Boat rescue',
        'description': 'Assist evacuation near river bank',
        'area': 'Karicode',
        'category': 'rescue',
        'priority': 'critical',
        'skill_required': 'Search & Rescue',
        'status': 'open',
        'related_sos_id': 'sos-99',
        'updated_at': '2026-12-22T12:00:00Z',
      });

      expect(item.id, 'task-1');
      expect(item.priority, 'critical');
      expect(item.status, 'open');
      expect(item.relatedSosId, 'sos-99');
      expect(item.isTerminal, isFalse);

      final done = VolunteerTaskItem.fromJson({
        ...item.toJson(),
        'status': 'completed',
      });
      expect(done.isTerminal, isTrue);
    });
  });

  group('VolunteerSyncService', () {
    test('fetches tasks and persists them to local cache across restarts', () async {
      final service = VolunteerSyncService(
        fetchTasks: () async => [
          {
            'id': 't-1',
            'title': 'Deliver food kits',
            'description': '20 kits to shelter',
            'area': 'Kollam',
            'category': 'food',
            'priority': 'high',
            'skill_required': 'Logistics',
            'status': 'open',
          },
        ],
      );

      await service.fetchTasks();
      expect(service.tasks.length, 1);
      expect(service.tasks.first.title, 'Deliver food kits');

      final restarted = VolunteerSyncService();
      await restarted.loadCache();
      expect(restarted.tasks.length, 1);
      expect(restarted.tasks.first.id, 't-1');
    });

    test('claimTask reads server-confirmed status (assigned)', () async {
      String? capturedReqId;
      final service = VolunteerSyncService(
        claimTask: (taskId, reqId) async {
          capturedReqId = reqId;
          return {
            'id': taskId,
            'title': 'Deliver food kits',
            'description': '20 kits',
            'area': 'Kollam',
            'category': 'food',
            'priority': 'high',
            'skill_required': 'Logistics',
            'status': 'assigned',
            'assigned_to': 'vol-123',
          };
        },
      );

      final result = await service.claimTask('t-1');
      expect(result, isNotNull);
      expect(result!.status, 'assigned');
      expect(result.assignedTo, 'vol-123');
      expect(capturedReqId, isNotNull);
      expect(capturedReqId!.startsWith('claim-'), isTrue);
      expect(service.lastError, isNull);
    });

    test('queues offline actions persistently and flushes idempotently on reconnect', () async {
      final offline = VolunteerSyncService();
      final res = await offline.claimTask('t-offline', requestId: 'req-fixed-1');
      expect(res, isNull);
      expect(offline.pendingCount, 1);

      // Duplicate enqueue with same request ID is ignored
      await offline.claimTask('t-offline', requestId: 'req-fixed-1');
      expect(offline.pendingCount, 1);

      // Simulate reconnect after app restart
      final seenIds = <String>[];
      final online = VolunteerSyncService(
        claimTask: (taskId, reqId) async {
          seenIds.add(reqId);
          return {
            'id': taskId,
            'title': 'Offline task',
            'description': '',
            'area': 'Kollam',
            'category': 'general',
            'priority': 'medium',
            'skill_required': 'General',
            'status': 'assigned',
            'assigned_to': 'vol-1',
          };
        },
      );
      await online.loadCache();
      expect(online.pendingCount, 1);

      final flushed = await online.flushPendingQueue();
      expect(flushed, 1);
      expect(online.pendingCount, 0);
      expect(seenIds, ['req-fixed-1']);
      expect(online.tasks.first.status, 'assigned');
    });

    test('handles failed transition gracefully and keeps lastError', () async {
      final service = VolunteerSyncService(
        transitionTask: (taskId, action, reqId, note) async {
          throw Exception('42501: Invalid task transition');
        },
      );

      final result = await service.transitionTask('t-1', 'complete');
      expect(result, isNull);
      expect(service.lastError, contains('42501'));
    });

    test('successful start -> complete lifecycle updates cached task', () async {
      final service = VolunteerSyncService(
        transitionTask: (taskId, action, reqId, note) async => {
          'id': taskId,
          'title': 'Shelter check',
          'description': '',
          'area': 'Kollam',
          'category': 'shelter',
          'priority': 'high',
          'skill_required': 'Shelter Support',
          'status': action == 'start' ? 'in_progress' : 'completed',
          'progress_note': note,
        },
      );

      final started = await service.transitionTask('t-2', 'start', note: 'En route');
      expect(started!.status, 'in_progress');
      final done = await service.transitionTask('t-2', 'complete', note: 'Done');
      expect(done!.status, 'completed');
      expect(service.tasks.first.isTerminal, isTrue);
    });
  });
}
