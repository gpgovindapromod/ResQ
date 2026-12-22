import 'package:flutter/material.dart';
import '../../core/auth/rbac.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';

class DonationsScreen extends StatelessWidget {
  final bool showBackButton;

  const DonationsScreen({super.key, this.showBackButton = true});

  String _formatInr(int amount) {
    final lakhs = amount / 100000;
    if (lakhs >= 1) return '₹${lakhs.toStringAsFixed(2)}L';
    return '₹${(amount / 1000).toStringAsFixed(0)}k';
  }

  void _showContributeSheet(BuildContext context, DonationCampaign campaign) {
    final theme = Theme.of(context);
    int selectedAmount = 500;

    showResqModalSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(ctx.tr('Contribute to Relief'), style: theme.textTheme.titleLarge),
                  const SizedBox(height: AppTokens.s4),
                  Text(ctx.tr(campaign.title), style: theme.textTheme.bodyMedium),
                  const SizedBox(height: AppTokens.s16),
                  Wrap(
                    spacing: AppTokens.s8,
                    runSpacing: AppTokens.s8,
                    children: [250, 500, 1000, 2500].map((amt) {
                      return ChoiceChip(
                        label: Text('₹$amt'),
                        selected: selectedAmount == amt,
                        onSelected: (_) => setSheetState(() => selectedAmount = amt),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppTokens.s16),
                  ResqCard(
                    backgroundColor: theme.colorScheme.surfaceContainerHigh,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(ctx.tr('Transparency & Audit'), style: theme.textTheme.titleSmall),
                        const SizedBox(height: AppTokens.s4),
                        Text(ctx.tr('Last audit: ${campaign.lastAuditDate}'), style: theme.textTheme.bodySmall),
                        const SizedBox(height: AppTokens.s4),
                        Text(ctx.tr(campaign.auditNote), style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTokens.s16),
                  FilledButton.icon(
                    onPressed: () {
                      final state = AppStateService.instance;
                      final ok = state.pledgeDonation(campaign.id, selectedAmount);
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? context.tr('Pledge of ₹$selectedAmount recorded for ${campaign.title}')
                                : AuthorizationService.denialReason(
                                    state.authorizationSubject,
                                    AppPermission.pledgeDonation,
                                  ),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.favorite_rounded, size: 18),
                    label: Text(ctx.tr('Pledge ₹$selectedAmount')),
                  ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final state = AppStateService.instance;

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
          appBar: UniversalHeader(
            title: 'Relief Donations',
            showBackButton: showBackButton,
          ),
          body: SafeArea(
            child: MockStateSwitcher(
              viewState: state.viewState,
              onResetState: () => state.setViewState(MockViewState.normal),
              emptyTitle: 'No active campaigns',
              emptyMessage: 'Verified relief campaigns will appear here.',
              emptyIcon: Icons.volunteer_activism_outlined,
              child: ResponsiveContent(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s16, AppTokens.s16, 96),
                  itemCount: state.campaigns.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
                  itemBuilder: (context, index) {
                    final campaign = state.campaigns[index];
                    return ResqCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: AppTokens.s8,
                            runSpacing: AppTokens.s8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              VerifiedBadge(status: campaign.verification),
                              Chip(
                                label: Text(campaign.district),
                                backgroundColor: cs.surfaceContainerHigh,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTokens.s12),
                          Text(context.tr(campaign.title), style: theme.textTheme.titleMedium),
                          const SizedBox(height: AppTokens.s4),
                          Text(context.tr('Organiser: ${campaign.organizer}'), style: theme.textTheme.bodySmall),
                          const SizedBox(height: AppTokens.s12),
                          CapacityBar(
                            ratio: campaign.progress,
                            color: c.riskLow,
                            leftLabel: context.tr('${_formatInr(campaign.raisedInr)} raised of ${_formatInr(campaign.goalInr)}'),
                            rightLabel: context.tr('${campaign.donorsCount} donors'),
                          ),
                          const SizedBox(height: AppTokens.s12),
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: Text(context.tr('Transparency & Fund Breakdown'), style: theme.textTheme.titleSmall),
                            subtitle: Text(context.tr('Last audited: ${campaign.lastAuditDate}'), style: theme.textTheme.bodySmall),
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(bottom: AppTokens.s8),
                                child: Text(context.tr(campaign.auditNote), style: theme.textTheme.bodySmall),
                              ),
                              ...campaign.fundBreakdown.map(
                                (item) => Padding(
                                  padding: const EdgeInsets.only(bottom: AppTokens.s4),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(Icons.check_rounded, size: 16, color: c.riskLowText),
                                      const SizedBox(width: AppTokens.s8),
                                      Expanded(child: Text(context.tr(item), style: theme.textTheme.bodySmall)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTokens.s12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: state.hasPermission(AppPermission.pledgeDonation)
                                  ? () => _showContributeSheet(context, campaign)
                                  : null,
                              child: Text(context.tr('Donate Now')),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
