import 'package:flutter/material.dart';
import '../../core/data/mock_data.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  AlertSeverity? _selectedSeverity;
  String _query = '';

  RiskLevel _toRisk(AlertSeverity s) => switch (s) {
        AlertSeverity.high => RiskLevel.high,
        AlertSeverity.medium => RiskLevel.medium,
        AlertSeverity.low => RiskLevel.low,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = AppStateService.instance;

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final filtered = MockData.alerts.where((a) {
          final matchesSeverity = _selectedSeverity == null || a.severity == _selectedSeverity;
          final q = _query.trim().toLowerCase();
          final matchesQuery = q.isEmpty ||
              a.title.toLowerCase().contains(q) ||
              a.area.toLowerCase().contains(q) ||
              a.description.toLowerCase().contains(q);
          return matchesSeverity && matchesQuery;
        }).toList();

        return Scaffold(
          appBar: const UniversalHeader(title: 'Emergency Alerts', showBackButton: true),
          body: SafeArea(
            child: MockStateSwitcher(
              viewState: state.viewState,
              onResetState: () => state.setViewState(MockViewState.normal),
              emptyTitle: 'No alerts match this filter',
              emptyMessage: 'Try clearing severity filters or search terms.',
              emptyIcon: Icons.notifications_off_outlined,
              child: ResponsiveContent(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTokens.s16,
                        AppTokens.s12,
                        AppTokens.s16,
                        AppTokens.s8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ResqSearchField(
                            hintText: context.tr('Search alerts by area or keyword...'),
                            onChanged: (v) => setState(() => _query = v),
                          ),
                          const SizedBox(height: AppTokens.s12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                FilterChip(
                                  label: Text(context.tr('All')),
                                  selected: _selectedSeverity == null,
                                  onSelected: (_) => setState(() => _selectedSeverity = null),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.error_rounded, size: 16),
                                  label: Text(context.tr('High')),
                                  selected: _selectedSeverity == AlertSeverity.high,
                                  onSelected: (_) => setState(() => _selectedSeverity = AlertSeverity.high),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.warning_amber_rounded, size: 16),
                                  label: Text(context.tr('Moderate')),
                                  selected: _selectedSeverity == AlertSeverity.medium,
                                  onSelected: (_) => setState(() => _selectedSeverity = AlertSeverity.medium),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.check_circle_rounded, size: 16),
                                  label: Text(context.tr('Advisory')),
                                  selected: _selectedSeverity == AlertSeverity.low,
                                  onSelected: (_) => setState(() => _selectedSeverity = AlertSeverity.low),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? EmptyStateView(
                              icon: Icons.notifications_none_rounded,
                              title: 'No matching alerts',
                              message: 'No alerts found for your selected severity or search.',
                              actionLabel: 'Clear Filters',
                              onAction: () => setState(() {
                                _selectedSeverity = null;
                                _query = '';
                              }),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(
                                AppTokens.s16,
                                AppTokens.s8,
                                AppTokens.s16,
                                96,
                              ),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
                              itemBuilder: (context, index) {
                                final alert = filtered[index];
                                final risk = _toRisk(alert.severity);
                                final severityLabel = switch (alert.severity) {
                                  AlertSeverity.high => 'HIGH SEVERITY',
                                  AlertSeverity.medium => 'MODERATE',
                                  AlertSeverity.low => 'ADVISORY',
                                };
                                return ResqCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: AppTokens.s8,
                                        runSpacing: AppTokens.s8,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          RiskLevelBadge(level: risk, labelOverride: severityLabel, compact: true),
                                          VerifiedBadge(status: alert.verification),
                                          Text(context.tr(alert.timestamp), style: theme.textTheme.bodySmall),
                                        ],
                                      ),
                                      const SizedBox(height: AppTokens.s12),
                                      Text(context.tr(alert.title), style: theme.textTheme.titleMedium),
                                      const SizedBox(height: AppTokens.s4),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.location_on_outlined,
                                            size: 16,
                                            color: theme.colorScheme.primary,
                                          ),
                                          const SizedBox(width: AppTokens.s4),
                                          Expanded(
                                            child: Text(
                                              '${context.tr(alert.area)} • ${alert.source}',
                                              style: theme.textTheme.bodySmall,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppTokens.s8),
                                      Text(context.tr(alert.description), style: theme.textTheme.bodyMedium),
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
