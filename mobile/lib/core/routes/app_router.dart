import 'package:flutter/material.dart';
import '../../features/alerts/alerts_screen.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/dashboard/authority_dashboard_screen.dart';
import '../../features/donations/donations_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/report/report_screen.dart';
import '../../features/safety/safety_guides_screen.dart';
import '../../features/shelters/shelter_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/volunteer/volunteer_screen.dart';
import '../../shared/widgets/app_shell.dart';

class AppRouter {
  static const String splash = '/';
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

  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case splash:
        return MaterialPageRoute<void>(builder: (_) => const SplashScreen());
      case onboarding:
        return _buildPageRoute(const OnboardingScreen(), settings);
      case auth:
        return _buildPageRoute(const AuthScreen(), settings);
      case shell:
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
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0.05, 0), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
      transitionDuration: const Duration(milliseconds: 220),
    );
  }
}
