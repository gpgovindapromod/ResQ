import 'package:flutter/material.dart';
import '../../core/auth/rbac.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/incident_sync_service.dart';
import '../../core/services/location_service.dart';
import '../../core/services/sos_service.dart';
import '../../core/theme/app_theme.dart';
import '../../features/dashboard/authority_dashboard_screen.dart';
import '../../features/donations/donations_screen.dart';
import '../../features/help/help_hub_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/map/map_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/report/report_screen.dart';
import '../../features/volunteer/volunteer_screen.dart';
import 'sos_sheet.dart';
import 'status_badges.dart';

/// Persistent shell with IndexedStack, offline banner, and center-docked SOS in the bottom bar (Home | Map | SOS | Help | Profile).
class AppShell extends StatefulWidget {
  final int initialTab;
  final Widget? initialDeepPage;

  const AppShell({
    super.key,
    this.initialTab = 0,
    this.initialDeepPage,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late int _currentIndex;
  late final List<GlobalKey<NavigatorState>> _navKeys;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentIndex = widget.initialTab.clamp(0, 3);
    _navKeys = List.generate(4, (_) => GlobalKey<NavigatorState>());
    LocationService.instance.initOnAppStart();

    if (widget.initialDeepPage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navKeys[_currentIndex].currentState?.push(
              MaterialPageRoute<void>(builder: (_) => widget.initialDeepPage!),
            );
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      LocationService.instance.initOnAppStart();
      SosService.instance.onAppResumed();
      IncidentSyncService.instance.onAppResumed();
    }
  }

  void _selectTab(int index) {
    if (index == _currentIndex) {
      _navKeys[index].currentState?.popUntil((route) => route.isFirst);
    } else {
      setState(() => _currentIndex = index);
    }
  }

  void _openReportInCurrentTab() {
    _navKeys[_currentIndex].currentState?.push(
          MaterialPageRoute<void>(
            builder: (_) => ReportScreen(
              onOpenMap: () => _selectTab(1),
            ),
          ),
        );
  }

  Widget _rolePrimaryScreen(AppStateService state) {
    final subject = state.authorizationSubject;
    if (AuthorizationService.hasPermission(
        subject, AppPermission.viewAuthorityDashboard)) {
      return const AuthorityDashboardScreen(showBackButton: false);
    }
    if (AuthorizationService.hasPermission(
        subject, AppPermission.viewVolunteerHub)) {
      return const VolunteerScreen(showBackButton: false);
    }
    if (subject.effectiveRole == UserRole.donor &&
        AuthorizationService.hasPermission(
            subject, AppPermission.viewDonationsPortal)) {
      return const DonationsScreen(showBackButton: false);
    }
    return HelpHubScreen(onOpenMap: () => _selectTab(1));
  }

  ({IconData icon, IconData active, String label}) _roleDestination(
    AppStateService state,
    AppLocalizations loc,
  ) {
    final subject = state.authorizationSubject;
    if (AuthorizationService.hasPermission(
        subject, AppPermission.viewAuthorityDashboard)) {
      return (
        icon: Icons.admin_panel_settings_outlined,
        active: Icons.admin_panel_settings_rounded,
        label: loc.tr('Command'),
      );
    }
    if (AuthorizationService.hasPermission(
        subject, AppPermission.viewVolunteerHub)) {
      return (
        icon: Icons.volunteer_activism_outlined,
        active: Icons.volunteer_activism_rounded,
        label: loc.tr('Tasks'),
      );
    }
    if (subject.effectiveRole == UserRole.donor &&
        AuthorizationService.hasPermission(
            subject, AppPermission.viewDonationsPortal)) {
      return (
        icon: Icons.favorite_outline_rounded,
        active: Icons.favorite_rounded,
        label: loc.tr('Donate'),
      );
    }
    return (
      icon: Icons.support_rounded,
      active: Icons.support_rounded,
      label: loc.translate('help'),
    );
  }

  Widget _rootForTab(int index) {
    return switch (index) {
      0 => HomeScreen(
          onOpenMap: () => _selectTab(1),
          onOpenReport: _openReportInCurrentTab,
        ),
      1 => MapScreen(onReportHere: _openReportInCurrentTab),
      2 => AnimatedBuilder(
          animation: AppStateService.instance,
          builder: (_, _) => _rolePrimaryScreen(AppStateService.instance),
        ),
      _ => ProfileScreen(onOpenMap: () => _selectTab(1)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final c = context.resqColors;
    final state = AppStateService.instance;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = _navKeys[_currentIndex].currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useRail = constraints.maxWidth >= AppTokens.railBreakpoint;
          final rawStack = IndexedStack(
            index: _currentIndex,
            children: List.generate(4, (i) {
              return Navigator(
                key: _navKeys[i],
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => _rootForTab(i),
                ),
              );
            }),
          );

          return AnimatedBuilder(
            animation: Listenable.merge([state, SosService.instance]),
            child: rawStack,
            builder: (context, cachedStack) {
              final destinations = [
                (icon: Icons.home_outlined, active: Icons.home_rounded, label: loc.translate('home')),
                (icon: Icons.map_outlined, active: Icons.map_rounded, label: loc.translate('map')),
                _roleDestination(state, loc),
                (icon: Icons.person_outline_rounded, active: Icons.person_rounded, label: loc.translate('profile')),
              ];
              final bannerVisible = state.isOffline || state.offlineQueuedCount > 0;
              final tabStack = bannerVisible
                  ? MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      child: cachedStack!,
                    )
                  : cachedStack!;

              final body = Column(
                children: [
                  ConnectivityBanner(
                    isOffline: state.isOffline,
                    queuedCount: state.offlineQueuedCount,
                    onSyncOrGoOnline: () {
                      if (state.isOffline) {
                        state.toggleOffline(false);
                      } else {
                        state.syncOfflineIncidents();
                      }
                    },
                  ),
                  Expanded(
                    child: useRail
                        ? Row(
                            children: [
                              NavigationRail(
                                selectedIndex: _currentIndex,
                                onDestinationSelected: _selectTab,
                                labelType: NavigationRailLabelType.all,
                                leading: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AppTokens.s8),
                                  child: Semantics(
                                    button: true,
                                    label: 'Emergency SOS. Opens SOS confirmation and 112 helplines.',
                                    child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: c.sos,
                                        foregroundColor: c.onSos,
                                      ),
                                      onPressed: () => showSosBottomSheet(context),
                                      icon: const Icon(Icons.emergency_rounded),
                                      label: const Text('SOS'),
                                    ),
                                  ),
                                ),
                                destinations: destinations
                                    .map((d) => NavigationRailDestination(
                                          icon: Icon(d.icon),
                                          selectedIcon: Icon(d.active),
                                          label: Text(d.label),
                                        ))
                                    .toList(),
                              ),
                              const VerticalDivider(width: 1),
                              Expanded(child: tabStack),
                            ],
                          )
                        : tabStack,
                  ),
                ],
              );

              return Scaffold(
                body: body,
                bottomNavigationBar: useRail
                    ? null
                    : _ResqCenterSosBar(
                        currentIndex: _currentIndex,
                        destinations: destinations,
                        onSelectTab: _selectTab,
                        onTapSos: () => showSosBottomSheet(context),
                      ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ResqCenterSosBar extends StatelessWidget {
  final int currentIndex;
  final List<({IconData icon, IconData active, String label})> destinations;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onTapSos;

  const _ResqCenterSosBar({
    required this.currentIndex,
    required this.destinations,
    required this.onSelectTab,
    required this.onTapSos,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;

    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppTokens.s12, AppTokens.s4, AppTokens.s12, AppTokens.s12),
          child: Material(
            color: cs.surface,
            surfaceTintColor: c.transparent,
            shadowColor: cs.shadow,
            elevation: 6,
            shape: RoundedRectangleBorder(
              borderRadius: AppTokens.borderRadiusLg,
              side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.65)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: AppTokens.s8),
              child: Row(
                children: [
                  Expanded(
                    child: _NavTabButton(
                      icon: currentIndex == 0 ? destinations[0].active : destinations[0].icon,
                      label: destinations[0].label,
                      selected: currentIndex == 0,
                      onTap: () => onSelectTab(0),
                    ),
                  ),
                  Expanded(
                    child: _NavTabButton(
                      icon: currentIndex == 1 ? destinations[1].active : destinations[1].icon,
                      label: destinations[1].label,
                      selected: currentIndex == 1,
                      onTap: () => onSelectTab(1),
                    ),
                  ),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Emergency SOS. Opens SOS confirmation and 112 helplines.',
                      child: Material(
                        color: c.sos,
                        elevation: 2,
                        shadowColor: c.sos.withValues(alpha: 0.4),
                        borderRadius: AppTokens.borderRadiusPill,
                        child: InkWell(
                          onTap: onTapSos,
                          borderRadius: AppTokens.borderRadiusPill,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: AppTokens.minTouchTarget),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppTokens.s8,
                                vertical: AppTokens.s8,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.emergency_rounded, color: c.onSos, size: 22),
                                  const SizedBox(height: AppTokens.s4),
                                  Text(
                                    'SOS',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: c.onSos,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _NavTabButton(
                      icon: currentIndex == 2 ? destinations[2].active : destinations[2].icon,
                      label: destinations[2].label,
                      selected: currentIndex == 2,
                      onTap: () => onSelectTab(2),
                    ),
                  ),
                  Expanded(
                    child: _NavTabButton(
                      icon: currentIndex == 3 ? destinations[3].active : destinations[3].icon,
                      label: destinations[3].label,
                      selected: currentIndex == 3,
                      onTap: () => onSelectTab(3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fg = selected ? cs.primary : cs.onSurfaceVariant;

    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppTokens.borderRadiusMd,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppTokens.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTokens.s4, horizontal: AppTokens.s4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: AppTokens.s12, vertical: AppTokens.s4),
                  decoration: BoxDecoration(
                    color: selected ? cs.primaryContainer : cTransparent(context),
                    borderRadius: AppTokens.borderRadiusPill,
                  ),
                  child: Icon(icon, size: 22, color: selected ? cs.onPrimaryContainer : fg),
                ),
                const SizedBox(height: AppTokens.s4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color cTransparent(BuildContext context) => context.resqColors.transparent;
}
