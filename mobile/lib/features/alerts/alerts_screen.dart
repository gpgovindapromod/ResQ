import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/repositories/disaster_repositories.dart';
import '../../core/services/app_state_service.dart';
import '../../core/state/async_state.dart';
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
  final TextEditingController _searchController = TextEditingController();
  late final ScrollController _scrollController;
  late final PaginatedListController<AlertNotice> _controller;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScroll);
    _controller = PaginatedListController<AlertNotice>(
      pageSize: 15,
      fetcher: (req) => RepositoryRegistry.instance.alerts.fetchAlerts(
        req,
        severity: _selectedSeverity,
      ),
    );
    _controller.loadInitial(query: _query);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      _controller.loadMore();
    }
  }

  void _reload() {
    _controller.loadInitial(query: _query);
  }

  RiskLevel _toRisk(AlertSeverity s) => switch (s) {
        AlertSeverity.high => RiskLevel.high,
        AlertSeverity.medium => RiskLevel.medium,
        AlertSeverity.low => RiskLevel.low,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = AppStateService.instance;

    return ValueListenableBuilder<MockViewState>(
      valueListenable: state.viewStateListenable,
      builder: (context, viewState, _) {
        return Scaffold(
          appBar: const UniversalHeader(title: 'Emergency Alerts', showBackButton: true),
          body: SafeArea(
            child: MockStateSwitcher(
              viewState: viewState,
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
                            controller: _searchController,
                            hintText: context.tr('Search alerts by area or keyword...'),
                            onChanged: (v) {
                              setState(() => _query = v);
                              _reload();
                            },
                            onClear: () {
                              setState(() => _query = '');
                              _reload();
                            },
                          ),
                          const SizedBox(height: AppTokens.s12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                FilterChip(
                                  label: Text(context.tr('All')),
                                  selected: _selectedSeverity == null,
                                  onSelected: (_) {
                                    setState(() => _selectedSeverity = null);
                                    _reload();
                                  },
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.error_rounded, size: 16),
                                  label: Text(context.tr('High')),
                                  selected: _selectedSeverity == AlertSeverity.high,
                                  onSelected: (_) {
                                    setState(() => _selectedSeverity = AlertSeverity.high);
                                    _reload();
                                  },
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.warning_amber_rounded, size: 16),
                                  label: Text(context.tr('Moderate')),
                                  selected: _selectedSeverity == AlertSeverity.medium,
                                  onSelected: (_) {
                                    setState(() => _selectedSeverity = AlertSeverity.medium);
                                    _reload();
                                  },
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.check_circle_rounded, size: 16),
                                  label: Text(context.tr('Advisory')),
                                  selected: _selectedSeverity == AlertSeverity.low,
                                  onSelected: (_) {
                                    setState(() => _selectedSeverity = AlertSeverity.low);
                                    _reload();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          final asyncState = _controller.state;
                          if (asyncState.isLoading && asyncState.valueOrNull == null) {
                            return ListView.separated(
                              padding: const EdgeInsets.all(AppTokens.s16),
                              itemCount: 3,
                              separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
                              itemBuilder: (_, _) => const SkeletonCard(),
                            );
                          }
                          if (asyncState.hasError && asyncState.valueOrNull == null) {
                            return ErrorStateView(
                              title: 'Could not load alerts',
                              message: (asyncState as AsyncError<List<AlertNotice>>).error.message,
                              onRetry: _controller.refresh,
                            );
                          }
                          final filtered = _controller.items;
                          if (filtered.isEmpty) {
                            return EmptyStateView(
                              icon: Icons.notifications_none_rounded,
                              title: 'No matching alerts',
                              message: 'No alerts found for your selected severity or search.',
                              actionLabel: 'Clear Filters',
                              onAction: () {
                                _searchController.clear();
                                setState(() {
                                  _selectedSeverity = null;
                                  _query = '';
                                });
                                _reload();
                              },
                            );
                          }

                          return RefreshIndicator(
                            onRefresh: _controller.refresh,
                            child: ListView.separated(
                              controller: _scrollController,
                              padding: const EdgeInsets.fromLTRB(
                                AppTokens.s16,
                                AppTokens.s8,
                                AppTokens.s16,
                                96,
                              ),
                              itemCount: filtered.length + (_controller.isLoadingMore ? 1 : 0),
                              separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
                              itemBuilder: (context, index) {
                                if (index >= filtered.length) {
                                  return const Padding(
                                    padding: EdgeInsets.symmetric(vertical: AppTokens.s12),
                                    child: Center(child: CircularProgressIndicator()),
                                  );
                                }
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
                                          RiskLevelBadge(
                                            level: risk,
                                            labelOverride: severityLabel,
                                            compact: true,
                                          ),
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
