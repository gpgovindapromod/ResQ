import 'package:flutter/material.dart';
import '../../core/auth/rbac.dart';
import '../../core/data/mock_data.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';
import '../alerts/alerts_screen.dart';
import '../dashboard/authority_dashboard_screen.dart';
import '../donations/donations_screen.dart';
import '../safety/safety_guides_screen.dart';
import '../shelters/shelter_details_screen.dart';
import '../shelters/shelter_screen.dart';
import '../shelters/widgets/shelter_card.dart';
import '../volunteer/volunteer_screen.dart';
import 'widgets/action_grid_widget.dart';
import 'widgets/greeting_widget.dart';
import 'widgets/hero_risk_card.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback? onOpenMap;
  final VoidCallback? onOpenReport;

  const HomeScreen({super.key, this.onOpenMap, this.onOpenReport});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  void _push(Widget page) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  List<({IconData icon, String text})> _whatToDoItems(RiskLevel level) {
    switch (level) {
      case RiskLevel.low:
        return const [
          (icon: Icons.notifications_none_rounded, text: 'Monitor KSDMA advisories daily'),
          (icon: Icons.contact_phone_outlined, text: 'Keep emergency numbers saved offline'),
        ];
      case RiskLevel.medium:
        return const [
          (icon: Icons.backpack_outlined, text: 'Keep emergency kit ready'),
          (icon: Icons.directions_boat_outlined, text: 'Avoid low-lying ferry roads'),
        ];
      case RiskLevel.high:
        return const [
          (icon: Icons.night_shelter_outlined, text: 'Move to nearest open shelter now'),
          (icon: Icons.power_off_outlined, text: 'Switch off mains & keep 112 ready'),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final loc = AppLocalizations.of(context);
    final state = AppStateService.instance;
    final location = LocationService.instance;

    return AnimatedBuilder(
      animation: Listenable.merge([state, location]),
      builder: (context, _) {
        final risk = state.currentFloodRisk;
        final todoItems = _whatToDoItems(risk.level);

        return Scaffold(
          appBar: UniversalHeader(
            showBackButton: false,
            onOpenAlerts: () => _push(const AlertsScreen()),
            titleWidget: InkWell(
              borderRadius: AppTokens.borderRadiusSm,
              onTap: () => LocationService.instance.initOnAppStart(
                promptSettingsIfDisabled: true,
                forcePrompt: true,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppTokens.minTouchTarget),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: c.headerActionBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.headerActionBorder),
                      ),
                      alignment: Alignment.center,
                      child: Icon(Icons.location_on_rounded, color: c.onHeader, size: 20),
                    ),
                    const SizedBox(width: AppTokens.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            location.isLoading
                                ? '${loc.translate('current_location')} • ${loc.translate('locating')}'
                                : location.hasLiveFix && location.accuracyMeters != null
                                    ? '${loc.translate('current_location')} • ±${location.accuracyMeters!.round()} m'
                                    : loc.translate('current_location'),
                            style: theme.textTheme.labelSmall?.copyWith(color: c.onHeaderMuted),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            context.tr(location.locationName),
                            style: theme.textTheme.titleSmall?.copyWith(color: c.onHeader, fontWeight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          body: SafeArea(
            child: MockStateSwitcher(
              viewState: state.viewState,
              onResetState: () => state.setViewState(MockViewState.normal),
              emptyTitle: 'No regional updates',
              emptyMessage: 'Pull down to refresh and view flood status.',
              emptyIcon: Icons.water_drop_outlined,
              child: RefreshIndicator(
                onRefresh: () => location.initOnAppStart(
                  promptSettingsIfDisabled: true,
                  forcePrompt: true,
                ),
                child: ResponsiveContent(
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s12, AppTokens.s16, AppTokens.s24),
                    children: [
                      GreetingWidget(loc: loc),
                      const SizedBox(height: AppTokens.s16),
                      HeroRiskCard(
                        risk: risk,
                        isOffline: state.isOffline,
                        onTap: widget.onOpenMap,
                      ),
                      const SizedBox(height: AppTokens.s16),
                      // "What to do now" — two concise, icon-led action points
                      ResqCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                spacing: AppTokens.s8,
                                runSpacing: AppTokens.s8,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(context.tr('What to do now'), style: theme.textTheme.titleMedium),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: AppTokens.s4),
                                    decoration: BoxDecoration(
                                      color: cs.primaryContainer,
                                      borderRadius: AppTokens.borderRadiusPill,
                                    ),
                                    child: Text(
                                      context.tr('${todoItems.length} Actions'),
                                      style: theme.textTheme.labelSmall?.copyWith(color: cs.onPrimaryContainer),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppTokens.s12),
                            ...todoItems.map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(bottom: AppTokens.s8),
                                child: Row(
                                  children: [
                                    ResqSquircleIcon(
                                      icon: item.icon,
                                      size: 36,
                                      iconSize: 18,
                                    ),
                                    const SizedBox(width: AppTokens.s12),
                                    Expanded(
                                      child: Text(context.tr(item.text), style: theme.textTheme.bodyLarge),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppTokens.s16),
                      ActionGridWidget(
                        loc: loc,
                        onOpenMap: widget.onOpenMap ?? () {},
                        onOpenShelters: () => _push(ShelterScreen(onOpenMainMap: widget.onOpenMap)),
                        onOpenReport: widget.onOpenReport ?? () {},
                        onOpenSafety: () => _push(const SafetyGuidesScreen()),
                      ),
                      if (state.authorizationSubject.effectiveRole != UserRole.citizen) ...[
                        const SizedBox(height: AppTokens.s16),
                        _buildRoleSpotlight(context, state),
                      ],
                      const SizedBox(height: AppTokens.s24),
                      SectionHeader(
                        title: loc.translate('latest_alerts'),
                        actionLabel: loc.translate('view_all'),
                        onAction: () => _push(const AlertsScreen()),
                      ),
                      const SizedBox(height: AppTokens.s8),
                      ...() {
                        final visibleAlerts = MockData.alerts.where((alert) {
                          if (alert.severity == AlertSeverity.high) {
                            return state.emergencyAlerts;
                          }
                          if (alert.severity == AlertSeverity.medium) {
                            return state.nearbyAlerts;
                          }
                          return state.shelterUpdates || state.emergencyAlerts;
                        }).take(2).toList();
                        if (visibleAlerts.isEmpty) {
                          return [
                            ResqCard(
                              onTap: () => _push(const AlertsScreen()),
                              child: Text(
                                loc.tr('Alert notifications are muted in Profile preferences. Tap to view all alerts.'),
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            const SizedBox(height: AppTokens.s12),
                          ];
                        }
                        return visibleAlerts
                            .map(
                              (alert) => Padding(
                                padding: const EdgeInsets.only(bottom: AppTokens.s12),
                                child: _AlertPreviewCard(
                                  alert: alert,
                                  onTap: () => _push(const AlertsScreen()),
                                ),
                              ),
                            )
                            .toList();
                      }(),
                      const SizedBox(height: AppTokens.s12),
                      SectionHeader(
                        title: loc.translate('nearby_shelters'),
                        actionLabel: loc.translate('view_all'),
                        onAction: () => _push(ShelterScreen(onOpenMainMap: widget.onOpenMap)),
                      ),
                      const SizedBox(height: AppTokens.s8),
                      ...state.shelters.take(2).map(
                            (shelter) => Padding(
                              padding: const EdgeInsets.only(bottom: AppTokens.s12),
                              child: ShelterCard(
                                shelter: shelter,
                                onViewDetails: () => _push(
                                  ShelterDetailsScreen(shelter: shelter, onOpenMap: widget.onOpenMap),
                                ),
                                onDirections: () {
                                  state.startNavigationTo(shelter);
                                  widget.onOpenMap?.call();
                                },
                              ),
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

  Widget _buildRoleSpotlight(BuildContext context, AppStateService state) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final subject = state.authorizationSubject;
    if (AuthorizationService.hasPermission(
        subject, AppPermission.viewAuthorityDashboard)) {
      final urgent = state.incidents
          .where((i) => i.status == 'Urgent' || i.status == 'Pending Review')
          .length;
      return ResqCard(
        backgroundColor: cs.primaryContainer,
        onTap: () => _push(const AuthorityDashboardScreen()),
        child: Row(
          children: [
            ResqSquircleIcon(
              icon: Icons.admin_panel_settings_rounded,
              backgroundColor: cs.primary,
              foregroundColor: cs.onPrimary,
            ),
            const SizedBox(width: AppTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(subject.effectiveRole == UserRole.ngoRelief
                        ? 'NGO Camp Operations'
                        : 'KSDMA Incident Command'),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(color: cs.onPrimaryContainer),
                  ),
                  Text(
                    context.tr('$urgent priority incidents awaiting action'),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: cs.onPrimaryContainer),
                  ),
                ],
              ),
            ),
            const ResqTrailingArrow(),
          ],
        ),
      );
    }
    if (AuthorizationService.hasPermission(
        subject, AppPermission.viewVolunteerHub)) {
      final nextTask = state.tasks.first;
      return ResqCard(
        backgroundColor: cs.primaryContainer,
        onTap: () => _push(const VolunteerScreen()),
        child: Row(
          children: [
            ResqSquircleIcon(
              icon: Icons.volunteer_activism_rounded,
              backgroundColor: cs.primary,
              foregroundColor: cs.onPrimary,
            ),
            const SizedBox(width: AppTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('Volunteer Dispatch Ready'),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(color: cs.onPrimaryContainer),
                  ),
                  Text(
                    context.tr('Next task: ${nextTask.title} (${nextTask.area})'),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: cs.onPrimaryContainer),
                  ),
                ],
              ),
            ),
            const ResqTrailingArrow(),
          ],
        ),
      );
    }
    if (subject.effectiveRole == UserRole.donor &&
        AuthorizationService.hasPermission(
            subject, AppPermission.viewDonationsPortal)) {
      final campaign = state.campaigns.first;
      return ResqCard(
        backgroundColor: cs.primaryContainer,
        onTap: () => _push(const DonationsScreen()),
        child: Row(
          children: [
            ResqSquircleIcon(
              icon: Icons.favorite_rounded,
              backgroundColor: cs.primary,
              foregroundColor: cs.onPrimary,
            ),
            const SizedBox(width: AppTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('Featured Verified Relief Fund'),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(color: cs.onPrimaryContainer),
                  ),
                  Text(
                    '${campaign.title} • Audited ${campaign.lastAuditDate}',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: cs.onPrimaryContainer),
                  ),
                ],
              ),
            ),
            const ResqTrailingArrow(),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _AlertPreviewCard extends StatelessWidget {
  final AlertNotice alert;
  final VoidCallback onTap;

  const _AlertPreviewCard({required this.alert, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final risk = switch (alert.severity) {
      AlertSeverity.high => RiskLevel.high,
      AlertSeverity.medium => RiskLevel.medium,
      AlertSeverity.low => RiskLevel.low,
    };
    return ResqCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppTokens.s8,
            runSpacing: AppTokens.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RiskLevelBadge(level: risk, compact: true),
              VerifiedBadge(status: alert.verification),
              Text(alert.timestamp, style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: AppTokens.s8),
          Text(alert.title, style: theme.textTheme.titleSmall),
          const SizedBox(height: AppTokens.s4),
          Text('${alert.area} — ${alert.description}', style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
