import 'package:flutter/material.dart';
import '../../core/auth/rbac.dart';
import '../../core/data/mock_data.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/sos_sheet.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';
import '../alerts/alerts_screen.dart';
import '../dashboard/authority_dashboard_screen.dart';
import '../donations/donations_screen.dart';
import '../safety/safety_guides_screen.dart';
import '../shelters/shelter_screen.dart';
import '../volunteer/volunteer_screen.dart';

/// Tab 4 (Help) hub showing role-appropriate relief tools without cluttering Citizen users.
class HelpHubScreen extends StatelessWidget {
  final VoidCallback? onOpenMap;

  const HelpHubScreen({super.key, this.onOpenMap});

  void _push(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  List<Widget> _tilesForRole(BuildContext context, AppStateService state) {
    final subject = state.authorizationSubject;
    final effectiveRole = subject.effectiveRole;
    final theme = Theme.of(context);
    final c = context.resqColors;
    final isDark = theme.brightness == Brightness.dark;
    final openShelters = state.shelters
        .where((s) =>
            s.availability == ShelterAvailability.open ||
            s.availability == ShelterAvailability.fillingFast)
        .length;

    final sheltersCard = _HubCard(
      icon: Icons.night_shelter_rounded,
      iconBg: isDark ? c.infoBg : c.headerBg,
      iconFg: isDark ? c.infoText : c.onHeader,
      accent: isDark ? c.info : c.headerBg,
      title: 'Shelter Locator',
      subtitle: '$openShelters open relief camps near Kollam',
      badge: state.isOffline ? const OfflineSavedBadge(label: 'Cached offline') : null,
      onTap: () => _push(context, ShelterScreen(onOpenMainMap: onOpenMap)),
    );

    final safetyCard = _HubCard(
      icon: Icons.health_and_safety_rounded,
      iconBg: isDark ? c.riskLowBg : c.riskLow,
      iconFg: isDark ? c.riskLowText : c.onHeader,
      accent: c.riskLow,
      title: 'Health & Flood Safety Guides',
      subtitle: 'First aid, water safety & electrical precautions',
      badge: const OfflineSavedBadge(label: 'Offline manual'),
      onTap: () => _push(context, const SafetyGuidesScreen()),
    );

    final alertsCard = _HubCard(
      icon: Icons.notifications_active_rounded,
      iconBg: isDark ? c.riskMediumBg : c.riskMedium,
      iconFg: isDark ? c.riskMediumText : c.onHeader,
      accent: c.riskMedium,
      title: 'Emergency Alerts',
      subtitle: '${MockData.alerts.length} flood & road advisories',
      onTap: () => _push(context, const AlertsScreen()),
    );

    final donationsCard = _HubCard(
      icon: Icons.favorite_rounded,
      iconBg: isDark ? c.riskHighBg : c.sos,
      iconFg: isDark ? c.riskHighText : c.onSos,
      accent: c.sos,
      title: 'Verified Relief Donations',
      subtitle: '${state.campaigns.length} Kerala campaigns with audit logs',
      badge: const VerifiedBadge(status: VerificationStatus.verified, customLabel: 'Audited'),
      onTap: () => _push(context, const DonationsScreen()),
    );

    final volunteerCard = _HubCard(
      icon: Icons.volunteer_activism_rounded,
      iconBg: isDark ? c.infoBg : c.headerBg,
      iconFg: isDark ? c.infoText : c.onHeader,
      accent: isDark ? c.info : c.headerBg,
      title: 'Volunteer Onboarding & Task Feed',
      subtitle: '${state.tasks.length} field tasks • ${state.volunteerAvailable ? "Available" : "Paused"}',
      onTap: () => _push(context, const VolunteerScreen()),
    );

    final commandCard = _HubCard(
      icon: Icons.admin_panel_settings_rounded,
      iconBg: isDark ? c.infoBg : c.headerBg,
      iconFg: isDark ? c.infoText : c.onHeader,
      accent: isDark ? c.info : c.headerBg,
      title: effectiveRole == UserRole.ngoRelief ? 'NGO Relief Coordination' : 'Authority Command Dashboard',
      subtitle: '${state.incidents.length} active incidents • ${state.shelters.length} camps managed',
      badge: VerifiedBadge(
        status: VerificationStatus.verified,
        customLabel: effectiveRole == UserRole.ngoRelief ? 'NGO Mode' : 'DDMA Command',
      ),
      onTap: () => _push(context, const AuthorityDashboardScreen()),
    );

    final cards = <Widget>[];
    if (AuthorizationService.hasPermission(subject, AppPermission.viewAuthorityDashboard)) {
      cards.add(commandCard);
    }
    if (AuthorizationService.hasPermission(subject, AppPermission.viewVolunteerHub) &&
        effectiveRole == UserRole.volunteer) {
      cards.add(volunteerCard);
    }
    if (effectiveRole == UserRole.donor &&
        AuthorizationService.hasPermission(subject, AppPermission.viewDonationsPortal)) {
      cards.add(donationsCard);
    }
    cards.addAll([
      if (AuthorizationService.hasPermission(subject, AppPermission.viewShelters)) sheltersCard,
      if (effectiveRole != UserRole.ngoRelief && effectiveRole != UserRole.authority) safetyCard,
      if (AuthorizationService.hasPermission(subject, AppPermission.viewAlerts)) alertsCard,
      if (effectiveRole == UserRole.ngoRelief &&
          AuthorizationService.hasPermission(subject, AppPermission.viewDonationsPortal))
        donationsCard,
      if ((effectiveRole == UserRole.ngoRelief || effectiveRole == UserRole.authority) &&
          AuthorizationService.hasPermission(subject, AppPermission.viewAssignedVolunteerTasks))
        volunteerCard,
      if (effectiveRole == UserRole.citizen &&
          AuthorizationService.hasPermission(subject, AppPermission.viewDonationsPortal))
        donationsCard,
    ]);
    return cards.isEmpty ? [sheltersCard, safetyCard, alertsCard] : cards;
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
        final role = state.role;
        final tiles = _tilesForRole(context, state);
        final isCitizen = role == UserRole.citizen;

        return Scaffold(
          appBar: const UniversalHeader(title: 'Help & Relief Hub', showBackButton: false),
          body: SafeArea(
            child: ResponsiveContent(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s12, AppTokens.s16, AppTokens.s24),
                children: [
                  ResqCard(
                    backgroundColor: c.headerBg,
                    elevation: 2,
                    borderSide: BorderSide.none,
                    padding: const EdgeInsets.all(AppTokens.s16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: AppTokens.s12, vertical: AppTokens.s4),
                                decoration: BoxDecoration(
                                  color: c.headerActionBg,
                                  borderRadius: AppTokens.borderRadiusPill,
                                  border: Border.all(color: c.headerActionBorder),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isCitizen ? Icons.support_rounded : role.icon,
                                      size: 14,
                                      color: c.onHeader,
                                    ),
                                    const SizedBox(width: AppTokens.s8),
                                    Flexible(
                                      child: Text(
                                        context.tr(isCitizen ? 'Kollam District Support' : 'Active Role: ${role.label}'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall?.copyWith(color: c.onHeader),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: AppTokens.s8),
                            Icon(Icons.verified_user_outlined, size: 20, color: c.onHeaderMuted),
                          ],
                        ),
                        const SizedBox(height: AppTokens.s12),
                        Text(
                          context.tr(isCitizen ? 'Kerala Relief Services' : '${role.label} Command Hub'),
                          style: theme.textTheme.headlineSmall?.copyWith(color: c.onHeader),
                        ),
                        const SizedBox(height: AppTokens.s4),
                        Text(
                          context.tr(isCitizen
                              ? 'Access open shelters, offline safety guides, verified alerts & relief campaigns.'
                              : role.summary),
                          style: theme.textTheme.bodySmall?.copyWith(color: c.onHeaderMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTokens.s16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('RELIEF SERVICES'),
                          style: theme.textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: AppTokens.s4),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: AppTokens.borderRadiusPill,
                        ),
                        child: Text(
                          context.tr('${tiles.length} Modules'),
                          style: theme.textTheme.labelSmall?.copyWith(color: cs.onPrimaryContainer),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s12),
                  ...tiles.map((tile) => Padding(
                        padding: const EdgeInsets.only(bottom: AppTokens.s12),
                        child: tile,
                      )),
                  _HubCard(
                    icon: Icons.phone_in_talk_rounded,
                    iconBg: theme.brightness == Brightness.dark ? c.riskHighBg : c.sos,
                    iconFg: theme.brightness == Brightness.dark ? c.riskHighText : c.onSos,
                    accent: c.sos,
                    title: 'Kerala Emergency Helplines',
                    subtitle: '112 SOS • 1077 District Control • 108 Ambulance',
                    onTap: () => showSosBottomSheet(context),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HubCard extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final Color accent;
  final String title;
  final String subtitle;
  final Widget? badge;
  final VoidCallback onTap;

  const _HubCard({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.accent,
    required this.title,
    required this.subtitle,
    this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ResqCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppTokens.s16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ResqSquircleIcon(
            icon: icon,
            size: 48,
            iconSize: 24,
            backgroundColor: iconBg,
            foregroundColor: iconFg,
          ),
          const SizedBox(width: AppTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr(title), style: theme.textTheme.titleMedium),
                const SizedBox(height: AppTokens.s4),
                Text(context.tr(subtitle), style: theme.textTheme.bodySmall),
                if (badge != null) ...[
                  const SizedBox(height: AppTokens.s8),
                  badge!,
                ],
              ],
            ),
          ),
          const SizedBox(width: AppTokens.s8),
          ResqTrailingArrow(accent: accent),
        ],
      ),
    );
  }
}
