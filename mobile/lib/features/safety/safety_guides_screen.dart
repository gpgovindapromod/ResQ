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

class SafetyGuidesScreen extends StatefulWidget {
  const SafetyGuidesScreen({super.key});

  @override
  State<SafetyGuidesScreen> createState() => _SafetyGuidesScreenState();
}

class _SafetyGuidesScreenState extends State<SafetyGuidesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _selectedCategory = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final state = AppStateService.instance;
    final categories = ['All', 'Flood Safety', 'Health & Hygiene', 'Electrical & Snakes'];

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final filtered = MockData.safetyGuides.where((g) {
          final catOk = _selectedCategory == 'All' || g.category == _selectedCategory;
          final q = _query.trim().toLowerCase();
          final queryOk = q.isEmpty ||
              g.title.toLowerCase().contains(q) ||
              g.summary.toLowerCase().contains(q) ||
              g.steps.any((s) => s.toLowerCase().contains(q));
          return catOk && queryOk;
        }).toList();

        return Scaffold(
          appBar: const UniversalHeader(title: 'Health & Safety Guides', showBackButton: true),
          body: SafeArea(
            child: MockStateSwitcher(
              viewState: state.viewState,
              onResetState: () => state.setViewState(MockViewState.normal),
              emptyTitle: 'No safety guides available',
              emptyMessage: 'Offline safety manual cache is currently empty.',
              emptyIcon: Icons.health_and_safety_outlined,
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
                            hintText: context.tr('Search first aid, leptospirosis, electrical...'),
                            onChanged: (v) => setState(() => _query = v),
                            onClear: () => setState(() => _query = ''),
                          ),
                          const SizedBox(height: AppTokens.s12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: categories.map((cat) {
                                return Padding(
                                  padding: const EdgeInsets.only(right: AppTokens.s8),
                                  child: FilterChip(
                                    label: Text(context.tr(cat)),
                                    selected: _selectedCategory == cat,
                                    onSelected: (_) => setState(() => _selectedCategory = cat),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? EmptyStateView(
                              icon: Icons.search_off_rounded,
                              title: 'No matching guides',
                              message: 'Try a different keyword or reset the category filter.',
                              actionLabel: 'Reset Search',
                              onAction: () {
                                _searchController.clear();
                                setState(() {
                                  _query = '';
                                  _selectedCategory = 'All';
                                });
                              },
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
                                final guide = filtered[index];
                                return ResqCard(
                                  child: ExpansionTile(
                                    tilePadding: EdgeInsets.zero,
                                    childrenPadding: const EdgeInsets.only(top: AppTokens.s8),
                                    leading: ResqSquircleIcon(
                                      icon: guide.icon,
                                      size: 42,
                                      iconSize: 22,
                                    ),
                                    title: Text(context.tr(guide.title), style: theme.textTheme.titleMedium),
                                    subtitle: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const SizedBox(height: AppTokens.s4),
                                        Text(context.tr(guide.summary), style: theme.textTheme.bodySmall),
                                        const SizedBox(height: AppTokens.s8),
                                        Wrap(
                                          spacing: AppTokens.s8,
                                          runSpacing: AppTokens.s4,
                                          children: [
                                            VerifiedBadge(
                                              status: VerificationStatus.verified,
                                              customLabel: guide.verifiedBy,
                                            ),
                                            const OfflineSavedBadge(label: 'Cached offline'),
                                          ],
                                        ),
                                      ],
                                    ),
                                    children: guide.steps.asMap().entries.map((entry) {
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: AppTokens.s8),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              width: 24,
                                              height: 24,
                                              decoration: BoxDecoration(
                                                color: cs.primary,
                                                borderRadius: AppTokens.borderRadiusSm,
                                              ),
                                              alignment: Alignment.center,
                                              child: Text(
                                                '${entry.key + 1}',
                                                style: theme.textTheme.labelSmall?.copyWith(color: cs.onPrimary),
                                              ),
                                            ),
                                            const SizedBox(width: AppTokens.s12),
                                            Expanded(
                                              child: Text(context.tr(entry.value), style: theme.textTheme.bodyMedium),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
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
