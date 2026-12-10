import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';

class VolunteerScreen extends StatefulWidget {
  final bool showBackButton;

  const VolunteerScreen({super.key, this.showBackButton = true});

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final state = AppStateService.instance;

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
          appBar: UniversalHeader(
            title: 'Volunteer Hub',
            showBackButton: widget.showBackButton,
          ),
          body: SafeArea(
            child: MockStateSwitcher(
              viewState: state.viewState,
              onResetState: () => state.setViewState(MockViewState.normal),
              emptyTitle: 'No volunteer tasks right now',
              emptyMessage: 'All nearby relief tasks are currently covered.',
              emptyIcon: Icons.volunteer_activism_outlined,
              child: ResponsiveContent(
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
                                            Text(context.tr('Availability & Skills'), style: theme.textTheme.titleLarge),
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
                                          onChanged: state.setVolunteerAvailability,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppTokens.s12),
                                  Text(context.tr('Registered Skills'), style: theme.textTheme.titleSmall),
                                  const SizedBox(height: AppTokens.s8),
                                  Wrap(
                                    spacing: AppTokens.s8,
                                    runSpacing: AppTokens.s8,
                                    children: _allSkills.map((skill) {
                                      final active = state.volunteerSkills.contains(skill);
                                      return FilterChip(
                                        label: Text(context.tr(skill)),
                                        selected: active,
                                        onSelected: (_) => state.toggleVolunteerSkill(skill),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppTokens.s24),
                            Text(context.tr('Active Field Task Feed'), style: theme.textTheme.titleLarge),
                          ],
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(AppTokens.s16, 0, AppTokens.s16, 96),
                      sliver: SliverList.separated(
                        itemCount: state.tasks.length,
                        separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
                        itemBuilder: (context, index) {
                          final task = state.tasks[index];
                          return ResqCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: AppTokens.s8,
                                  runSpacing: AppTokens.s8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    RiskLevelBadge(
                                      level: task.urgency,
                                      labelOverride: task.urgency == RiskLevel.high ? 'URGENT' : 'PRIORITY',
                                      compact: true,
                                    ),
                                    Chip(
                                      label: Text(context.tr(task.skillRequired)),
                                      backgroundColor: cs.surfaceContainerHigh,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppTokens.s12),
                                Text(context.tr(task.title), style: theme.textTheme.titleMedium),
                                const SizedBox(height: AppTokens.s4),
                                Text('${context.tr(task.area)} • ${context.tr(task.eta)}', style: theme.textTheme.bodySmall),
                                const SizedBox(height: AppTokens.s12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: task.accepted
                                          ? FilledButton.tonalIcon(
                                              onPressed: () => state.toggleTaskAccepted(task.id),
                                              icon: const Icon(Icons.check_circle_rounded, size: 18),
                                              label: Text(context.tr('Accepted (Tap to Release)')),
                                            )
                                          : FilledButton.icon(
                                              onPressed: () {
                                                state.toggleTaskAccepted(task.id);
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(content: Text(context.tr('Task accepted: ${task.title}'))),
                                                );
                                              },
                                              icon: const Icon(Icons.front_hand_rounded, size: 18),
                                              label: Text(context.tr('Accept Task')),
                                            ),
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
        );
      },
    );
  }
}
