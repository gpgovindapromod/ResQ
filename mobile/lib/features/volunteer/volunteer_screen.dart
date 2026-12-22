import 'package:flutter/material.dart';
import '../../core/auth/rbac.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/volunteer_sync_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/universal_header.dart';

class VolunteerScreen extends StatefulWidget {
  final bool showBackButton;
  final VolunteerSyncService? syncService;

  const VolunteerScreen({
    super.key,
    this.showBackButton = true,
    this.syncService,
  });

  @override
  State<VolunteerScreen> createState() => _VolunteerScreenState();
}

class _VolunteerScreenState extends State<VolunteerScreen> {
  static const _allSkills = [
    'Boat / Logistics',
    'First Aid',
    'Medical / First Aid',
    'Search & Rescue',
    'HAM Radio / Comms',
    'Shelter Support',
  ];

  static const _statusFilters = ['all', 'open', 'assigned', 'in_progress', 'completed'];
  static const _priorityFilters = ['all', 'critical', 'high', 'medium', 'low'];
  static const _categoryFilters = [
    'all',
    'rescue',
    'medical',
    'food',
    'shelter',
    'logistics',
    'general',
  ];

  late final VolunteerSyncService _syncService;
  late final bool _ownsService;

  String _statusFilter = 'all';
  String _priorityFilter = 'all';
  String _categoryFilter = 'all';
  String? _busyTaskId;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.syncService == null;
    _syncService = widget.syncService ?? VolunteerSyncService.supabase();
    _syncService.loadCache().then((_) {
      if (mounted) {
        _syncService.fetchTasks();
      }
    });
  }

  @override
  void dispose() {
    if (_ownsService) {
      _syncService.dispose();
    }
    super.dispose();
  }

  List<VolunteerTaskItem> _filteredTasks(List<VolunteerTaskItem> all) {
    return all.where((t) {
      if (_statusFilter != 'all' && t.status != _statusFilter) return false;
      if (_priorityFilter != 'all' && t.priority != _priorityFilter) return false;
      if (_categoryFilter != 'all' && t.category != _categoryFilter) return false;
      return true;
    }).toList();
  }

  Future<void> _runTaskAction(
    String taskId,
    Future<VolunteerTaskItem?> Function() action,
    String successMessage,
  ) async {
    if (_busyTaskId != null) return;
    setState(() => _busyTaskId = taskId);
    final result = await action();
    if (!mounted) return;
    setState(() => _busyTaskId = null);
    final messenger = ScaffoldMessenger.of(context);
    if (result != null) {
      messenger.showSnackBar(
        SnackBar(content: Text('$successMessage (${result.status})')),
      );
    } else if (_syncService.lastError != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(_syncService.lastError!)),
      );
    } else if (_syncService.pendingCount > 0) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Queued offline — waiting for connection')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final state = AppStateService.instance;

    return AnimatedBuilder(
      animation: Listenable.merge([state, _syncService]),
      builder: (context, _) {
        final subject = state.authorizationSubject;
        final canAccessVolunteerHub = AuthorizationService.hasPermission(
          subject,
          AppPermission.viewVolunteerHub,
        );
        final canUpdateAvailability = AuthorizationService.hasPermission(
          subject,
          AppPermission.updateVolunteerAvailability,
        );
        final canAcceptTask = AuthorizationService.hasPermission(
          subject,
          AppPermission.acceptVolunteerTask,
        );

        final filtered = _filteredTasks(_syncService.tasks);

        return Scaffold(
          appBar: UniversalHeader(
            title: 'Volunteer Hub',
            showBackButton: widget.showBackButton,
          ),
          body: SafeArea(
            child: !canAccessVolunteerHub
                ? EmptyStateView(
                    icon: subject.isPending
                        ? Icons.hourglass_top_rounded
                        : Icons.lock_outline_rounded,
                    title: subject.isPending
                        ? 'Volunteer Application Pending'
                        : 'Volunteer Access Restricted',
                    message: AuthorizationService.denialReason(
                      subject,
                      AppPermission.viewVolunteerHub,
                    ),
                    actionLabel:
                        widget.showBackButton && Navigator.canPop(context)
                            ? 'Go Back'
                            : null,
                    onAction:
                        widget.showBackButton && Navigator.canPop(context)
                            ? () => Navigator.pop(context)
                            : null,
                  )
                : MockStateSwitcher(
                    viewState: state.viewState,
                    onResetState: () => state.setViewState(MockViewState.normal),
                    emptyTitle: 'No volunteer tasks right now',
                    emptyMessage: 'All nearby relief tasks are currently covered.',
                    emptyIcon: Icons.volunteer_activism_outlined,
                    child: ResponsiveContent(
                      child: RefreshIndicator(
                        onRefresh: () async {
                          await _syncService.flushPendingQueue();
                          await _syncService.fetchTasks();
                        },
                        child: CustomScrollView(
                          slivers: [
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(
                                AppTokens.s16,
                                AppTokens.s16,
                                AppTokens.s16,
                                AppTokens.s12,
                              ),
                              sliver: SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    if (_syncService.pendingCount > 0)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: AppTokens.s12),
                                        child: ResqCard(
                                          child: Row(
                                            children: [
                                              Icon(Icons.cloud_upload_outlined, color: cs.primary),
                                              const SizedBox(width: AppTokens.s8),
                                              Expanded(
                                                child: Text(
                                                  '${_syncService.pendingCount} action(s) queued offline',
                                                  style: theme.textTheme.bodyMedium,
                                                ),
                                              ),
                                              TextButton(
                                                onPressed: _syncService.isSyncing
                                                    ? null
                                                    : () => _syncService.flushPendingQueue(),
                                                child: const Text('Sync'),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    if (_syncService.lastError != null)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: AppTokens.s12),
                                        child: ResqCard(
                                          child: Text(
                                            _syncService.lastError!,
                                            style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
                                          ),
                                        ),
                                      ),
                                    ResqCard(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(context.tr('Availability & Skills'),
                                                        style: theme.textTheme.titleLarge),
                                                    const SizedBox(height: AppTokens.s4),
                                                    Text(
                                                      context.tr(state.volunteerAvailable
                                                          ? 'On Duty — Visible to Kollam DDMA & NGOs'
                                                          : 'Off Duty — Paused from dispatch'),
                                                      style: theme.textTheme.bodySmall,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Semantics(
                                                label: context.tr('Volunteer availability'),
                                                child: Switch(
                                                  value: state.volunteerAvailable,
                                                  onChanged: canUpdateAvailability
                                                      ? state.setVolunteerAvailability
                                                      : null,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: AppTokens.s12),
                                          Text(context.tr('Registered Skills'),
                                              style: theme.textTheme.titleSmall),
                                          const SizedBox(height: AppTokens.s8),
                                          Wrap(
                                            spacing: AppTokens.s8,
                                            runSpacing: AppTokens.s8,
                                            children: _allSkills.map((skill) {
                                              final active = state.volunteerSkills.contains(skill);
                                              return FilterChip(
                                                label: Text(context.tr(skill)),
                                                selected: active,
                                                onSelected: canUpdateAvailability
                                                    ? (_) => state.toggleVolunteerSkill(skill)
                                                    : null,
                                              );
                                            }).toList(),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: AppTokens.s16),
                                    Text(context.tr('Field Tasks'), style: theme.textTheme.titleLarge),
                                    const SizedBox(height: AppTokens.s8),
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: _statusFilters.map((s) {
                                          return Padding(
                                            padding: const EdgeInsets.only(right: AppTokens.s8),
                                            child: ChoiceChip(
                                              label: Text(s),
                                              selected: _statusFilter == s,
                                              onSelected: (_) => setState(() => _statusFilter = s),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                    const SizedBox(height: AppTokens.s8),
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          ..._priorityFilters.map((p) {
                                            return Padding(
                                              padding: const EdgeInsets.only(right: AppTokens.s8),
                                              child: ChoiceChip(
                                                label: Text('Priority: $p'),
                                                selected: _priorityFilter == p,
                                                onSelected: (_) =>
                                                    setState(() => _priorityFilter = p),
                                              ),
                                            );
                                          }),
                                          ..._categoryFilters.map((c) {
                                            return Padding(
                                              padding: const EdgeInsets.only(right: AppTokens.s8),
                                              child: ChoiceChip(
                                                label: Text('Cat: $c'),
                                                selected: _categoryFilter == c,
                                                onSelected: (_) =>
                                                    setState(() => _categoryFilter = c),
                                              ),
                                            );
                                          }),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_syncService.isLoading && filtered.isEmpty)
                              const SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.all(AppTokens.s24),
                                  child: Center(child: CircularProgressIndicator()),
                                ),
                              )
                            else if (filtered.isEmpty)
                              const SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.all(AppTokens.s24),
                                  child: Center(
                                    child: Text('No volunteer tasks match the selected filters.'),
                                  ),
                                ),
                              )
                            else
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppTokens.s16,
                                  0,
                                  AppTokens.s16,
                                  96,
                                ),
                                sliver: SliverList.separated(
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
                                  itemBuilder: (context, index) {
                                    final task = filtered[index];
                                    final busy = _busyTaskId == task.id;
                                    return ResqCard(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: AppTokens.s8,
                                            runSpacing: AppTokens.s8,
                                            children: [
                                              Chip(
                                                label: Text(task.priority.toUpperCase()),
                                                backgroundColor: cs.surfaceContainerHigh,
                                              ),
                                              Chip(
                                                label: Text(task.status),
                                                backgroundColor: cs.secondaryContainer,
                                              ),
                                              Chip(
                                                label: Text(task.skillRequired),
                                                backgroundColor: cs.surfaceContainerHigh,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: AppTokens.s8),
                                          Text(task.title, style: theme.textTheme.titleMedium),
                                          if (task.description.isNotEmpty) ...[
                                            const SizedBox(height: AppTokens.s4),
                                            Text(task.description, style: theme.textTheme.bodySmall),
                                          ],
                                          const SizedBox(height: AppTokens.s4),
                                          Text(
                                            '${task.area} • ${task.category}',
                                            style: theme.textTheme.bodySmall,
                                          ),
                                          if (task.deadline != null && task.deadline!.isNotEmpty)
                                            Text(
                                              'Deadline: ${task.deadline}',
                                              style: theme.textTheme.bodySmall,
                                            ),
                                          if (task.relatedSosId != null ||
                                              task.relatedIncidentId != null ||
                                              task.relatedShelterId != null)
                                            Padding(
                                              padding: const EdgeInsets.only(top: AppTokens.s4),
                                              child: Text(
                                                [
                                                  if (task.relatedSosId != null)
                                                    'SOS: ${task.relatedSosId}',
                                                  if (task.relatedIncidentId != null)
                                                    'Incident: ${task.relatedIncidentId}',
                                                  if (task.relatedShelterId != null)
                                                    'Shelter: ${task.relatedShelterId}',
                                                ].join(' • '),
                                                style: theme.textTheme.bodySmall,
                                              ),
                                            ),
                                          const SizedBox(height: AppTokens.s12),
                                          Wrap(
                                            spacing: AppTokens.s8,
                                            runSpacing: AppTokens.s8,
                                            children: [
                                              if (task.status == 'open')
                                                FilledButton.icon(
                                                  onPressed: (!canAcceptTask || busy)
                                                      ? null
                                                      : () => _runTaskAction(
                                                            task.id,
                                                            () => _syncService.claimTask(task.id),
                                                            'Task claimed',
                                                          ),
                                                  icon: const Icon(Icons.front_hand_rounded, size: 18),
                                                  label: const Text('Claim Task'),
                                                ),
                                              if (task.status == 'assigned') ...[
                                                FilledButton.icon(
                                                  onPressed: (!canAcceptTask || busy)
                                                      ? null
                                                      : () => _runTaskAction(
                                                            task.id,
                                                            () => _syncService.transitionTask(
                                                              task.id,
                                                              'start',
                                                              note: 'Started from mobile app',
                                                            ),
                                                            'Task started',
                                                          ),
                                                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                                  label: const Text('Start'),
                                                ),
                                                OutlinedButton.icon(
                                                  onPressed: (!canAcceptTask || busy)
                                                      ? null
                                                      : () => _runTaskAction(
                                                            task.id,
                                                            () => _syncService.transitionTask(
                                                              task.id,
                                                              'reject',
                                                              note: 'Released by volunteer',
                                                            ),
                                                            'Task released',
                                                          ),
                                                  icon: const Icon(Icons.close_rounded, size: 18),
                                                  label: const Text('Reject'),
                                                ),
                                              ],
                                              if (task.status == 'in_progress')
                                                FilledButton.tonalIcon(
                                                  onPressed: (!canAcceptTask || busy)
                                                      ? null
                                                      : () => _runTaskAction(
                                                            task.id,
                                                            () => _syncService.transitionTask(
                                                              task.id,
                                                              'complete',
                                                              note: 'Completed from mobile app',
                                                            ),
                                                            'Task completed',
                                                          ),
                                                  icon: const Icon(Icons.check_circle_rounded, size: 18),
                                                  label: const Text('Complete'),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }
}
