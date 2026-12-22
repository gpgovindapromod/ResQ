import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/localization/app_localizations.dart';
import 'core/routes/app_router.dart';
import 'core/services/app_state_service.dart';
import 'core/services/auth_service.dart';
import 'core/services/incident_sync_service.dart';
import 'core/services/language_service.dart';
import 'core/services/location_service.dart';
import 'core/services/sos_service.dart';
import 'core/services/supabase_auth_service.dart';
import 'core/services/theme_service.dart';
import 'core/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Cap decoded raster cache on budget devices to prevent OOM & GC pauses.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 * 1024 * 1024;

  // Hydrate persistent state and auth/onboarding flags concurrently before frame 1.
  await Future.wait([
    ThemeService.instance.init(),
    LanguageService.instance.init(),
    AppStateService.instance.init(),
    SupabaseAuthService.instance.init(),
    SosService.instance.init(),
    AuthService.init(),
  ]);
  final authChecks = await Future.wait([
    AuthService.isLoggedIn(),
    AuthService.isGuestMode(),
    AuthService.isOnboardingDone(),
  ]);
  var loggedIn = authChecks[0];
  final isGuest = authChecks[1];
  final onboarded = authChecks[2];

  // Validate and refresh cloud sessions on startup; force re-login if expired/revoked.
  if (loggedIn && !isGuest && SupabaseAuthService.instance.isConfigured) {
    final sessionValid = await SupabaseAuthService.instance
        .restoreAndValidateSession(isOffline: AppStateService.instance.isOffline);
    if (!sessionValid && !AppStateService.instance.isOffline) {
      await AuthService.logout();
      loggedIn = false;
    }
  }

  final initialRoute = loggedIn
      ? AppRouter.shell
      : (onboarded ? AppRouter.auth : AppRouter.onboarding);
  if (loggedIn &&
      !isGuest &&
      SupabaseAuthService.instance.isConfigured &&
      SupabaseAuthService.instance.hasValidSession &&
      !AppStateService.instance.isOffline) {
    unawaited(
      SupabaseAuthService.instance.fetchProfile().then((profile) async {
        if (profile != null) {
          await AppStateService.instance.applyCloudProfile(profile);
        }
        await SosService.instance.onConnectivityRestored();
        await IncidentSyncService.instance.onConnectivityRestored();
      }),
    );
  }
  LocationService.instance.initOnAppStart(promptSettingsIfDisabled: true);

  runApp(MyApp(initialRoute: initialRoute));
}

class MyApp extends StatelessWidget {
  final String initialRoute;

  const MyApp({super.key, this.initialRoute = AppRouter.onboarding});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeService.instance.themeModeNotifier,
      builder: (context, themeMode, child) {
        return ValueListenableBuilder<Locale>(
          valueListenable: LanguageService.instance.localeNotifier,
          builder: (context, locale, child) {
            return MaterialApp(
              title: 'ResQ',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeMode,
              locale: locale,
              supportedLocales: const [
                Locale('en'),
                Locale('ml'),
              ],
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              initialRoute: initialRoute,
              onGenerateRoute: AppRouter.generateRoute,
            );
          },
        );
      },
    );
  }
}
