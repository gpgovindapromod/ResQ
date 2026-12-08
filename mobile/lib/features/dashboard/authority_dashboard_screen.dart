import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';

class AuthorityDashboardScreen extends StatefulWidget {
  const AuthorityDashboardScreen({super.key});

  @override
  State<AuthorityDashboardScreen> createState() => _AuthorityDashboardScreenState();
}

class _AuthorityDashboardScreenState extends State<AuthorityDashboardScreen> {
  int _section = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final state = AppStateService.instance;

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final urgentCount = state.incidents.where((i) => i.status == 'Urgent' || i.status == 'Pending Review').length;
        final totalOccupied = state.shelters.fold<int>(0, (sum, s) => sum + s.currentOccupancy);
        final totalCapacity = state.shelters.fold<int>(0, (sum, s) => sum + s.maxCapacity);

        return Scaffold(
          appBar: UniversalHeader(
            title: state.role == UserRole.ngoRelief ? 'NGO Relief Command' : 'Authority Dashboard',
            showBackButton: true,
          ),
          body: SafeArea(
            child: MockStateSwitcher(
              viewState: state.viewState,
              onResetState: () => state.setViewState(MockViewState.normal),
              emptyTitle: 'No active command records',
              emptyMessage: 'Incidents, shelters, and assignments will appear here.',
              emptyIcon: Icons.admin_panel_settings_outlined,
              child: ResponsiveContent(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s16, AppTokens.s16, 96),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ResqCard(
                            backgroundColor: c.riskHighBg,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(context.tr('Open Incidents'), style: theme.textTheme.labelMedium?.copyWith(color: c.riskHighText)),
                                const SizedBox(height: AppTokens.s4),
                                Text(context.tr('$urgentCount Priority'), style: theme.textTheme.titleLarge?.copyWith(color: c.riskHighText)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: AppTokens.s12),
                        Expanded(
                          child: ResqCard(
                            backgroundColor: cs.primaryContainer,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(context.tr('Shelter Load'), style: theme.textTheme.labelMedium?.copyWith(color: cs.onPrimaryContainer)),
                                const SizedBox(height: AppTokens.s4),
                                Text('$totalOccupied / $totalCapacity', style: theme.textTheme.titleLarge?.copyWith(color: cs.onPrimaryContainer)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.s16),
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment(value: 0, label: Text(context.tr('Incidents')), icon: const Icon(Icons.report_problem_outlined)),
                        ButtonSegment(value: 1, label: Text(context.tr('Shelters')), icon: const Icon(Icons.night_shelter_outlined)),
                        ButtonSegment(value: 2, label: Text(context.tr('Volunteers')), icon: const Icon(Icons.groups_outlined)),
                      ],
                      selected: {_section},
                      onSelectionChanged: (v) => setState(() => _section = v.first),
                    ),
                    const SizedBox(height: AppTokens.s16),
                    if (_section == 0)
                      ...state.incidents.map((inc) => Padding(
                            padding: const EdgeInsets.only(bottom: AppTokens.s12),
                            child: ResqCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: AppTokens.s8,
                                    runSpacing: AppTokens.s8,
                                    children: [
                                      VerifiedBadge(status: inc.verification),
                                      if (inc.savedOffline) const OfflineSavedBadge(),
                                      Chip(label: Text(inc.status)),
                                    ],
                                  ),
                                  const SizedBox(height: AppTokens.s8),
                                  Text(inc.title, style: theme.textTheme.titleMedium),
                                  Text('${inc.area} • ${inc.timestamp}', style: theme.textTheme.bodySmall),
                                  const SizedBox(height: AppTokens.s8),
                                  Text(inc.description, style: theme.textTheme.bodyMedium),
                                  if (inc.photoPath != null && File(inc.photoPath!).existsSync()) ...[
                                    const SizedBox(height: AppTokens.s8),
                                    ClipRRect(
                                      borderRadius: AppTokens.borderRadiusSm,
                                      child: Image.file(
                                        File(inc.photoPath!),
                                        height: 120,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ],
                                  if (inc.photoGeoTag != null) ...[
                                    const SizedBox(height: AppTokens.s8),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.gps_fixed_rounded,
                                          size: 16,
                                          color: inc.photoGeoTag!.isGpsVerified ? c.riskLowText : c.riskMediumText,
                                        ),
                                        const SizedBox(width: AppTokens.s8),
                                        Expanded(
                                          child: Text(
                                            '${inc.photoGeoTag!.locality} • ${inc.photoGeoTag!.formattedCoordinates} (${inc.photoGeoTag!.formattedTimestamp})',
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: AppTokens.s12),
                                  if (inc.assignedTeam != null)
                                    Text(
                                      context.tr('Assigned: ${inc.assignedTeam}'),
                                      style: theme.textTheme.labelMedium?.copyWith(color: cs.primary),
                                    )
                                  else
                                    FilledButton.tonalIcon(
                                      onPressed: () {
                                        state.assignIncident(inc.id, 'DDMA Rapid Team Alpha');
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text(context.tr('Dispatched team to ${inc.area}'))),
                                        );
                                      },
                                      icon: const Icon(Icons.send_rounded, size: 18),
                                      label: Text(context.tr('Verify & Dispatch Team')),
                                    ),
                                ],
                              ),
                            ),
                          )),
                    if (_section == 1)
                      ...state.shelters.map((shelter) {
                        final risk = switch (shelter.availability) {
                          ShelterAvailability.open => RiskLevel.low,
                          ShelterAvailability.fillingFast => RiskLevel.medium,
                          ShelterAvailability.full => RiskLevel.high,
                        };
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppTokens.s12),
                          child: ResqCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: Text(shelter.name, style: theme.textTheme.titleMedium)),
                                    RiskLevelBadge(
                                      level: risk,
                                      labelOverride: shelter.availability.name.toUpperCase(),
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppTokens.s8),
                                CapacityBar(
                                  ratio: shelter.ratio,
                                  color: RiskLevelBadge.resolve(context, risk).$1,
                                  leftLabel: shelter.address,
                                  rightLabel: '${shelter.currentOccupancy}/${shelter.maxCapacity}',
                                ),
                                const SizedBox(height: AppTokens.s12),
                                Wrap(
                                  spacing: AppTokens.s8,
                                  runSpacing: AppTokens.s8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => state.adjustShelterOccupancy(shelter.id, -10),
                                      icon: const Icon(Icons.remove_rounded, size: 18),
                                      label: const Text('-10'),
                                    ),
                                    FilledButton.tonalIcon(
                                      onPressed: () => state.adjustShelterOccupancy(shelter.id, 10),
                                      icon: const Icon(Icons.add_rounded, size: 18),
                                      label: Text(context.tr('+10 Occupants')),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    if (_section == 2)
                      ...state.tasks.map((task) => Padding(
                            padding: const EdgeInsets.only(bottom: AppTokens.s12),
                            child: ResqCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: Text(task.title, style: theme.textTheme.titleMedium)),
                                      RiskLevelBadge(
                                        level: task.urgency,
                                        labelOverride: task.urgency == RiskLevel.high ? 'HIGH' : 'MED',
                                        compact: true,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppTokens.s4),
                                  Text('${task.area} • ${task.skillRequired}', style: theme.textTheme.bodySmall),
                                  const SizedBox(height: AppTokens.s12),
                                  Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            context.tr(task.assignedVolunteer != null
                                                ? 'Assigned to: ${task.assignedVolunteer}'
                                                : 'Unassigned'),
                                            style: theme.textTheme.labelMedium,
                                          ),
                                        ),
                                        FilledButton.tonal(
                                          onPressed: () => state.toggleTaskAccepted(task.id),
                                          child: Text(context.tr(task.accepted ? 'Reassign' : 'Assign Me')),
                                        ),
                                      ],
                                  ),
                                ],
                              ),
                            ),
                          )),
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
