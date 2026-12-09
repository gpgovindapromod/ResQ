import 'package:flutter/material.dart';
import '../../features/alerts/alerts_screen.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/dashboard/authority_dashboard_screen.dart';
import '../../features/donations/donations_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/report/report_screen.dart';
import '../../features/safety/safety_guides_screen.dart';
import '../../features/shelters/shelter_screen.dart';
import '../../features/volunteer/volunteer_screen.dart';
import '../../shared/widgets/app_shell.dart';
import '../models/app_models.dart';
import '../services/app_state_service.dart';

typedef FeatureRouteBuilder = Widget Function(RouteSettings settings, Uri uri);

/// Access policy applied to a route before navigation completes.
enum RouteAccessLevel { public, authenticated, roleRestricted }

/// Metadata & authorization constraints registered for a route path.
@immutable
class RouteGuardPolicy {
  final RouteAccessLevel accessLevel;
  final Set<UserRole> allowedRoles;

  const RouteGuardPolicy({
    this.accessLevel = RouteAccessLevel.public,
    this.allowedRoles = const {},
  });

  bool permits({required bool isAuthenticated, required UserRole role}) {
    return switch (accessLevel) {
      RouteAccessLevel.public => true,
      RouteAccessLevel.authenticated => isAuthenticated,
      RouteAccessLevel.roleRestricted =>
        isAuthenticated && (allowedRoles.isEmpty || allowedRoles.contains(role)),
    };
  }
}

/// Outcome returned when evaluating guards against incoming navigation.
@immutable
class RouteGuardResult {
  final bool allowed;
  final String targetRoute;

  const RouteGuardResult({required this.allowed, required this.targetRoute});
}

/// Centralized, extensible router supporting deep-link URIs, modular feature
/// route registration, authentication checks, and role-based access control.
class AppRouter {
  static const String onboarding = '/onboarding';
  static const String auth = '/auth';
  static const String shell = '/shell';
  static const String home = '/home';
  static const String map = '/map';
  static const String report = '/report';
  static const String help = '/help';
  static const String profile = '/profile';
  static const String shelters = '/shelters';
  static const String alerts = '/alerts';
  static const String volunteer = '/volunteer';
  static const String safety = '/safety';
  static const String donations = '/donations';
  static const String dashboard = '/dashboard';

  static final Map<String, FeatureRouteBuilder> _customFeatureRoutes = {};

  static const Map<String, RouteGuardPolicy> routePolicies = {
    '/': RouteGuardPolicy(),
    onboarding: RouteGuardPolicy(),
    auth: RouteGuardPolicy(),
    shell: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    home: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    map: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    report: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    help: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    profile: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    shelters: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    alerts: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    volunteer: RouteGuardPolicy(
      accessLevel: RouteAccessLevel.roleRestricted,
      allowedRoles: {UserRole.volunteer, UserRole.ngoRelief, UserRole.authority},
    ),
    safety: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    donations: RouteGuardPolicy(accessLevel: RouteAccessLevel.authenticated),
    dashboard: RouteGuardPolicy(
      accessLevel: RouteAccessLevel.roleRestricted,
      allowedRoles: {UserRole.ngoRelief, UserRole.authority},
    ),
  };

  /// Allows feature teams to register modular sub-routes without editing core
  /// router switch blocks.
  static void registerFeatureRoute(String path, FeatureRouteBuilder builder) {
    _customFeatureRoutes[normalizeRoutePath(path)] = builder;
  }

  /// Removes a dynamically registered route (primarily for isolated tests).
  @visibleForTesting
  static void unregisterFeatureRoute(String path) {
    _customFeatureRoutes.remove(normalizeRoutePath(path));
  }

  /// Normalizes incoming route strings or deep-link URIs (`resq://app/map?tab=1` -> `/map`).
  static String normalizeRoutePath(String? rawName) {
    if (rawName == null || rawName.trim().isEmpty) return '/';
    final uri = Uri.tryParse(rawName.trim());
    if (uri == null) return '/';
    var path = uri.path;
    if (path.isEmpty) return '/';
    if (!path.startsWith('/')) path = '/$path';
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return path;
  }

  /// Evaluates authentication and RBAC constraints for [routeName].
  static RouteGuardResult evaluateGuard(
    String? routeName, {
    required bool isAuthenticated,
    required UserRole activeRole,
  }) {
    final normalized = normalizeRoutePath(routeName);
    final policy = routePolicies[normalized];
    if (policy == null || policy.permits(isAuthenticated: isAuthenticated, role: activeRole)) {
      return RouteGuardResult(allowed: true, targetRoute: normalized);
    }
    if (!isAuthenticated) {
      return const RouteGuardResult(allowed: false, targetRoute: auth);
    }
    return const RouteGuardResult(allowed: false, targetRoute: shell);
  }

  static Route<dynamic> generateRoute(
    RouteSettings settings, {
    bool enforceGuards = false,
    bool isAuthenticated = true,
  }) {
    final raw = settings.name ?? '/';
    final uri = Uri.tryParse(raw) ?? Uri(path: '/');
    var routePath = normalizeRoutePath(raw);

    if (enforceGuards) {
      final guard = evaluateGuard(
        routePath,
        isAuthenticated: isAuthenticated,
        activeRole: AppStateService.instance.role,
      );
      if (!guard.allowed) {
        routePath = guard.targetRoute;
      }
    }

    final customBuilder = _customFeatureRoutes[routePath];
    if (customBuilder != null) {
      return _buildPageRoute(customBuilder(settings, uri), settings);
    }

    final tabParam = int.tryParse(uri.queryParameters['tab'] ?? '');
    switch (routePath) {
      case '/':
      case onboarding:
        return _buildPageRoute(const OnboardingScreen(), settings);
      case auth:
        return _buildPageRoute(const AuthScreen(), settings);
      case shell:
        return _buildPageRoute(AppShell(initialTab: tabParam ?? 0), settings);
      case home:
        return _buildPageRoute(const AppShell(initialTab: 0), settings);
      case map:
        return _buildPageRoute(const AppShell(initialTab: 1), settings);
      case report:
        return _buildPageRoute(const AppShell(initialTab: 0, initialDeepPage: ReportScreen()), settings);
      case help:
        return _buildPageRoute(const AppShell(initialTab: 2), settings);
      case profile:
        return _buildPageRoute(const AppShell(initialTab: 3), settings);
      case shelters:
        return _buildPageRoute(const AppShell(initialTab: 2, initialDeepPage: ShelterScreen()), settings);
      case alerts:
        return _buildPageRoute(const AppShell(initialTab: 0, initialDeepPage: AlertsScreen()), settings);
      case volunteer:
        return _buildPageRoute(const AppShell(initialTab: 2, initialDeepPage: VolunteerScreen()), settings);
      case safety:
        return _buildPageRoute(const AppShell(initialTab: 2, initialDeepPage: SafetyGuidesScreen()), settings);
      case donations:
        return _buildPageRoute(const AppShell(initialTab: 2, initialDeepPage: DonationsScreen()), settings);
      case dashboard:
        return _buildPageRoute(const AppShell(initialTab: 2, initialDeepPage: AuthorityDashboardScreen()), settings);
      default:
        return MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: Center(child: Text('No route defined for ${settings.name}')),
          ),
        );
    }
  }

  static PageRouteBuilder<void> _buildPageRoute(Widget page, RouteSettings settings) {
    return PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, animation, _, child) {
        final fade = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(opacity: fade, child: child);
      },
    );
  }
}
