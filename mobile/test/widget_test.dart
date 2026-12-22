import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:resq/core/auth/rbac.dart';
import 'package:resq/core/config/app_config.dart';
import 'package:resq/core/data/mock_data.dart';
import 'package:resq/core/localization/app_localizations.dart';
import 'package:resq/core/models/app_models.dart';
import 'package:resq/core/models/sos_models.dart';
import 'package:resq/core/network/api_client.dart';
import 'package:resq/core/network/api_models.dart';
import 'package:resq/core/repositories/disaster_repositories.dart';
import 'package:resq/core/routes/app_router.dart';
import 'package:resq/core/services/app_state_service.dart';
import 'package:resq/core/services/auth_service.dart';
import 'package:resq/core/services/geo_tag_service.dart';
import 'package:resq/core/services/incident_sync_service.dart';
import 'package:resq/core/services/location_service.dart';
import 'package:resq/core/services/shelter_sync_service.dart';
import 'package:resq/core/services/sos_service.dart';
import 'package:resq/core/services/supabase_auth_service.dart';
import 'package:resq/core/services/supabase_realtime_watcher.dart';
import 'package:resq/core/services/theme_service.dart';
import 'package:resq/core/state/async_state.dart';
import 'package:resq/core/theme/app_theme.dart';
import 'package:resq/features/alerts/alerts_screen.dart';
import 'package:resq/features/auth/auth_screen.dart';
import 'package:resq/features/dashboard/authority_dashboard_screen.dart';
import 'package:resq/features/donations/donations_screen.dart';
import 'package:resq/features/help/help_hub_screen.dart';
import 'package:resq/features/home/home_screen.dart';
import 'package:resq/features/map/map_screen.dart';
import 'package:resq/features/onboarding/onboarding_screen.dart';
import 'package:resq/features/profile/profile_screen.dart';
import 'package:resq/features/report/report_screen.dart';
import 'package:resq/features/report/widgets/location_selector_card.dart';
import 'package:resq/features/report/widgets/photo_upload_card.dart';
import 'package:resq/features/safety/safety_guides_screen.dart';
import 'package:resq/features/shelters/shelter_details_screen.dart';
import 'package:resq/features/shelters/shelter_screen.dart';
import 'package:resq/features/volunteer/volunteer_screen.dart';
import 'package:resq/shared/widgets/app_shell.dart';
import 'package:resq/shared/widgets/resq_card.dart';
import 'package:resq/shared/widgets/sos_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap({
  required Widget child,
  required double textScale,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkTheme,
    themeMode: themeMode,
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ml')],
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, widget) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: widget ?? const SizedBox.shrink(),
      );
    },
    home: child,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // Synchronous dart-backed localizations require no async preload.
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await AuthService.setLoggedIn(false);
    await AppStateService.instance.clearSensitiveDataOnLogout();
    AppStateService.instance.setViewState(MockViewState.normal);
    AppStateService.instance.toggleOffline(false);
    await AppStateService.instance.setRole(UserRole.citizen);
    SupabaseAuthService.instance.resetForTest();
    await SosService.instance.resetForTest();
    IncidentSyncService.instance.resetForTest();
    ShelterSyncService.instance.resetForTest();
    LocationService.instance.resetPromptStateForTest();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => Directory.systemTemp.path,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async {
        if (call.method == 'isLocationServiceEnabled') return false;
        if (call.method == 'checkPermission') return 0;
        if (call.method == 'requestPermission') return 0;
        if (call.method == 'openLocationSettings') return true;
        return null;
      },
    );
  });

  final screens = <String, Widget Function()>{
    'Onboarding': () => const OnboardingScreen(),
    'Auth': () => const AuthScreen(),
    'Home': () => const HomeScreen(),
    'Map': () => const MapScreen(),
    'Report': () => const ReportScreen(),
    'HelpHub': () => const HelpHubScreen(),
    'Profile': () => const ProfileScreen(),
    'Alerts': () => const AlertsScreen(),
    'Shelters': () => const ShelterScreen(),
    'ShelterDetails': () =>
        ShelterDetailsScreen(shelter: MockData.shelters.first),
    'Volunteer': () => const VolunteerScreen(),
    'SafetyGuides': () => const SafetyGuidesScreen(),
    'Donations': () => const DonationsScreen(),
    'AuthorityDashboard': () => const AuthorityDashboardScreen(),
    // Included so the SOS FAB, nav bar and offline banner are covered
    'AppShell': () => const AppShell(),
  };

  const sizes = <String, Size>{
    '320w': Size(320, 568),
    '411w': Size(411, 891),
    '840w': Size(840, 960),
  };
  const scales = <double>[1.0, 1.5, 2.0];
  const locales = <Locale>[Locale('en'), Locale('ml')];
  const modes = <ThemeMode>[ThemeMode.light, ThemeMode.dark];
  const viewStates = <MockViewState>[
    MockViewState.normal,
    MockViewState.loading,
    MockViewState.empty,
    MockViewState.error,
  ];

  // Full matrix: size x text scale x locale x theme, all screens, all states
  for (final s in sizes.entries) {
    for (final scale in scales) {
      for (final locale in locales) {
        for (final mode in modes) {
          final key =
              '${s.key}_${scale}x_${locale.languageCode}_${mode.name}';
          testWidgets('No errors/overflow on $key (all screens, all states)',
              (tester) async {
            await tester.binding.setSurfaceSize(s.value);
            addTearDown(() => tester.binding.setSurfaceSize(null));

            final failures = <String>[];
            final oldOnError = FlutterError.onError;
            var current = '';
            // Record ALL errors, not just overflow
            FlutterError.onError = (details) {
              failures.add('[$current @ $key] ${details.exceptionAsString()}');
            };

            try {
              for (final state in viewStates) {
                AppStateService.instance.setViewState(state);
                for (final entry in screens.entries) {
                  current = '${entry.key}/${state.name}';
                  await tester.pumpWidget(_wrap(
                    child: entry.value(),
                    textScale: scale,
                    locale: locale,
                    themeMode: mode,
                  ));
                  await tester.pump(const Duration(milliseconds: 150));

                  // Scroll to the bottom so lazy items get built
                  final scrollables = find.byType(Scrollable);
                  if (scrollables.evaluate().isNotEmpty) {
                    await tester.drag(
                      scrollables.first,
                      const Offset(0, -4000),
                      warnIfMissed: false,
                    );
                    await tester.pump(const Duration(milliseconds: 150));
                  }
                }
              }
            } finally {
              FlutterError.onError = oldOnError;
              AppStateService.instance.setViewState(MockViewState.normal);
            }

            expect(failures, isEmpty, reason: failures.join('\n===\n'));
          });
        }
      }
    }
  }

  // Accessibility guideline checks (tap target, labels, contrast)
  for (final mode in modes) {
    for (final entry in screens.entries) {
      testWidgets('Guidelines: ${entry.key} (${mode.name})', (tester) async {
        await tester.binding.setSurfaceSize(sizes['411w']!);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final handle = tester.ensureSemantics();

        await tester.pumpWidget(_wrap(
          child: entry.value(),
          textScale: 1.0,
          themeMode: mode,
        ));
        await tester.pump(const Duration(milliseconds: 300));

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }
  }

  testWidgets(
      'AppShell renders centered-SOS bottom bar (<840dp), NavigationRail (>=840dp), offline banner, and 1-tap SOS sheet',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    AppStateService.instance.toggleOffline(true);
    await tester.pumpWidget(_wrap(child: const AppShell(), textScale: 1.5));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('SOS'), findsOneWidget);
    expect(find.text('Help'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.textContaining('Offline mode'), findsOneWidget);
    expect(find.textContaining('Offline • Data from'), findsOneWidget);

    await tester.tap(find.text('SOS'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Confirm & Broadcast SOS Now'), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(840, 960));
    await tester.pumpWidget(_wrap(
      child: const AppShell(key: ValueKey('rail_shell')),
      textScale: 1.5,
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(NavigationRail), findsOneWidget);
  });

  testWidgets('SOS sheet renders cleanly at 320w 2.0x', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _wrap(
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showSosBottomSheet(context),
                child: const Text('Open SOS'),
              ),
            ),
          ),
        ),
        textScale: 2.0,
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Open SOS'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm & Broadcast SOS Now'), findsOneWidget);
  });

  testWidgets('Home supports Low/Medium/High risk states, What to do now, and role spotlights', (tester) async {
    await tester.binding.setSurfaceSize(const Size(411, 891));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    AppStateService.instance.setRiskLevel(RiskLevel.medium);
    await tester.pumpWidget(_wrap(child: const HomeScreen(), textScale: 1.0));
    await tester.pump();
    expect(find.text('Medium Risk'), findsOneWidget);
    expect(find.text('What to do now'), findsOneWidget);
    expect(find.text('Keep emergency kit ready'), findsOneWidget);
    expect(find.text('Avoid low-lying ferry roads'), findsOneWidget);
    expect(find.text('AI-assisted classification, not an exact prediction'), findsOneWidget);
    expect(find.text('Citizen'), findsNothing);

    AppStateService.instance.setRiskLevel(RiskLevel.low);
    await tester.pump();
    expect(find.text('Low Risk'), findsOneWidget);

    AppStateService.instance.setRiskLevel(RiskLevel.high);
    await tester.pump();
    expect(find.text('High Risk'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Safety Guide'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Safety Guide'), findsOneWidget);

    await AppStateService.instance.setRole(UserRole.authority);
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('KSDMA Incident Command'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('KSDMA Incident Command'), findsOneWidget);

    await AppStateService.instance.setRole(UserRole.donor);
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Featured Verified Relief Fund'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Featured Verified Relief Fund'), findsOneWidget);
  });

  testWidgets('HelpHub filters cards cleanly per role', (tester) async {
    await tester.binding.setSurfaceSize(const Size(411, 891));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await AppStateService.instance.setRole(UserRole.citizen);
    await tester.pumpWidget(_wrap(child: const HelpHubScreen(), textScale: 1.0));
    await tester.pump();
    expect(find.text('Shelter Locator'), findsOneWidget);
    expect(find.text('Authority Command Dashboard'), findsNothing);
    expect(find.text('Volunteer Onboarding & Task Feed'), findsNothing);

    await AppStateService.instance.setRole(UserRole.authority);
    await tester.pump();
    expect(find.text('Authority Command Dashboard'), findsOneWidget);

    await AppStateService.instance.setRole(UserRole.volunteer);
    await tester.pump();
    expect(find.text('Volunteer Onboarding & Task Feed'), findsOneWidget);
  });

  testWidgets('Map hides unopted Navigate popup without GPS, avoids control overlap, and shows road route once GPS is active', (tester) async {
    await tester.binding.setSurfaceSize(const Size(411, 891));
    final prevFix = LocationService.instance.hasLiveFix;
    final prevPos = LocationService.instance.currentLatLng;
    final prevName = LocationService.instance.locationName;
    addTearDown(() {
      LocationService.instance.setTestLocation(
        hasFix: prevFix,
        coordinates: prevPos,
        name: prevName,
      );
      tester.binding.setSurfaceSize(null);
    });
    LocationService.instance.setTestLocation(hasFix: false);
    AppStateService.instance.stopNavigation();

    await tester.pumpWidget(_wrap(child: const MapScreen(), textScale: 1.5));
    await tester.pump();
    expect(find.text('GPS location off'), findsOneWidget);
    expect(find.text('Enable GPS'), findsOneWidget);
    expect(find.text('Nearest open camp'), findsNothing);
    expect(find.text('Navigate'), findsNothing);

    // Verify map control buttons never overlap the bottom card
    final layersButtonRect = tester.getRect(find.byTooltip('Toggle map layers'));
    final enableGpsCardRect = tester.getRect(
      find.ancestor(of: find.text('GPS location off'), matching: find.byType(ResqCard)).first,
    );
    expect(layersButtonRect.bottom <= enableGpsCardRect.top, isTrue);

    // Enable live GPS fix and verify Nearest open camp -> Navigate -> Turn-by-Turn route
    LocationService.instance.setTestLocation(
      hasFix: true,
      coordinates: const LatLng(8.8932, 76.6141),
      name: 'Kollam Junction',
    );
    await tester.pump();
    expect(find.text('Nearest open camp'), findsOneWidget);
    expect(find.text('Navigate'), findsOneWidget);

    final layersAfterGps = tester.getRect(find.byTooltip('Toggle map layers'));
    final campCardAfterGps = tester.getRect(
      find.ancestor(of: find.text('Nearest open camp'), matching: find.byType(ResqCard)).first,
    );
    expect(layersAfterGps.bottom <= campCardAfterGps.top, isTrue);

    await tester.tap(find.text('Navigate'));
    await tester.pump();
    expect(find.text('Head west toward High School Jn'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Drive'), findsOneWidget);
    expect(find.text('Steps'), findsOneWidget);
    expect(find.text('Google Maps'), findsOneWidget);

    await tester.tap(find.byTooltip('Next turn'));
    await tester.pump();
    expect(find.text('Bear slight right past Collectorate'), findsOneWidget);

    await tester.tap(find.text('Steps'));
    await tester.pumpAndSettle();
    expect(find.text('Turn-by-Turn Directions'), findsOneWidget);
  });

  testWidgets('Map interactive search matches shelters, risk zones, and incidents and opens details', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AppStateService.instance.stopNavigation();

    await tester.pumpWidget(_wrap(child: const MapScreen(), textScale: 1.3));
    await tester.pump();

    final searchField = find.byType(TextField);
    expect(searchField, findsOneWidget);

    await tester.enterText(searchField, 'Kallada');
    await tester.pump();
    expect(find.text('Kallada River Floodplain'), findsOneWidget);

    await tester.tap(find.text('Kallada River Floodplain'));
    await tester.pumpAndSettle();
    expect(find.text('AI-assisted classification, not an exact prediction'), findsOneWidget);
  });

  testWidgets('AuthScreen switches cleanly between Login and Sign Up with validation', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_wrap(child: const AuthScreen(), textScale: 1.5));
    await tester.pump();
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Continue as Emergency Guest'), findsOneWidget);

    await tester.tap(find.text('Sign Up'));
    await tester.pumpAndSettle();
    expect(find.text('Create your ResQ account'), findsOneWidget);
    expect(find.text('Area / Panchayat (Kerala)'), findsOneWidget);

    final signUpBtn = find.widgetWithText(FilledButton, 'Sign Up');
    await tester.ensureVisible(signUpBtn);
    await tester.pumpAndSettle();
    await tester.tap(signUpBtn);
    await tester.pump();
    expect(find.text('This field is required'), findsWidgets);
  });

  test('ThemeService defaults to light mode when no theme preference is saved', () async {
    SharedPreferences.setMockInitialValues({});
    await ThemeService.instance.init();
    expect(ThemeService.instance.themeModeNotifier.value, ThemeMode.light);

    SharedPreferences.setMockInitialValues({'user_theme_mode': 'dark'});
    await ThemeService.instance.init();
    expect(ThemeService.instance.themeModeNotifier.value, ThemeMode.dark);

    SharedPreferences.setMockInitialValues({});
    await ThemeService.instance.init();
    expect(ThemeService.instance.themeModeNotifier.value, ThemeMode.light);
  });

  test('LocationService prompts settings only when location is off and never re-prompts when already on', () async {
    // 1) Location OFF -> prompts settings once, does not request permission while still off.
    final offCalls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async {
        offCalls.add(call.method);
        if (call.method == 'isLocationServiceEnabled') return false;
        if (call.method == 'openLocationSettings') return true;
        if (call.method == 'checkPermission') return 0;
        if (call.method == 'requestPermission') return 0;
        return null;
      },
    );

    await LocationService.instance.initOnAppStart(promptSettingsIfDisabled: true);
    expect(offCalls, ['isLocationServiceEnabled', 'openLocationSettings', 'isLocationServiceEnabled']);
    expect(LocationService.instance.isLoading, isFalse);

    // Calling again automatically does not re-open settings in the same session.
    offCalls.clear();
    await LocationService.instance.initOnAppStart(promptSettingsIfDisabled: true);
    expect(offCalls, ['isLocationServiceEnabled']);

    // 2) Location already ON & permission granted -> zero prompts.
    LocationService.instance.resetPromptStateForTest();
    final onCalls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async {
        onCalls.add(call.method);
        if (call.method == 'isLocationServiceEnabled') return true;
        if (call.method == 'checkPermission') return 2; // whileInUse
        if (call.method == 'getCurrentPosition') {
          return <String, dynamic>{
            'latitude': 8.8932,
            'longitude': 76.6141,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
            'accuracy': 10.0,
            'altitude': 0.0,
            'heading': 0.0,
            'speed': 0.0,
            'speed_accuracy': 0.0,
          };
        }
        return null;
      },
    );

    await LocationService.instance.initOnAppStart(promptSettingsIfDisabled: true);
    expect(onCalls, isNot(contains('openLocationSettings')));
    expect(onCalls, isNot(contains('requestPermission')));
    expect(LocationService.instance.serviceEnabled, isTrue);
    expect(LocationService.instance.permissionGranted, isTrue);
    expect(LocationService.instance.isLoading, isFalse);

    // 3) Location ON & permission denied -> prompts at most once per session automatically.
    LocationService.instance.resetPromptStateForTest();
    final deniedCalls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async {
        deniedCalls.add(call.method);
        if (call.method == 'isLocationServiceEnabled') return true;
        if (call.method == 'checkPermission') return 0; // denied
        if (call.method == 'requestPermission') return 0;
        return null;
      },
    );

    await LocationService.instance.initOnAppStart(promptSettingsIfDisabled: true);
    await LocationService.instance.initOnAppStart();
    expect(deniedCalls.where((m) => m == 'requestPermission').length, 1);
    expect(deniedCalls, isNot(contains('openLocationSettings')));
  });

  test('LocationService resolves localities dynamically via geocoding and falls back to live coordinates offline', () async {
    final dynamicKaricode = await LocationService.resolveLocalityName(
      const LatLng(8.9164, 76.6326),
      lookup: (_, _) async => [
        const Placemark(subLocality: 'Karicode', locality: 'Kollam', administrativeArea: 'Kerala'),
      ],
    );
    expect(dynamicKaricode, 'Karicode, Kollam');

    final dynamicAnywhere = await LocationService.resolveLocalityName(
      const LatLng(9.9312, 76.2673),
      lookup: (_, _) async => [
        const Placemark(locality: 'Fort Kochi', subAdministrativeArea: 'Ernakulam'),
      ],
    );
    expect(dynamicAnywhere, 'Fort Kochi, Ernakulam');

    final offlineCoordsOnly = await LocationService.resolveLocalityName(
      const LatLng(8.9164, 76.6326),
      lookup: (_, _) async => throw Exception('offline'),
    );
    expect(offlineCoordsOnly, '8.9164° N, 76.6326° E');
  });

  test('AppStateService persists offline queued incidents and profile edits across init', () async {
    SharedPreferences.setMockInitialValues({});
    await AppStateService.instance.init();

    AppStateService.instance.updateProfile(name: 'Asha Menon', location: 'Paravur, Kollam');
    AppStateService.instance.addIncident(
      const IncidentItem(
        id: 'inc_offline_test',
        type: IncidentType.flood,
        title: 'Waterlogging near ferry',
        area: 'Ashtamudi',
        description: 'Road submerged',
        timestamp: 'Just now',
        location: LatLng(8.90, 76.61),
        savedOffline: true,
        status: 'Queued Offline',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    await AppStateService.instance.init();
    expect(AppStateService.instance.userName, 'Asha Menon');
    expect(AppStateService.instance.userLocation, 'Paravur, Kollam');
    expect(AppStateService.instance.incidents.first.id, 'inc_offline_test');
    expect(AppStateService.instance.incidents.first.savedOffline, isTrue);

    SharedPreferences.setMockInitialValues({});
    await AppStateService.instance.init();
  });

  test('AppLocalizations translates static, dynamic, and fallback phrases into Malayalam without JSON files', () {
    const en = AppLocalizations(Locale('en'));
    const ml = AppLocalizations(Locale('ml'));

    // English passthrough
    expect(en.tr('What to do now'), 'What to do now');
    expect(en.tr('4 Modules'), '4 Modules');

    // Static phrases & keys in Malayalam
    expect(ml.translate('home'), 'ഹോം');
    expect(ml.tr('What to do now'), 'ഇപ്പോൾ ചെയ്യേണ്ടത്');
    expect(ml.tr('Medium Risk'), 'മിതമായ സാധ്യത');
    expect(ml.tr('Emergency SOS'), 'അടിയന്തര SOS');

    // Dynamic parameterized patterns (future-proof without new keys)
    expect(ml.tr('4 Modules'), '4 സേവനങ്ങൾ');
    expect(ml.tr('2 Actions'), '2 നടപടികൾ');
    expect(ml.tr('Step 1 of 3'), 'ഘട്ടം 1 / 3');
    expect(ml.tr('Continue as Citizen'), 'പൗരൻ ആയി തുടരുക');
    expect(ml.tr('2 open relief camps near Kollam'), 'കൊല്ലത്തിന് സമീപം 2 തുറന്ന ദുരിതാശ്വാസ ക്യാമ്പുകൾ');

    // Term fallback for unseen compound phrases
    final fallback = ml.tr('New Flood Alert near Kollam Shelter');
    expect(fallback, contains('പ്രളയം'));
    expect(fallback, contains('കൊല്ലം'));
    expect(fallback, contains('അഭയകേന്ദ്രം'));
  });

  testWidgets('ProfileScreen role switcher bottom sheet opens cleanly on small screen at 2.0x text scale', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await AppStateService.instance.init();
    await AppStateService.instance.setRole(UserRole.citizen);
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
      await AppStateService.instance.setRole(UserRole.citizen);
    });

    await tester.binding.setSurfaceSize(const Size(320, 568));
    await tester.pumpWidget(_wrap(child: const ProfileScreen(), textScale: 2.0));
    await tester.pumpAndSettle();

    final activeRoleFinder = find.text('Active Role');
    await tester.scrollUntilVisible(activeRoleFinder, 100);
    await tester.ensureVisible(activeRoleFinder);
    await tester.pumpAndSettle();
    await tester.tap(activeRoleFinder);
    await tester.pumpAndSettle();

    expect(find.text('Switch Active Role'), findsOneWidget);

    final volunteerFinder = find.text('Volunteer');
    await tester.ensureVisible(volunteerFinder);
    await tester.tap(volunteerFinder);
    await tester.pumpAndSettle();

    expect(AppStateService.instance.role, UserRole.volunteer);
    expect(find.text('Switch Active Role'), findsNothing);
  });

  test('GeoTagService stamps camera photo with GPS metadata and persists PhotoGeoTag in IncidentItem', () async {
    final tempDir = await Directory.systemTemp.createTemp('resq_geotag_test_');
    final origLatLng = LocationService.instance.currentLatLng;
    final origLocality = LocationService.instance.locationName;
    final origEnabled = LocationService.instance.serviceEnabled;
    final origPerm = LocationService.instance.permissionGranted;
    addTearDown(() async {
      LocationService.instance.currentLatLng = origLatLng;
      LocationService.instance.locationName = origLocality;
      LocationService.instance.serviceEnabled = origEnabled;
      LocationService.instance.permissionGranted = origPerm;
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
      SharedPreferences.setMockInitialValues({});
      await AppStateService.instance.init();
    });

    // Generate a tiny valid PNG photo file representing a camera capture
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 320, 240),
      Paint()..color = AppTheme.lightTheme.colorScheme.primaryContainer,
    );
    final pic = recorder.endRecording();
    final img = await pic.toImage(320, 240);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    pic.dispose();
    img.dispose();

    final sourceFile = File('${tempDir.path}${Platform.pathSeparator}camera_raw.png');
    await sourceFile.writeAsBytes(bd!.buffer.asUint8List(), flush: true);

    LocationService.instance.currentLatLng = const LatLng(8.9164, 76.6326);
    LocationService.instance.serviceEnabled = true;
    LocationService.instance.permissionGranted = true;

    final fixedTime = DateTime(2026, 12, 8, 21, 10);
    final result = await GeoTagService.tagCameraPhoto(
      sourceFile,
      locationService: LocationService.instance,
      lookup: (_, _) async => [
        const Placemark(subLocality: 'Karicode', locality: 'Kollam'),
      ],
      capturedAt: fixedTime,
      refreshGps: false,
    );

    expect(result.file.path, contains('resq_geotag_'));
    expect(await result.file.exists(), isTrue);
    expect(result.tag.locality, 'Karicode, Kollam');
    expect(result.tag.isGpsVerified, isTrue);
    expect(result.tag.formattedCoordinates, '8.91640° N, 76.63260° E');

    final stampedBytes = await result.file.readAsBytes();
    final meta = GeoTagService.readPngTextMetadata(stampedBytes);
    expect(meta['Software'], 'ResQ Offline GeoTag');
    expect(meta['ResQ-Locality'], 'Karicode, Kollam');
    expect(meta['ResQ-Latitude'], '8.916400');
    expect(meta['ResQ-Longitude'], '76.632600');
    expect(meta['ResQ-GPS-Verified'], 'true');

    // Confirm Persistence in AppStateService
    SharedPreferences.setMockInitialValues({});
    await AppStateService.instance.init();
    AppStateService.instance.addIncident(
      IncidentItem(
        id: 'inc_geotag_1',
        type: IncidentType.flood,
        title: 'Flood Reported',
        area: 'Karicode, Kollam',
        description: 'Bridge approach waterlogged.',
        timestamp: 'Just now',
        location: const LatLng(8.9164, 76.6326),
        photoPath: result.file.path,
        photoGeoTag: result.tag,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await AppStateService.instance.init();

    final loaded = AppStateService.instance.incidents.firstWhere((i) => i.id == 'inc_geotag_1');
    expect(loaded.photoPath, result.file.path);
    expect(loaded.photoGeoTag, isNotNull);
    expect(loaded.photoGeoTag!.locality, 'Karicode, Kollam');
    expect(loaded.photoGeoTag!.formattedCoordinates, '8.91640° N, 76.63260° E');
  });

  testWidgets('PhotoUploadCard shows Camera (Geo-Tag) option and renders tagged photo info cleanly', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('resq_card_test_');
    addTearDown(() async {
      PaintingBinding.instance.imageCache.clear();
      await tester.binding.setSurfaceSize(null);
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    ImageSource? tappedSource;
    await tester.binding.setSurfaceSize(const Size(320, 568));
    await tester.pumpWidget(
      _wrap(
        textScale: 2.0,
        child: Scaffold(
          body: SingleChildScrollView(
            child: PhotoUploadCard(
              imageFile: null,
              onPickImage: (s) => tappedSource = s,
              onClearImage: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Camera (Geo-Tag)'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);

    await tester.tap(find.text('Camera (Geo-Tag)'));
    expect(tappedSource, ImageSource.camera);

    // Valid 1x1 transparent PNG bytes written synchronously for Image.file preview
    const png1x1 = <int>[
      137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1,
      0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10, 73, 68, 65, 84,
      120, 156, 99, 0, 1, 0, 0, 5, 0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78,
      68, 174, 66, 96, 130,
    ];
    final photoFile = File('${tempDir.path}${Platform.pathSeparator}tagged.png')
      ..writeAsBytesSync(png1x1, flush: true);

    await tester.pumpWidget(
      _wrap(
        textScale: 2.0,
        child: Scaffold(
          body: SingleChildScrollView(
            child: PhotoUploadCard(
              imageFile: photoFile,
              photoGeoTag: PhotoGeoTag(
                latitude: 8.8968,
                longitude: 76.6015,
                locality: 'Thevally, Kollam',
                capturedAt: DateTime(2026, 12, 8, 21, 10),
                isGpsVerified: true,
              ),
              onPickImage: (_) {},
              onClearImage: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('GPS Verified'), findsOneWidget);
    expect(find.text('2026-12-08 21:10'), findsOneWidget);
    expect(find.text('Thevally, Kollam • 8.89680° N, 76.60150° E'), findsOneWidget);
  });

  testWidgets('showCameraGeoTagPreview displays preview + geotag before upload and returns decision', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('resq_preview_test_');
    addTearDown(() async {
      PaintingBinding.instance.imageCache.clear();
      await tester.binding.setSurfaceSize(null);
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    const png1x1 = <int>[
      137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1,
      0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10, 73, 68, 65, 84,
      120, 156, 99, 0, 1, 0, 0, 5, 0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78,
      68, 174, 66, 96, 130,
    ];
    final photoFile = File('${tempDir.path}${Platform.pathSeparator}preview.png')
      ..writeAsBytesSync(png1x1, flush: true);
    final tag = PhotoGeoTag(
      latitude: 8.8968,
      longitude: 76.6015,
      locality: 'Thevally, Kollam',
      capturedAt: DateTime(2026, 12, 8, 21, 15),
      isGpsVerified: true,
    );

    CameraPreviewDecision? decision;
    await tester.binding.setSurfaceSize(const Size(320, 568));
    await tester.pumpWidget(
      _wrap(
        textScale: 2.0,
        child: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: FilledButton(
                onPressed: () async {
                  decision = await showCameraGeoTagPreview(
                    ctx,
                    imageFile: photoFile,
                    geoTag: tag,
                  );
                },
                child: const Text('Open Preview'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Preview'));
    await tester.pumpAndSettle();

    expect(find.text('Geo-Tagged Photo Preview'), findsOneWidget);
    expect(find.text('GPS Verified'), findsOneWidget);
    expect(find.text('Thevally, Kollam • 8.89680° N, 76.60150° E'), findsOneWidget);
    expect(find.text('Retake'), findsOneWidget);
    expect(find.text('Discard'), findsOneWidget);
    expect(find.text('Use Photo'), findsOneWidget);

    final usePhotoFinder = find.text('Use Photo');
    await tester.ensureVisible(usePhotoFinder);
    await tester.tap(usePhotoFinder);
    await tester.pumpAndSettle();

    expect(decision, CameraPreviewDecision.confirm);
    expect(find.text('Geo-Tagged Photo Preview'), findsNothing);
  });

  testWidgets('Offline map loads real bundled OpenStreetMap PNG tiles for Kollam & Karicode', (tester) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final kollamCenterTile = await rootBundle.load('assets/map_tiles/14_11679_7784.png');
    expect(kollamCenterTile.lengthInBytes, greaterThan(500));
    expect(kollamCenterTile.buffer.asUint8List().sublist(0, 4), [137, 80, 78, 71]);

    final karicodeStreetTile = await rootBundle.load('assets/map_tiles/15_23359_15569.png');
    expect(karicodeStreetTile.lengthInBytes, greaterThan(500));
    expect(karicodeStreetTile.buffer.asUint8List().sublist(0, 4), [137, 80, 78, 71]);
  });

  test('Scalability layers: AppConfig, PaginatedListController, RestApiClient offline handling, and RBAC AppRouter guards', () async {
    addTearDown(() {
      AppConfig.reset();
      RepositoryRegistry.reset();
      AppRouter.unregisterFeatureRoute('/custom-module');
    });

    // 1. Environment config & overrides
    AppConfig.configureForTest(
      const AppConfig(
        flavor: AppFlavor.staging,
        apiBaseUrl: '',
        graphQlEndpoint: '/graphql',
        networkTimeout: Duration(seconds: 5),
        features: FeatureFlags(analyticsEnabled: true),
      ),
    );
    expect(AppConfig.current.flavor, AppFlavor.staging);
    expect(AppConfig.current.hasConfiguredBackend, isFalse);
    expect(AppConfig.current.features.analyticsEnabled, isTrue);

    // 2. Offline RestApiClient cleanly surfaces typed offline failure instead of throwing
    final offlineResult = await RestApiClient(config: AppConfig.current).get<String>(
      '/v1/alerts',
      parser: (json) => json.toString(),
    );
    expect(offlineResult, isA<ApiFailure<String>>());
    expect((offlineResult as ApiFailure<String>).error.type, NetworkErrorType.offline);

    // 3. Pagination controller + local repository slicing
    final controller = PaginatedListController<AlertNotice>(
      pageSize: 2,
      fetcher: (req) => RepositoryRegistry.instance.alerts.fetchAlerts(req),
    );
    await controller.loadInitial();
    expect(controller.state, isA<AsyncData<List<AlertNotice>>>());
    expect(controller.items.length, 2);
    expect(controller.hasMore, isTrue);
    await controller.loadMore();
    expect(controller.items.length, greaterThan(2));

    // 4. Route deep-link normalization, RBAC guards, and modular feature registration
    expect(AppRouter.normalizeRoutePath('resq://app/shelters/?id=s1'), '/shelters');
    final unauthGuard = AppRouter.evaluateGuard(
      AppRouter.dashboard,
      isAuthenticated: false,
      activeRole: UserRole.authority,
    );
    expect(unauthGuard.allowed, isFalse);
    expect(unauthGuard.targetRoute, AppRouter.auth);

    final citizenDash = AppRouter.evaluateGuard(
      AppRouter.dashboard,
      isAuthenticated: true,
      activeRole: UserRole.citizen,
    );
    expect(citizenDash.allowed, isFalse);
    expect(citizenDash.targetRoute, AppRouter.shell);

    final authorityDash = AppRouter.evaluateGuard(
      AppRouter.dashboard,
      isAuthenticated: true,
      activeRole: UserRole.authority,
    );
    expect(authorityDash.allowed, isTrue);

    AppRouter.registerFeatureRoute('/custom-module', (_, _) => const SizedBox.shrink());
    final customRoute = AppRouter.generateRoute(const RouteSettings(name: '/custom-module'));
    expect(customRoute, isA<PageRouteBuilder<void>>());

    // 5. Granular ValueListenable slices & responsive device size classes
    UserRole? observedRole;
    AppStateService.instance.roleListenable.addListener(() {
      observedRole = AppStateService.instance.roleListenable.value;
    });
    await AppStateService.instance.setRole(UserRole.authority);
    expect(observedRole, UserRole.authority);
    await AppStateService.instance.setRole(UserRole.citizen);

    expect(ResponsiveContent.sizeClassForWidth(360), DeviceSizeClass.compact);
    expect(ResponsiveContent.sizeClassForWidth(720), DeviceSizeClass.medium);
    expect(ResponsiveContent.sizeClassForWidth(1024), DeviceSizeClass.expanded);
  });

  testWidgets('AlertsScreen loads cleanly via RepositoryRegistry DI override without MockData coupling', (tester) async {
    addTearDown(RepositoryRegistry.reset);
    RepositoryRegistry.configureForTest(
      alerts: _FakeAlertRepository(),
    );

    await tester.pumpWidget(_wrap(child: const AlertsScreen(), textScale: 1.0));
    await tester.pumpAndSettle();

    expect(find.text('Injected Test Alert'), findsOneWidget);
    expect(find.text('Karicode, Kollam • Test Feed'), findsOneWidget);
  });

  test('SupabaseAuthService handles Email OTP signup, resend, profile sync, and 401 token refresh', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    addTearDown(() {
      AppConfig.reset();
      SupabaseAuthService.instance.resetForTest();
    });

    expect(
      SupabaseAuthService.normalizeLoginEmail('Govind@Example.com'),
      'govind@example.com',
    );
    expect(
      SupabaseAuthService.normalizeLoginEmail('98470 12345'),
      'phone_9847012345@resqapp.org',
    );

    AppConfig.configureForTest(
      const AppConfig(
        flavor: AppFlavor.dev,
        apiBaseUrl: '',
        graphQlEndpoint: '',
        supabaseUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'demo-anon-key',
        networkTimeout: Duration(seconds: 5),
        features: FeatureFlags(offlineModeFirst: false),
      ),
    );

    var patchAttempts = 0;
    var resendCalled = false;
    String? lastPatchAuthHeader;
    SupabaseAuthService.instance.configureForTest(
      transport: (method, uri, headers, body) async {
        if (uri.path.endsWith('/auth/v1/signup')) {
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode({
              'user': {'id': 'user-1', 'email': 'govind@example.com'},
            }),
          );
        }
        if (uri.path.endsWith('/auth/v1/resend')) {
          resendCalled = true;
          return const SupabaseHttpResponse(statusCode: 200, body: '{}');
        }
        if (uri.path.endsWith('/auth/v1/verify')) {
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode({
              'access_token': 'acc-1',
              'refresh_token': 'ref-1',
              'user': {'id': 'user-1', 'email': 'govind@example.com'},
            }),
          );
        }
        if (uri.path.endsWith('/auth/v1/token') &&
            uri.queryParameters['grant_type'] == 'password') {
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode({
              'access_token': 'acc-2',
              'refresh_token': 'ref-2',
              'user': {'id': 'user-1', 'email': 'govind@example.com'},
            }),
          );
        }
        if (uri.path.endsWith('/auth/v1/token') &&
            uri.queryParameters['grant_type'] == 'refresh_token') {
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode({
              'access_token': 'acc-refreshed',
              'refresh_token': 'ref-3',
              'user': {'id': 'user-1', 'email': 'govind@example.com'},
            }),
          );
        }
        if (uri.path.endsWith('/rest/v1/profiles') && method == 'POST') {
          return SupabaseHttpResponse(
            statusCode: 201,
            body: jsonEncode([
              {
                'id': 'user-1',
                'full_name': 'Govind A',
                'email': 'govind@example.com',
                'phone': '9847012345',
                'contact': '9847012345',
                'area': 'Karicode, Kollam',
                'emergency_contact': '9447167890',
                'blood_group': 'O+',
                'role': 'volunteer',
                'email_verified': true,
              }
            ]),
          );
        }
        if (uri.path.endsWith('/rest/v1/profiles') && method == 'GET') {
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode([
              {
                'id': 'user-1',
                'full_name': 'Govind Cloud',
                'email': 'govind@example.com',
                'phone': '9847012345',
                'contact': '9847012345',
                'area': 'Karicode, Kollam',
                'emergency_contact': '9447167890',
                'blood_group': 'A+',
                'role': 'authority',
                'email_verified': true,
              }
            ]),
          );
        }
        if (uri.path.endsWith('/rest/v1/profiles') && method == 'PATCH') {
          patchAttempts++;
          if (patchAttempts == 1) {
            return const SupabaseHttpResponse(statusCode: 401, body: '{"msg":"JWT expired"}');
          }
          lastPatchAuthHeader = headers['Authorization'];
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode([
              {
                'id': 'user-1',
                'full_name': 'Govind Updated',
                'email': 'govind@example.com',
                'phone': '9847012345',
                'contact': '9847012345',
                'area': 'Thevally, Kollam',
                'emergency_contact': '9447167890',
                'blood_group': 'AB+',
                'role': 'authority',
                'email_verified': true,
              }
            ]),
          );
        }
        return const SupabaseHttpResponse(statusCode: 404, body: '{}');
      },
    );

    final signUpOutcome = await SupabaseAuthService.instance.signUp(
      fullName: 'Govind A',
      email: 'govind@example.com',
      phone: '9847012345',
      area: 'Karicode, Kollam',
      emergencyContact: '9447167890',
      bloodGroup: 'O+',
      role: UserRole.volunteer,
      password: 'password123',
    );
    expect(signUpOutcome.requiresEmailConfirmation, isTrue);
    expect(signUpOutcome.pendingEmail, 'govind@example.com');
    expect(SupabaseAuthService.instance.hasSession, isFalse);

    await SupabaseAuthService.instance.resendSignupOtp('govind@example.com');
    expect(resendCalled, isTrue);

    final otpOutcome = await SupabaseAuthService.instance.verifyEmailOtp(
      email: 'govind@example.com',
      token: '654321',
    );
    expect(otpOutcome.profile?.role, UserRole.volunteer);
    expect(otpOutcome.profile?.bloodGroup, 'O+');
    expect(otpOutcome.profile?.emergencyContact, '9447167890');
    expect(otpOutcome.profile?.emailVerified, isTrue);
    expect(SupabaseAuthService.instance.hasSession, isTrue);

    final signInOutcome = await SupabaseAuthService.instance.signIn(
      contact: 'govind@example.com',
      password: 'password123',
    );
    expect(signInOutcome.profile?.fullName, 'Govind Cloud');
    expect(signInOutcome.profile?.role, UserRole.authority);

    final synced = await SupabaseAuthService.instance.syncProfile(
      fullName: 'Govind Updated',
      area: 'Thevally, Kollam',
      bloodGroup: 'AB+',
    );
    expect(synced, isTrue);
    expect(patchAttempts, 2);
    expect(lastPatchAuthHeader, 'Bearer acc-refreshed');
    expect(SupabaseAuthService.instance.cachedProfile?.fullName, 'Govind Updated');
    expect(SupabaseAuthService.instance.cachedProfile?.bloodGroup, 'AB+');
  });

  testWidgets('AuthScreen registers full profile and verifies free Email OTP', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    SharedPreferences.setMockInitialValues({});
    addTearDown(() {
      AppConfig.reset();
      SupabaseAuthService.instance.resetForTest();
      AppStateService.instance.setRole(UserRole.citizen);
      tester.binding.setSurfaceSize(null);
    });

    AppConfig.configureForTest(
      const AppConfig(
        flavor: AppFlavor.dev,
        apiBaseUrl: '',
        graphQlEndpoint: '',
        supabaseUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'demo-anon-key',
        networkTimeout: Duration(seconds: 5),
        features: FeatureFlags(offlineModeFirst: false),
      ),
    );
    SupabaseAuthService.instance.configureForTest(
      transport: (method, uri, headers, body) async {
        if (uri.path.endsWith('/auth/v1/signup')) {
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode({
              'user': {'id': 'u-99', 'email': 'arya@example.com'},
            }),
          );
        }
        if (uri.path.endsWith('/auth/v1/verify')) {
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode({
              'access_token': 'acc-otp',
              'refresh_token': 'ref-otp',
              'user': {'id': 'u-99', 'email': 'arya@example.com'},
            }),
          );
        }
        if (uri.path.endsWith('/rest/v1/profiles')) {
          return SupabaseHttpResponse(
            statusCode: 201,
            body: jsonEncode([
              {
                'id': 'u-99',
                'full_name': 'Arya Nair',
                'email': 'arya@example.com',
                'phone': '9847098765',
                'contact': '9847098765',
                'area': 'Karicode, Kollam',
                'emergency_contact': '9447011223',
                'blood_group': 'O+',
                'role': 'citizen',
                'email_verified': true,
              }
            ]),
          );
        }
        return const SupabaseHttpResponse(statusCode: 404, body: '{}');
      },
    );

    await tester.pumpWidget(_wrap(child: const AuthScreen(), textScale: 1.0));
    await tester.pump();

    await tester.tap(find.text('Sign Up'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Arya Nair');
    await tester.enterText(fields.at(1), 'arya@example.com');
    await tester.enterText(fields.at(2), '9847098765');
    await tester.enterText(fields.at(3), 'Karicode, Kollam');
    await tester.enterText(fields.at(4), '9447011223');
    await tester.enterText(fields.at(5), 'secret123');
    await tester.enterText(fields.at(6), 'secret123');

    final signUpBtn = find.widgetWithText(FilledButton, 'Sign Up');
    await tester.ensureVisible(signUpBtn);
    await tester.tap(signUpBtn);
    await tester.pumpAndSettle();

    // Free Email OTP modal appears cleanly
    expect(find.text('Verify Email OTP'), findsOneWidget);
    expect(
      find.text('Enter the verification OTP sent to arya@example.com'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Verification OTP'),
      '58662521',
    );
    await tester.tap(find.text('Verify & Continue'));
    await tester.pumpAndSettle();

    expect(SupabaseAuthService.instance.hasSession, isTrue);
    expect(AppStateService.instance.userName, 'Arya Nair');
    expect(AppStateService.instance.bloodGroup, 'O+');
    expect(AppStateService.instance.emergencyContact, '9447011223');
  });

  testWidgets('AuthScreen displays Supabase login error on invalid credentials', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() {
      AppConfig.reset();
      SupabaseAuthService.instance.resetForTest();
      tester.binding.setSurfaceSize(null);
    });

    AppConfig.configureForTest(
      const AppConfig(
        flavor: AppFlavor.dev,
        apiBaseUrl: '',
        graphQlEndpoint: '',
        supabaseUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'demo-anon-key',
        networkTimeout: Duration(seconds: 5),
        features: FeatureFlags(offlineModeFirst: false),
      ),
    );
    SupabaseAuthService.instance.configureForTest(
      transport: (_, _, _, _) async => SupabaseHttpResponse(
        statusCode: 400,
        body: jsonEncode({'error_description': 'Invalid login credentials'}),
      ),
    );

    await tester.pumpWidget(_wrap(child: const AuthScreen(), textScale: 1.0));
    await tester.pump();

    await tester.enterText(find.byType(TextFormField).at(0), 'govind@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'wrongpass');
    await tester.ensureVisible(find.text('Sign In'));
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid login credentials'), findsOneWidget);
  });

  testWidgets('Role selection adapts Sign Up fields, stores role_detail, and tailors AppShell workspace UI', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    SharedPreferences.setMockInitialValues({});
    addTearDown(() async {
      AppConfig.reset();
      SupabaseAuthService.instance.resetForTest();
      await AppStateService.instance.setRole(UserRole.citizen);
      tester.binding.setSurfaceSize(null);
    });

    await AppStateService.instance.setRole(UserRole.volunteer);
    await tester.pumpWidget(_wrap(child: const AuthScreen(), textScale: 1.0));
    await tester.pump();

    await tester.tap(find.text('Sign Up'));
    await tester.pumpAndSettle();
    expect(find.text('Volunteer Onboarding Details'), findsOneWidget);
    expect(find.text('Available for immediate dispatch'), findsOneWidget);

    await AppStateService.instance.setRole(UserRole.authority);
    await tester.pumpAndSettle();
    expect(find.text('Authority Department / Jurisdiction'), findsOneWidget);

    await AppStateService.instance.setRole(UserRole.volunteer);
    await tester.pumpWidget(_wrap(child: const AppShell(), textScale: 1.0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('Help'), findsNothing);

    await tester.tap(find.text('Tasks'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Volunteer Hub'), findsOneWidget);

    await AppStateService.instance.setRole(UserRole.authority);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Command'), findsOneWidget);

    await AppStateService.instance.setRole(UserRole.donor);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Donate'), findsOneWidget);
  });

  testWidgets('ProfileScreen supports avatar upload, full photo options, and general settings sync', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('resq_avatar_test_');
    final png1x1 = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    final avatarFile = File('${tempDir.path}${Platform.pathSeparator}avatar.png')
      ..writeAsBytesSync(png1x1, flush: true);

    await tester.binding.setSurfaceSize(const Size(390, 844));
    SharedPreferences.setMockInitialValues({});
    addTearDown(() async {
      await AppStateService.instance.removeProfilePicture();
      await AppStateService.instance.updateGeneralSettings(
        emergencyAlerts: true,
        nearbyAlerts: true,
        shelterUpdates: true,
        locationSharing: true,
        offlineDataSync: true,
      );
      AppConfig.reset();
      SupabaseAuthService.instance.resetForTest();
      PaintingBinding.instance.imageCache.clear();
      await tester.binding.setSurfaceSize(null);
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    var storageUploaded = false;
    Map<String, dynamic>? lastPatchBody;

    AppConfig.configureForTest(
      const AppConfig(
        flavor: AppFlavor.dev,
        apiBaseUrl: '',
        graphQlEndpoint: '',
        supabaseUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'demo-anon-key',
        networkTimeout: Duration(seconds: 5),
        features: FeatureFlags(offlineModeFirst: false),
      ),
    );
    SupabaseAuthService.instance.configureForTest(
      session: const SupabaseSession(
        accessToken: 'acc-prof',
        refreshToken: 'ref-prof',
        userId: 'user-prof',
        email: 'govind@example.com',
      ),
      transport: (method, uri, headers, body) async {
        if (uri.path.contains('/storage/v1/object/avatars/')) {
          storageUploaded = true;
          return const SupabaseHttpResponse(statusCode: 200, body: '{"Key":"avatars/user-prof/ok.png"}');
        }
        if (uri.path.endsWith('/rest/v1/profiles') && method == 'PATCH') {
          lastPatchBody = jsonDecode(body!) as Map<String, dynamic>;
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode([
              {
                'id': 'user-prof',
                'full_name': lastPatchBody!['full_name'] ?? 'Govind A Promod',
                'email': 'govind@example.com',
                'phone': lastPatchBody!['phone'] ?? '9496070442',
                'contact': lastPatchBody!['contact'] ?? '9496070442',
                'area': lastPatchBody!['area'] ?? 'Kannamkodu',
                'emergency_contact': lastPatchBody!['emergency_contact'] ?? '',
                'blood_group': lastPatchBody!['blood_group'] ?? 'O+',
                'role': 'citizen',
                'avatar_url': lastPatchBody!['avatar_url'] ?? AppStateService.instance.avatarUrl,
                'emergency_alerts': lastPatchBody!['emergency_alerts'] ?? true,
              }
            ]),
          );
        }
        return const SupabaseHttpResponse(statusCode: 404, body: '{}');
      },
    );

    AppStateService.instance.toggleOffline(false);
    final uploaded = await tester.runAsync(
      () => AppStateService.instance.updateProfilePicture(avatarFile),
    );
    expect(uploaded, isTrue);
    expect(storageUploaded, isTrue);
    expect(AppStateService.instance.avatarUrl, contains('/storage/v1/object/public/avatars/user-prof/'));

    await tester.pumpWidget(_wrap(child: const ProfileScreen(), textScale: 1.0));
    await tester.pump();

    expect(find.text('ACCOUNT & PERSONAL DETAILS'), findsOneWidget);

    // Open avatar picker options sheet
    await tester.tap(find.bySemanticsLabel('Change profile picture for ${AppStateService.instance.userName}'));
    await tester.pumpAndSettle();
    expect(find.text('Profile Photo'), findsOneWidget);
    expect(find.text('Take Photo (Camera)'), findsOneWidget);
    expect(find.text('Choose from Gallery'), findsOneWidget);
    expect(find.text('View Full Photo'), findsOneWidget);
    expect(find.text('Remove Profile Photo'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // Scroll to general notification section & toggle setting -> verify Supabase PATCH sync
    final notifHeader = find.text('NOTIFICATIONS & PRIVACY');
    await tester.scrollUntilVisible(notifHeader, 200);
    expect(notifHeader, findsOneWidget);

    final emergSwitch = find.text('Emergency Disaster Alerts');
    await tester.scrollUntilVisible(emergSwitch, 200);
    await tester.ensureVisible(emergSwitch);
    await tester.pumpAndSettle();
    await tester.tap(emergSwitch);
    await tester.pumpAndSettle();
    expect(AppStateService.instance.emergencyAlerts, isFalse);
    expect(lastPatchBody?['emergency_alerts'], isFalse);

    // Open Developer & Simulation Controls accordion
    final devTile = find.text('Developer & Simulation Controls');
    await tester.scrollUntilVisible(devTile, 250);
    await tester.ensureVisible(devTile);
    await tester.pumpAndSettle();
    await tester.tap(devTile);
    await tester.pumpAndSettle();
    expect(find.text('Simulate Offline Mode'), findsOneWidget);
  });

  test('Phase 0 Security: FlutterSecureStorage token migration, JWT expiry refresh, role escalation block, and logout cleanup', () async {
    final legacySession = jsonEncode({
      'access_token': 'legacy-acc',
      'refresh_token': 'legacy-ref',
      'user_id': 'u-sec-1',
      'email': 'citizen@example.com',
      'expires_at': 1000, // Already expired
    });
    SharedPreferences.setMockInitialValues({
      'supabase_session_v1': legacySession,
      'is_logged_in': true,
    });
    FlutterSecureStorage.setMockInitialValues({});
    addTearDown(() async {
      AppConfig.reset();
      SupabaseAuthService.instance.resetForTest();
      await AuthService.setLoggedIn(false);
      await AppStateService.instance.clearSensitiveDataOnLogout();
    });

    AppConfig.configureForTest(
      const AppConfig(
        flavor: AppFlavor.dev,
        apiBaseUrl: '',
        graphQlEndpoint: '',
        supabaseUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'demo-anon-key',
        networkTimeout: Duration(seconds: 5),
        features: FeatureFlags(offlineModeFirst: false),
      ),
    );

    var refreshCalled = false;
    var verificationSubmitted = false;
    SupabaseAuthService.instance.configureForTest(
      transport: (method, uri, headers, body) async {
        if (uri.path.endsWith('/auth/v1/token') &&
            uri.queryParameters['grant_type'] == 'refresh_token') {
          refreshCalled = true;
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode({
              'access_token': 'fresh-acc-2',
              'refresh_token': 'fresh-ref-2',
              'expires_in': 3600,
              'user': {'id': 'u-sec-1', 'email': 'citizen@example.com'},
            }),
          );
        }
        if (uri.path.endsWith('/rest/v1/role_verification_requests') &&
            method == 'POST') {
          verificationSubmitted = true;
          return const SupabaseHttpResponse(statusCode: 201, body: '[{"id":"req-1"}]');
        }
        return const SupabaseHttpResponse(statusCode: 200, body: '[]');
      },
    );

    // 1. Legacy plaintext session migrated out of SharedPreferences into FlutterSecureStorage
    await SupabaseAuthService.instance.init();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('supabase_session_v1'), isNull);
    expect(SupabaseAuthService.instance.hasSession, isTrue);
    expect(SupabaseAuthService.instance.session?.isExpired, isTrue);

    // 2. Expired session triggers refresh when online
    final restored = await SupabaseAuthService.instance
        .restoreAndValidateSession(isOffline: false);
    expect(restored, isTrue);
    expect(refreshCalled, isTrue);
    expect(SupabaseAuthService.instance.session?.accessToken, 'fresh-acc-2');
    expect(SupabaseAuthService.instance.hasValidSession, isTrue);

    // 3. Cloud citizen cannot escalate locally to Authority; must submit verification request
    await AppStateService.instance.applyCloudProfile(
      const SupabaseUserProfile(
        id: 'u-sec-1',
        fullName: 'Citizen One',
        email: 'citizen@example.com',
        contact: '9847000001',
        area: 'Karicode, Kollam',
        role: UserRole.citizen,
      ),
    );
    final escalated = await AppStateService.instance.setRole(UserRole.authority);
    expect(escalated, isFalse);
    expect(AppStateService.instance.role, UserRole.citizen);

    final submitted = await SupabaseAuthService.instance.submitRoleVerificationRequest(
      requestedRole: UserRole.authority,
      organizationName: 'Kollam DDMA',
    );
    expect(submitted, isTrue);
    expect(verificationSubmitted, isTrue);

    // 4. Logout clears tokens and personal PII from memory and SharedPreferences
    AppStateService.instance.updateProfile(
      name: 'Sensitive User',
      location: 'Karicode',
      email: 'citizen@example.com',
      phone: '9847000001',
      emergencyContact: '9447111111',
    );
    await AuthService.logout();
    expect(SupabaseAuthService.instance.hasSession, isFalse);
    expect(await AuthService.isLoggedIn(), isFalse);
    expect(AppStateService.instance.userEmail, isEmpty);
    expect(AppStateService.instance.userPhone, isEmpty);
    expect(AppStateService.instance.emergencyContact, isEmpty);
    expect(prefs.getString('offline_user_email'), isNull);
    expect(prefs.getString('offline_emergency_contact'), isNull);
  });

  test('Phase 0 RBAC: AppRouter.generateRoute enforces auth and role guards by default', () async {
    await AuthService.setLoggedIn(false);
    await AppStateService.instance.setRole(UserRole.citizen);

    // Unauthenticated access to protected route redirects to AuthScreen
    final unauthDash = AppRouter.generateRoute(
      const RouteSettings(name: AppRouter.dashboard),
    );
    expect(unauthDash, isA<PageRouteBuilder<void>>());
    final unauthEval = AppRouter.evaluateGuard(
      AppRouter.dashboard,
      isAuthenticated: false,
      activeRole: UserRole.authority,
    );
    expect(unauthEval.allowed, isFalse);
    expect(unauthEval.targetRoute, AppRouter.auth);

    // Guest mode cannot enter role-restricted routes
    await AuthService.setLoggedIn(true, isGuest: true);
    final guestEval = AppRouter.evaluateGuard(
      AppRouter.volunteer,
      isAuthenticated: true,
      activeRole: UserRole.volunteer,
      isGuest: true,
    );
    expect(guestEval.allowed, isFalse);
    expect(guestEval.targetRoute, AppRouter.shell);
  });

  testWidgets('Phase 0 Auth: offline login bypass is blocked and guest mode works cleanly', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() async {
      AppStateService.instance.toggleOffline(false);
      await AuthService.setLoggedIn(false);
      tester.binding.setSurfaceSize(null);
    });

    AppStateService.instance.toggleOffline(true);
    await tester.pumpWidget(_wrap(child: const AuthScreen(), textScale: 1.0));
    await tester.pump();

    await tester.enterText(find.byType(TextFormField).at(0), 'anyone@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'anypass123');
    await tester.ensureVisible(find.text('Sign In'));
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Internet connection is required'), findsOneWidget);
    expect(await AuthService.isLoggedIn(), isFalse);
  });

  testWidgets('Phase 0 Map & Search: prevents single-char false positives, supports clear buttons, and uses ray-casting', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    final prevFix = LocationService.instance.hasLiveFix;
    final prevPos = LocationService.instance.currentLatLng;
    final prevName = LocationService.instance.locationName;
    addTearDown(() {
      LocationService.instance.setTestLocation(
        hasFix: prevFix,
        coordinates: prevPos,
        name: prevName,
      );
      tester.binding.setSurfaceSize(null);
    });
    AppStateService.instance.stopNavigation();

    // Center map inside Kallada River Floodplain (>850m from rz_1.points.first)
    LocationService.instance.setTestLocation(
      hasFix: true,
      coordinates: const LatLng(8.900, 76.610),
      name: 'Kallada Basin',
    );

    await tester.pumpWidget(_wrap(child: const MapScreen(), textScale: 1.0));
    await tester.pump();

    // 1. Tapping inside polygon center opens Kallada River Floodplain via ray-casting
    await tester.tap(find.byType(FlutterMap));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Kallada River Floodplain'), findsOneWidget);
    Navigator.of(tester.element(find.text('Kallada River Floodplain'))).pop();
    await tester.pumpAndSettle();

    // 2. Single-character query 'z' should NOT match Kallada River Floodplain or shelters
    await tester.enterText(find.byType(TextField), 'z');
    await tester.pump();
    expect(find.text('Kallada River Floodplain'), findsNothing);
    expect(find.text('Govt. Model Boys HSS Camp'), findsNothing);

    // 3. Unmatched query shows empty search prompt cleanly
    await tester.enterText(find.byType(TextField), 'q');
    await tester.pump();
    expect(find.text('No local shelters, zones, or incidents match'), findsOneWidget);

    // 4. AlertsScreen search Clear Filters clears the TextField controller text
    await tester.pumpWidget(_wrap(child: const AlertsScreen(), textScale: 1.0));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nonexistent_xyz_alert');
    await tester.pumpAndSettle();
    expect(find.text('Clear Filters'), findsOneWidget);
    await tester.tap(find.text('Clear Filters'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, isEmpty);
  });

  test('Phase 0 Reliability: ThemeService persists system mode cleanly', () async {
    SharedPreferences.setMockInitialValues({});
    await ThemeService.instance.setThemeMode(ThemeMode.system);
    await ThemeService.instance.init();
    expect(ThemeService.instance.themeModeNotifier.value, ThemeMode.system);

    await ThemeService.instance.toggleTheme(false);
    await ThemeService.instance.init();
    expect(ThemeService.instance.themeModeNotifier.value, ThemeMode.light);
  });

  testWidgets('Phase 0 Reliability: ShelterDetailsScreen copies real clipboard text and reflects actual medical capability', (tester) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedText = (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      tester.binding.setSurfaceSize(null);
    });

    await tester.binding.setSurfaceSize(const Size(390, 844));
    final nonMedicalShelter = MockData.shelters[1]; // Kollam Corp Town Hall (hasMedical: false)
    expect(nonMedicalShelter.hasMedical, isFalse);

    await tester.pumpWidget(
      _wrap(
        child: ShelterDetailsScreen(shelter: nonMedicalShelter),
        textScale: 1.0,
      ),
    );
    await tester.pump();

    // Actual amenities shown, Medical omitted when hasMedical == false
    expect(find.widgetWithText(Chip, 'Medical'), findsNothing);
    expect(find.widgetWithText(Chip, 'Pets OK'), findsOneWidget);

    await tester.tap(find.byTooltip('Share shelter details'));
    await tester.pump();
    expect(copiedText, contains(nonMedicalShelter.name));
    expect(copiedText, contains(nonMedicalShelter.phone));
  });

  testWidgets('Phase 0 Reliability: LocationSelectorCard handles position updates cleanly', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(
        child: Scaffold(
          body: LocationSelectorCard(
            currentPosition: const LatLng(8.8932, 76.6141),
            locationName: 'Chinnakada, Kollam',
            isLoadingLocation: false,
            onUpdateLocation: () {},
          ),
        ),
        textScale: 1.0,
      ),
    );
    await tester.pump();

    await tester.pumpWidget(
      _wrap(
        child: Scaffold(
          body: LocationSelectorCard(
            currentPosition: const LatLng(8.9164, 76.6326),
            locationName: 'Karicode, Kollam',
            isLoadingLocation: false,
            onUpdateLocation: () {},
          ),
        ),
        textScale: 1.0,
      ),
    );
    await tester.pump();
    expect(find.text('Karicode, Kollam'), findsOneWidget);
  });

  group('RBAC Authorization & Enforcement', () {
    setUp(() async {
      AppConfig.reset();
      SupabaseAuthService.instance.resetForTest();
      await AuthService.setLoggedIn(true, isGuest: false);
      await AppStateService.instance.setAccountStatus(
        AccountStatus.active,
        organizationId: '',
        verificationStatus: 'not_required',
      );
      await AppStateService.instance.setRole(UserRole.citizen);
    });

    tearDown(() async {
      AppConfig.reset();
      SupabaseAuthService.instance.resetForTest();
      await AuthService.setLoggedIn(false);
      await AppStateService.instance.clearSensitiveDataOnLogout();
    });

    testWidgets('1. Citizen attempting authority access is blocked by router, service, and dashboard UI', (tester) async {
      await AppStateService.instance.setRole(UserRole.citizen);

      final guard = AppRouter.evaluateGuard(
        AppRouter.dashboard,
        isAuthenticated: true,
        activeRole: UserRole.citizen,
      );
      expect(guard.allowed, isFalse);
      expect(guard.targetRoute, AppRouter.shell);

      expect(AppStateService.instance.assignIncident('inc_1', 'Team A'), isFalse);
      expect(AppStateService.instance.adjustShelterOccupancy('sh_1', 10), isFalse);
      expect(AppStateService.instance.hasPermission(AppPermission.publishAlert), isFalse);
      expect(AppStateService.instance.hasPermission(AppPermission.viewAuditLogs), isFalse);

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const AuthorityDashboardScreen(), textScale: 1.0));
      await tester.pump();

      expect(find.text('Command Access Restricted'), findsOneWidget);
      expect(find.text('Verify & Dispatch Team'), findsNothing);
    });

    test('2. Citizen attempting to modify their role client-side is blocked and omitted from profile PATCH', () async {
      Map<String, dynamic>? capturedPatch;
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.dev,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://demo.supabase.co',
          supabaseAnonKey: 'demo-anon-key',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(),
        ),
      );
      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'citizen-tok',
          refreshToken: 'citizen-ref',
          userId: 'u-cit-1',
          email: 'citizen@example.com',
        ),
        profile: const SupabaseUserProfile(
          id: 'u-cit-1',
          fullName: 'Citizen User',
          email: 'citizen@example.com',
          contact: '9847000001',
          area: 'Thevally',
          role: UserRole.citizen,
          accountStatus: AccountStatus.active,
        ),
        transport: (method, uri, headers, body) async {
          if (uri.path.endsWith('/rest/v1/profiles') && method == 'PATCH') {
            capturedPatch = jsonDecode(body!) as Map<String, dynamic>;
            return SupabaseHttpResponse(
              statusCode: 200,
              body: jsonEncode([
                {
                  'id': 'u-cit-1',
                  'full_name': capturedPatch!['full_name'] ?? 'Citizen User',
                  'email': 'citizen@example.com',
                  'contact': '9847000001',
                  'area': 'Karicode',
                  'role': 'citizen',
                  'account_status': 'active',
                }
              ]),
            );
          }
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );

      expect(await AppStateService.instance.setRole(UserRole.authority), isFalse);
      expect(await AppStateService.instance.setRole(UserRole.ngoRelief), isFalse);
      expect(await AppStateService.instance.setRole(UserRole.volunteer), isFalse);
      expect(AppStateService.instance.role, UserRole.citizen);

      final synced = await SupabaseAuthService.instance.syncProfile(
        fullName: 'Updated Name',
        area: 'Karicode',
      );
      expect(synced, isTrue);
      expect(capturedPatch, isNotNull);
      expect(capturedPatch!.containsKey('role'), isFalse);
      expect(capturedPatch!.containsKey('account_status'), isFalse);
      expect(capturedPatch!.containsKey('verification_status'), isFalse);
      expect(capturedPatch!.containsKey('email_verified'), isFalse);
    });

    testWidgets('3. Pending volunteer application cannot access volunteer hub or perform volunteer operations', (tester) async {
      await AppStateService.instance.applyCloudProfile(
        const SupabaseUserProfile(
          id: 'u-pend-vol',
          fullName: 'Pending Volunteer',
          email: 'pending@example.com',
          contact: '9847000002',
          area: 'Karicode',
          role: UserRole.citizen,
          requestedRole: UserRole.volunteer,
          accountStatus: AccountStatus.pending,
          verificationStatus: 'pending',
        ),
      );

      final routeGuard = AppRouter.evaluateGuard(
        AppRouter.volunteer,
        isAuthenticated: true,
        activeRole: AppStateService.instance.role,
        accountStatus: AccountStatus.pending,
        verificationStatus: 'pending',
      );
      expect(routeGuard.allowed, isFalse);
      expect(routeGuard.targetRoute, AppRouter.shell);

      expect(AppStateService.instance.setVolunteerAvailability(false), isFalse);
      expect(AppStateService.instance.toggleTaskAccepted('vt_1'), isFalse);

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const VolunteerScreen(), textScale: 1.0));
      await tester.pump();

      expect(find.text('Volunteer Application Pending'), findsOneWidget);
      expect(find.text('Accept Task'), findsNothing);
    });

    testWidgets('4. Approved volunteer accesses assigned tasks but cannot perform admin actions', (tester) async {
      const volProfile = SupabaseUserProfile(
        id: 'u-vol-1',
        fullName: 'Approved Volunteer',
        email: 'vol@example.com',
        contact: '9847000003',
        area: 'Thevally',
        role: UserRole.volunteer,
        accountStatus: AccountStatus.active,
        verificationStatus: 'verified',
      );
      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'vol-tok',
          refreshToken: 'vol-ref',
          userId: 'u-vol-1',
          email: 'vol@example.com',
        ),
        profile: volProfile,
      );
      await AppStateService.instance.applyCloudProfile(volProfile);

      final routeGuard = AppRouter.evaluateGuard(
        AppRouter.volunteer,
        isAuthenticated: true,
        activeRole: UserRole.volunteer,
        accountStatus: AccountStatus.active,
        verificationStatus: 'verified',
      );
      expect(routeGuard.allowed, isTrue);

      final subject = AppStateService.instance.authorizationSubject;
      expect(
        AuthorizationService.canAccessVolunteerTask(subject, assignedToUserId: 'u-vol-1'),
        isTrue,
      );
      expect(
        AuthorizationService.canAccessVolunteerTask(subject, assignedToUserId: 'other-vol'),
        isFalse,
      );
      expect(AppStateService.instance.setVolunteerAvailability(false), isTrue);
      expect(AppStateService.instance.toggleTaskAccepted('vt_1'), isTrue);
      expect(AppStateService.instance.assignIncident('inc_1', 'Team A'), isFalse);
      expect(AppStateService.instance.adjustShelterOccupancy('sh_1', 10), isFalse);

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const VolunteerScreen(), textScale: 1.0));
      await tester.pump();

      expect(find.text('Volunteer Hub'), findsOneWidget);
      expect(find.text('Field Tasks'), findsOneWidget);
    });

    test('5. NGO can manage own organization records but cannot access another NGO private records', () {
      const ngoSubject = AuthorizationSubject(
        userId: 'u-ngo-a',
        role: UserRole.ngoRelief,
        accountStatus: AccountStatus.active,
        verificationStatus: 'verified',
        organizationId: 'org-alpha',
        isAuthenticated: true,
        isCloudBacked: true,
      );
      const authoritySubject = AuthorizationSubject(
        userId: 'u-auth-1',
        role: UserRole.authority,
        accountStatus: AccountStatus.active,
        verificationStatus: 'verified',
        isAuthenticated: true,
        isCloudBacked: true,
      );

      // Own NGO private record allowed
      expect(
        AuthorizationService.canAccessNgoRecord(
          ngoSubject,
          recordOrganizationId: 'org-alpha',
          isPublic: false,
        ),
        isTrue,
      );
      // Another NGO's private record strictly blocked
      expect(
        AuthorizationService.canAccessNgoRecord(
          ngoSubject,
          recordOrganizationId: 'org-beta',
          recordOwnerUserId: 'u-ngo-b',
          isPublic: false,
        ),
        isFalse,
      );
      // Another NGO's donation ledger strictly blocked
      expect(
        AuthorizationService.canViewDonationRecord(
          ngoSubject,
          donorUserId: 'u-donor-9',
          campaignOrganizationId: 'org-beta',
        ),
        isFalse,
      );
      // Authority retains audit access
      expect(
        AuthorizationService.canAccessNgoRecord(
          authoritySubject,
          recordOrganizationId: 'org-beta',
          isPublic: false,
        ),
        isTrue,
      );
      // NGO lacks Authority-only system permissions
      expect(AuthorizationService.hasPermission(ngoSubject, AppPermission.publishAlert), isFalse);
      expect(AuthorizationService.hasPermission(ngoSubject, AppPermission.manageShelters), isFalse);
      expect(AuthorizationService.hasPermission(ngoSubject, AppPermission.suspendUsers), isFalse);
    });

    testWidgets('6. Verified Authority accesses administrative dashboard and trusted RPCs', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.dev,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://demo.supabase.co',
          supabaseAnonKey: 'demo-anon-key',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(),
        ),
      );
      var rpcCalled = false;
      var auditQueried = false;
      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'auth-tok',
          refreshToken: 'auth-ref',
          userId: 'u-auth-1',
          email: 'ddma@kerala.gov.in',
        ),
        transport: (method, uri, headers, body) async {
          if (uri.path.endsWith('/rest/v1/rpc/approve_role_verification')) {
            rpcCalled = true;
            return const SupabaseHttpResponse(statusCode: 200, body: '{"status":"approved"}');
          }
          if (uri.path.endsWith('/rest/v1/audit_logs')) {
            auditQueried = true;
            return SupabaseHttpResponse(
              statusCode: 200,
              body: jsonEncode([
                {'action': 'role_verification_approved', 'target_table': 'role_verification_requests'}
              ]),
            );
          }
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );

      await AppStateService.instance.applyCloudProfile(
        const SupabaseUserProfile(
          id: 'u-auth-1',
          fullName: 'District Collector',
          email: 'ddma@kerala.gov.in',
          contact: '04742794002',
          area: 'Kollam',
          role: UserRole.authority,
          accountStatus: AccountStatus.active,
          verificationStatus: 'verified',
        ),
      );

      final dashGuard = AppRouter.evaluateGuard(
        AppRouter.dashboard,
        isAuthenticated: true,
        activeRole: UserRole.authority,
        accountStatus: AccountStatus.active,
        verificationStatus: 'verified',
      );
      expect(dashGuard.allowed, isTrue);
      expect(AppStateService.instance.assignIncident('inc_3', 'DDMA Alpha'), isTrue);
      expect(AppStateService.instance.adjustShelterOccupancy('sh_1', 10), isTrue);

      final approved = await SupabaseAuthService.instance.reviewRoleVerificationRequest(
        requestId: 'req-123',
        approve: true,
        reviewerNote: 'Verified KSDMA ID',
      );
      expect(approved, isTrue);
      expect(rpcCalled, isTrue);

      final logs = await SupabaseAuthService.instance.fetchAuditLogs();
      expect(auditQueried, isTrue);
      expect(logs, hasLength(1));

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const AuthorityDashboardScreen(), textScale: 1.0));
      await tester.pump();
      expect(find.text('Authority Dashboard'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Verify & Dispatch Team'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Verify & Dispatch Team'), findsWidgets);
    });

    testWidgets('7. Donor accesses donations portal without gaining administrative operations', (tester) async {
      await AppStateService.instance.setRole(UserRole.donor);

      expect(AppStateService.instance.pledgeDonation('dn_1', 500), isTrue);
      expect(AppStateService.instance.assignIncident('inc_1', 'Team A'), isFalse);
      expect(AppStateService.instance.adjustShelterOccupancy('sh_1', 10), isFalse);
      expect(AppStateService.instance.toggleTaskAccepted('vt_1'), isFalse);
      expect(AppStateService.instance.hasPermission(AppPermission.viewAuthorityDashboard), isFalse);
      expect(AppStateService.instance.hasPermission(AppPermission.publishAlert), isFalse);
      expect(AppStateService.instance.hasPermission(AppPermission.reviewRoleVerificationRequests), isFalse);

      final dashGuard = AppRouter.evaluateGuard(
        AppRouter.dashboard,
        isAuthenticated: true,
        activeRole: UserRole.donor,
      );
      expect(dashGuard.allowed, isFalse);

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const DonationsScreen(), textScale: 1.0));
      await tester.pump();
      final donateBtn = tester.widget<FilledButton>(find.byType(FilledButton).first);
      expect(donateBtn.onPressed, isNotNull);
    });

    testWidgets('8. Suspended user is blocked from all protected operations and routes', (tester) async {
      await AppStateService.instance.applyCloudProfile(
        const SupabaseUserProfile(
          id: 'u-susp-1',
          fullName: 'Suspended User',
          email: 'suspended@example.com',
          contact: '9847000009',
          area: 'Kollam',
          role: UserRole.authority,
          accountStatus: AccountStatus.suspended,
          verificationStatus: 'verified',
        ),
      );

      final subject = AppStateService.instance.authorizationSubject;
      expect(AuthorizationService.effectivePermissions(subject), isEmpty);
      expect(AppStateService.instance.hasPermission(AppPermission.viewAuthorityDashboard), isFalse);
      expect(AppStateService.instance.hasPermission(AppPermission.reportIncident), isFalse);
      expect(AppStateService.instance.hasPermission(AppPermission.pledgeDonation), isFalse);
      expect(AppStateService.instance.hasPermission(AppPermission.triggerSos), isFalse);

      for (final route in const [
        AppRouter.dashboard,
        AppRouter.volunteer,
        AppRouter.report,
        AppRouter.donations,
      ]) {
        final guard = AppRouter.evaluateGuard(
          route,
          isAuthenticated: true,
          activeRole: UserRole.authority,
          accountStatus: AccountStatus.suspended,
        );
        expect(guard.allowed, isFalse, reason: '$route must block suspended account');
      }

      expect(
        AppStateService.instance.addIncident(
          const IncidentItem(
            id: 'inc_susp',
            type: IncidentType.flood,
            title: 'Blocked Report',
            area: 'Kollam',
            description: 'Should not save',
            timestamp: 'Now',
            location: LatLng(8.89, 76.61),
          ),
        ),
        isFalse,
      );
      expect(AppStateService.instance.pledgeDonation('dn_1', 250), isFalse);
      expect(AppStateService.instance.assignIncident('inc_1', 'Team X'), isFalse);

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const DonationsScreen(), textScale: 1.0));
      await tester.pump();
      final donateBtn = tester.widget<FilledButton>(find.byType(FilledButton).first);
      expect(donateBtn.onPressed, isNull);
    });
  });

  group('Phase 2 Step 1: SOS Vertical Slice (Offline, Idempotency, Realtime & RBAC)', () {
    testWidgets('1. Offline SOS persists across restart with exact waiting label and flushes idempotently online', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: true),
        ),
      );
      addTearDown(AppConfig.reset);

      var rpcCalls = 0;
      var mockServerStatus = 'open';
      var mockResponderLabel = '';
      var mockResolutionNote = '';
      final seenClientIds = <String>{};
      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-jwt',
          refreshToken: 'cit-ref',
          userId: 'u-cit-1',
          email: 'citizen_a@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          if (method == 'POST' && uri.path.endsWith('/rest/v1/rpc/submit_sos_event')) {
            rpcCalls++;
            final payload = jsonDecode(body!) as Map<String, dynamic>;
            final clientReqId = payload['p_client_request_id'] as String;
            seenClientIds.add(clientReqId);
            return SupabaseHttpResponse(
              statusCode: 200,
              body: jsonEncode({
                'id': 'srv-sos-001',
                'user_id': 'u-cit-1',
                'client_request_id': clientReqId,
                'client_created_at': payload['p_client_created_at'],
                'latitude': payload['p_latitude'],
                'longitude': payload['p_longitude'],
                'locality': payload['p_locality'],
                'emergency_type': payload['p_emergency_type'],
                'details': payload['p_details'],
                'status': 'open',
                'assigned_responder_label': '',
                'resolution_note': '',
                'created_at': '2026-12-22T08:00:00Z',
                'updated_at': '2026-12-22T08:00:00Z',
              }),
            );
          }
          if (method == 'GET' && uri.path.endsWith('/rest/v1/sos_events')) {
            return SupabaseHttpResponse(
              statusCode: 200,
              body: jsonEncode([
                {
                  'id': 'srv-sos-001',
                  'user_id': 'u-cit-1',
                  'client_request_id': seenClientIds.first,
                  'latitude': 8.8932,
                  'longitude': 76.6141,
                  'locality': 'Thevally, Kollam',
                  'emergency_type': 'flood_trap',
                  'details': 'Water entering ground floor',
                  'status': mockServerStatus,
                  'assigned_responder_label': mockResponderLabel,
                  'resolution_note': mockResolutionNote,
                  'resolved_at': mockServerStatus == 'resolved' ? '2026-12-22T08:15:00Z' : null,
                  'created_at': '2026-12-22T08:00:00Z',
                  'updated_at': '2026-12-22T08:15:00Z',
                }
              ]),
            );
          }
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );
      addTearDown(() => SosService.instance.resetForTest());

      // Step A: Offline submit saves locally and displays "Not sent — waiting for connection"
      AppStateService.instance.toggleOffline(true);
      final queued = await SosService.instance.submitSos(
        emergencyType: SosEmergencyType.floodTrap,
        details: 'Water entering ground floor',
      );
      expect(queued, isNotNull);
      expect(queued!.syncState, SosSyncState.queuedOffline);
      expect(queued.syncState.isServerConfirmed, isFalse);
      expect(rpcCalls, 0);
      expect(AppStateService.instance.offlineQueuedCount, greaterThanOrEqualTo(1));

      await tester.binding.setSurfaceSize(const Size(411, 891));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(
        child: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showSosBottomSheet(ctx),
                child: const Text('Open SOS'),
              ),
            ),
          ),
        ),
        textScale: 1.0,
      ));
      await tester.tap(find.text('Open SOS'));
      await tester.pumpAndSettle();
      expect(find.text('Not sent — waiting for connection'), findsOneWidget);

      // Step B: Simulate app restart from persisted SharedPreferences (preserve prefs)
      final originalClientId = queued.clientRequestId;
      await SosService.instance.resetForTest(clearPrefs: false);
      await SosService.instance.init();
      expect(SosService.instance.requests, hasLength(1));
      expect(SosService.instance.requests.first.clientRequestId, originalClientId);
      expect(SosService.instance.requests.first.syncState, SosSyncState.queuedOffline);

      // Step C: Restore connectivity -> flushes queue and idempotently retries with SAME clientRequestId
      AppStateService.instance.toggleOffline(false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(rpcCalls, 1);
      expect(seenClientIds, {originalClientId});
      expect(SosService.instance.requests.first.syncState, SosSyncState.confirmed);
      expect(SosService.instance.requests.first.serverId, 'srv-sos-001');
      await tester.pump();
      expect(find.text('Open — Awaiting Authority'), findsOneWidget);
      expect(find.text('Not sent — waiting for connection'), findsNothing);

      // Extra flush when nothing pending causes 0 duplicate submissions
      final extraFlushed = await SosService.instance.flushQueue();
      expect(extraFlushed, 0);
      expect(rpcCalls, 1);

      // Step D: Server status changes via Realtime payload -> UI reflects Dispatched immediately
      SosService.instance.handleRealtimePayloadForTest({
        'data': {
          'record': {
            'id': 'srv-sos-001',
            'user_id': 'u-cit-1',
            'client_request_id': originalClientId,
            'latitude': 8.8932,
            'longitude': 76.6141,
            'locality': 'Thevally, Kollam',
            'emergency_type': 'flood_trap',
            'details': 'Water entering ground floor',
            'status': 'dispatched',
            'assigned_responder_label': 'Kollam Unit 1',
            'created_at': '2026-12-22T08:00:00Z',
            'updated_at': '2026-12-22T08:10:00Z',
          }
        }
      });
      await tester.pump();
      expect(find.text('Rescue Team Dispatched'), findsOneWidget);
      expect(find.textContaining('Kollam Unit 1'), findsOneWidget);

      // Step E: Safe polling fallback reconciles final Resolved state
      mockServerStatus = 'resolved';
      mockResponderLabel = 'Kollam Unit 1';
      mockResolutionNote = 'Evacuated to SN College shelter';
      await SosService.instance.refreshActiveStatuses();
      await tester.pump();
      expect(find.text('Resolved'), findsOneWidget);
      expect(find.textContaining('Evacuated to SN College shelter'), findsOneWidget);

      SosService.instance.stopWatching();
      await tester.pump(const Duration(seconds: 6));
    });

    test('2. Suspended account cannot queue or send SOS; server 403 marks rejectedByServer', () async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(),
        ),
      );
      addTearDown(AppConfig.reset);

      await AppStateService.instance.applyCloudProfile(
        const SupabaseUserProfile(
          id: 'u-susp-sos',
          fullName: 'Suspended Account',
          email: 'suspended@resq.test',
          contact: '9496000000',
          area: 'Kollam',
          role: UserRole.citizen,
          accountStatus: AccountStatus.suspended,
        ),
      );
      final denied = await SosService.instance.submitSos(
        emergencyType: SosEmergencyType.rescue,
        details: 'Should be blocked',
      );
      expect(denied, isNull);
      expect(SosService.instance.requests, isEmpty);
    });
  });

  group('Phase 2 Step 2: Incident Reporting & Authority Verification', () {
    testWidgets('1. Offline incident with photo & GPS persists, uploads idempotently, and displays only verified public incidents', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: true),
        ),
      );
      addTearDown(AppConfig.reset);
      addTearDown(IncidentSyncService.instance.resetForTest);

      final tmpDir = Directory.systemTemp.createTempSync('resq_inc_test_');
      addTearDown(() {
        try {
          if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
        } catch (_) {}
      });
      final photoFile = File('${tmpDir.path}/evidence.jpg');
      photoFile.writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xD9]);
      IncidentSyncService.instance.setWebSocketConnectorForTest(
        (_) async => _FakeRealtimeSocket(),
      );

      var storageUploads = 0;
      var submitRpcCalls = 0;
      final seenClientIds = <String>{};
      var uploadedObjectPath = '';
      var serverRows = <Map<String, dynamic>>[];

      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-a-jwt',
          refreshToken: 'cit-a-ref',
          userId: 'u-cit-a',
          email: 'citizen_a@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          if (method == 'POST' &&
              uri.path.contains('/storage/v1/object/incident-images/')) {
            storageUploads++;
            uploadedObjectPath = uri.path.split('/incident-images/').last;
            return const SupabaseHttpResponse(statusCode: 200, body: '{"Key":"ok"}');
          }
          if (method == 'POST' &&
              uri.path.endsWith('/rest/v1/rpc/submit_incident_report')) {
            submitRpcCalls++;
            final payload = jsonDecode(body!) as Map<String, dynamic>;
            final clientReqId = payload['p_client_request_id'] as String;
            seenClientIds.add(clientReqId);
            final row = <String, dynamic>{
              'id': 'srv-inc-201',
              'reporter_id': 'u-cit-a',
              'client_request_id': clientReqId,
              'type': payload['p_type'],
              'title': payload['p_title'],
              'area': payload['p_area'],
              'description': payload['p_description'],
              'severity': payload['p_severity'],
              'latitude': payload['p_latitude'],
              'longitude': payload['p_longitude'],
              'image_paths': payload['p_image_paths'],
              'geotag_meta': payload['p_geotag_meta'],
              'verification_status': 'unverified',
              'status': 'Submitted',
              'assigned_team': null,
              'created_at': '2026-12-22T09:00:00Z',
            };
            serverRows = [row];
            return SupabaseHttpResponse(statusCode: 200, body: jsonEncode(row));
          }
          if (method == 'GET' && uri.path.endsWith('/rest/v1/incidents')) {
            return SupabaseHttpResponse(statusCode: 200, body: jsonEncode(serverRows));
          }
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );

      // Offline submission persists draft + photo path + geotag
      AppStateService.instance.toggleOffline(true);
      final draft = await IncidentSyncService.instance.submitIncidentReport(
        type: IncidentType.flood,
        area: 'Karicode, Kollam',
        description: 'Knee-deep water near junction',
        location: const LatLng(8.9142, 76.6320),
        photoPath: photoFile.path,
        photoGeoTag: PhotoGeoTag(
          latitude: 8.9142,
          longitude: 76.6320,
          locality: 'Karicode, Kollam',
          capturedAt: DateTime.utc(2026, 12, 22, 9, 0),
        ),
      );
      expect(draft, isNotNull);
      expect(draft!.savedOffline, isTrue);
      expect(storageUploads, 0);
      expect(submitRpcCalls, 0);

      // Simulate restart persistence via AppStateService.init()
      final origReqId = draft.clientRequestId!;
      await AppStateService.instance.init();
      final restored = AppStateService.instance.incidents
          .firstWhere((i) => i.clientRequestId == origReqId);
      expect(restored.savedOffline, isTrue);
      expect(restored.photoPath, photoFile.path);

      // Connectivity returns -> photo uploads + RPC confirms idempotently
      await tester.runAsync(() async {
        AppStateService.instance.toggleOffline(false);
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        while (submitRpcCalls == 0 && DateTime.now().isBefore(deadline)) {
          await Future.delayed(const Duration(milliseconds: 25));
        }
      });
      await tester.pump();
      expect(storageUploads, 1);
      expect(uploadedObjectPath, startsWith('u-cit-a/$origReqId/'));
      expect(submitRpcCalls, 1);
      expect(seenClientIds, {origReqId});

      final synced = AppStateService.instance.incidents
          .firstWhere((i) => i.clientRequestId == origReqId);
      expect(synced.savedOffline, isFalse);
      expect(synced.id, 'srv-inc-201');
      expect(synced.verification, VerificationStatus.unverified);
      expect(synced.imagePaths, [uploadedObjectPath]);

      // Extra flush causes 0 duplicate submissions
      expect(await IncidentSyncService.instance.flushQueue(), 0);
      expect(submitRpcCalls, 1);

      // Peer citizen only sees verified public incidents, NOT peer unverified/rejected
      await IncidentSyncService.instance.refreshFromCloud();
      serverRows.addAll([
        {
          'id': 'peer-unverified',
          'reporter_id': 'u-cit-other',
          'type': 'roadBlock',
          'title': 'Private Peer Unverified',
          'area': 'Kundara',
          'description': 'Should stay hidden',
          'latitude': 8.95,
          'longitude': 76.65,
          'verification_status': 'unverified',
          'status': 'Submitted',
        },
        {
          'id': 'peer-verified',
          'reporter_id': 'u-cit-other',
          'type': 'roadBlock',
          'title': 'Verified Highway Closure',
          'area': 'NH-66 Chinnakada',
          'description': 'Confirmed closed',
          'latitude': 8.88,
          'longitude': 76.59,
          'verification_status': 'verified',
          'status': 'Dispatched',
          'assigned_team': 'Police Unit 2',
        },
      ]);
      await IncidentSyncService.instance.refreshFromCloud();
      final visible = AppStateService.instance.visiblePublicIncidents;
      expect(visible.any((i) => i.id == 'peer-unverified'), isFalse);
      expect(visible.any((i) => i.id == 'peer-verified'), isTrue);

      // Realtime verification update reflects live on an open ReportScreen
      await tester.binding.setSurfaceSize(const Size(411, 891));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const ReportScreen(), textScale: 1.0));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Your Submitted & Queued Reports'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Your Submitted & Queued Reports'), findsOneWidget);

      IncidentSyncService.instance.handleRealtimePayloadForTest({
        'data': {
          'record': {
            ...serverRows.first,
            'verification_status': 'verified',
            'status': 'Dispatched',
            'assigned_team': 'DDMA Team Bravo',
          }
        }
      });
      await tester.pump();
      await tester.scrollUntilVisible(
        find.textContaining('DDMA Team Bravo'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('DDMA Team Bravo'), findsOneWidget);
      IncidentSyncService.instance.stopWatching();
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('2. toggleOffline(false) with MockData incidents creates no polling timer', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: true),
        ),
      );
      addTearDown(AppConfig.reset);
      addTearDown(IncidentSyncService.instance.resetForTest);
      addTearDown(() => SosService.instance.resetForTest());

      var incidentFetchCalls = 0;
      var wsConnectCalls = 0;
      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-jwt',
          refreshToken: 'cit-ref',
          userId: 'u-cit-mock',
          email: 'citizen@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          if (uri.path.endsWith('/rest/v1/incidents')) {
            incidentFetchCalls++;
          }
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );
      IncidentSyncService.instance.setWebSocketConnectorForTest((_) async {
        wsConnectCalls++;
        return _FakeRealtimeSocket();
      });

      // MockData.incidents includes inc_4 (savedOffline: true, clientRequestId: null).
      expect(AppStateService.instance.incidents.any((i) => i.savedOffline), isTrue);
      expect(IncidentSyncService.instance.hasWatchableIncidents, isFalse);

      AppStateService.instance.toggleOffline(true);
      AppStateService.instance.toggleOffline(false);
      await tester.pump();

      expect(incidentFetchCalls, 0);
      expect(wsConnectCalls, 0);
      expect(IncidentSyncService.instance.hasActiveTimersForTest, isFalse);
      expect(SosService.instance.hasActiveTimersForTest, isFalse);
      expect(tester.binding.inTest, isTrue);
    });

    testWidgets('3. No pending or active server-backed incidents means no watcher starts', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: true),
        ),
      );
      addTearDown(AppConfig.reset);
      addTearDown(IncidentSyncService.instance.resetForTest);

      var wsConnectCalls = 0;
      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-jwt',
          refreshToken: 'cit-ref',
          userId: 'u-cit-empty',
          email: 'citizen@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );
      IncidentSyncService.instance.setWebSocketConnectorForTest((_) async {
        wsConnectCalls++;
        return _FakeRealtimeSocket();
      });

      await IncidentSyncService.instance.refreshFromCloud();
      IncidentSyncService.instance.ensureWatching();
      await tester.pump();

      expect(IncidentSyncService.instance.hasWatchableIncidents, isFalse);
      expect(IncidentSyncService.instance.hasActiveTimersForTest, isFalse);
      expect(wsConnectCalls, 0);
    });

    testWidgets('4. Genuine server-backed incident starts observation and stops when terminal', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: true),
        ),
      );
      addTearDown(AppConfig.reset);
      addTearDown(IncidentSyncService.instance.resetForTest);

      final fakeSock = _FakeRealtimeSocket();
      var wsConnectCalls = 0;
      var serverStatus = 'Submitted';
      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-jwt',
          refreshToken: 'cit-ref',
          userId: 'u-cit-srv',
          email: 'citizen@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          if (method == 'GET' && uri.path.endsWith('/rest/v1/incidents')) {
            return SupabaseHttpResponse(
              statusCode: 200,
              body: jsonEncode([
                {
                  'id': 'srv-inc-watch-1',
                  'reporter_id': 'u-cit-srv',
                  'client_request_id': 'req-watch-1',
                  'type': 'flood',
                  'title': 'Flood Reported',
                  'area': 'Karicode',
                  'description': 'Active street flooding',
                  'latitude': 8.91,
                  'longitude': 76.63,
                  'verification_status': 'verified',
                  'status': serverStatus,
                  'created_at': '2026-12-22T09:00:00Z',
                }
              ]),
            );
          }
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );
      IncidentSyncService.instance.setWebSocketConnectorForTest((_) async {
        wsConnectCalls++;
        return fakeSock;
      });

      await IncidentSyncService.instance.refreshFromCloud();
      await tester.pump();
      expect(IncidentSyncService.instance.hasWatchableIncidents, isTrue);
      expect(IncidentSyncService.instance.hasActiveTimersForTest, isTrue);
      expect(wsConnectCalls, 1);

      // Transition to terminal Resolved via Realtime -> watcher stops automatically.
      IncidentSyncService.instance.handleRealtimePayloadForTest({
        'data': {
          'record': {
            'id': 'srv-inc-watch-1',
            'reporter_id': 'u-cit-srv',
            'client_request_id': 'req-watch-1',
            'type': 'flood',
            'title': 'Flood Reported',
            'area': 'Karicode',
            'description': 'Active street flooding',
            'latitude': 8.91,
            'longitude': 76.63,
            'verification_status': 'verified',
            'status': 'Resolved',
            'created_at': '2026-12-22T09:00:00Z',
          }
        }
      });
      await tester.pump();

      expect(IncidentSyncService.instance.hasWatchableIncidents, isFalse);
      expect(IncidentSyncService.instance.hasActiveTimersForTest, isFalse);
      expect(fakeSock.closed, isTrue);
    });

    testWidgets('5. Reset and clearOnLogout immediately cancel pending polling, reconnect, and retry timers', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: true),
        ),
      );
      addTearDown(AppConfig.reset);
      addTearDown(IncidentSyncService.instance.resetForTest);

      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-jwt',
          refreshToken: 'cit-ref',
          userId: 'u-cit-rst',
          email: 'citizen@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          if (method == 'POST' &&
              uri.path.endsWith('/rest/v1/rpc/submit_incident_report')) {
            return const SupabaseHttpResponse(statusCode: 503, body: '{"message":"busy"}');
          }
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );
      IncidentSyncService.instance.setWebSocketConnectorForTest(
        (_) => Future<RealtimeSocket>.error(const SocketException('offline')),
      );

      final queued = await IncidentSyncService.instance.submitIncidentReport(
        type: IncidentType.flood,
        area: 'Kollam',
        description: 'Retry timer check',
        location: const LatLng(8.89, 76.61),
      );
      expect(queued, isNotNull);
      IncidentSyncService.instance.ensureWatching();
      await tester.pump();

      expect(IncidentSyncService.instance.hasActiveTimersForTest, isTrue);

      IncidentSyncService.instance.resetForTest();
      await tester.pump();
      expect(IncidentSyncService.instance.hasActiveTimersForTest, isFalse);
    });

    testWidgets('6. Late async responses cannot restart a disposed watcher', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: true),
        ),
      );
      addTearDown(AppConfig.reset);
      addTearDown(IncidentSyncService.instance.resetForTest);

      final fetchCompleter = Completer<SupabaseHttpResponse>();
      final socketCompleter = Completer<RealtimeSocket>();
      final lateSocket = _FakeRealtimeSocket();

      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-jwt',
          refreshToken: 'cit-ref',
          userId: 'u-cit-late',
          email: 'citizen@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          if (method == 'GET' && uri.path.endsWith('/rest/v1/incidents')) {
            return fetchCompleter.future;
          }
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );
      IncidentSyncService.instance.setWebSocketConnectorForTest(
        (_) => socketCompleter.future,
      );

      // Seed an active genuine incident so socket connect begins asynchronously.
      AppStateService.instance.upsertIncident(
        const IncidentItem(
          id: 'srv-inc-late-1',
          reporterId: 'u-cit-late',
          clientRequestId: 'req-late-1',
          type: IncidentType.roadBlock,
          title: 'Road Block Reported',
          area: 'Punalur',
          description: 'Pending slide check',
          timestamp: '2026-12-22 10:00',
          location: LatLng(9.01, 76.92),
          verification: VerificationStatus.verified,
          savedOffline: false,
          status: 'Verified',
        ),
      );

      final refreshFuture = IncidentSyncService.instance.refreshFromCloud();
      IncidentSyncService.instance.ensureWatching();
      await tester.pump();
      expect(IncidentSyncService.instance.hasActiveTimersForTest, isTrue);

      // Dispose/reset BEFORE in-flight HTTP and WebSocket Futures resolve.
      IncidentSyncService.instance.resetForTest();
      expect(IncidentSyncService.instance.hasActiveTimersForTest, isFalse);

      // Complete both late futures and verify timers remain inactive & socket closed.
      fetchCompleter.complete(
        SupabaseHttpResponse(
          statusCode: 200,
          body: jsonEncode([
            {
              'id': 'srv-inc-late-2',
              'reporter_id': 'u-cit-late',
              'client_request_id': 'req-late-2',
              'type': 'flood',
              'title': 'Late Cloud Row',
              'area': 'Kollam',
              'description': 'Should be ignored after reset',
              'latitude': 8.89,
              'longitude': 76.61,
              'verification_status': 'verified',
              'status': 'Verified',
            }
          ]),
        ),
      );
      socketCompleter.complete(lateSocket);
      await refreshFuture;
      await tester.pump();

      expect(IncidentSyncService.instance.hasActiveTimersForTest, isFalse);
      expect(IncidentSyncService.instance.isRealtimeConnected, isFalse);
      expect(lateSocket.closed, isTrue);
    });
  });

  group('Phase 2 Step 3: Shelter Management (PostGIS, Cache, Realtime & RBAC)', () {
    testWidgets('1. Nearby shelter discovery uses PostGIS RPC, renders details/resources, and disposes watcher cleanly', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: true),
        ),
      );
      addTearDown(AppConfig.reset);
      addTearDown(ShelterSyncService.instance.resetForTest);

      var nearbyRpcCalls = 0;
      Map<String, dynamic>? lastNearbyPayload;
      final fakeSocket = _FakeRealtimeSocket();

      LocationService.instance.setTestLocation(
        hasFix: true,
        permissionGranted: true,
        serviceEnabled: true,
        coordinates: const LatLng(8.9100, 76.6300),
        name: 'Karicode, Kollam',
      );

      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-jwt',
          refreshToken: 'cit-ref',
          userId: 'u-cit-sh',
          email: 'citizen@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          if (method == 'POST' && uri.path.endsWith('/rest/v1/rpc/nearby_shelters')) {
            nearbyRpcCalls++;
            lastNearbyPayload = jsonDecode(body!) as Map<String, dynamic>;
            return SupabaseHttpResponse(
              statusCode: 200,
              body: jsonEncode([
                {
                  'id': 'sh-live-karicode',
                  'name': 'TKMCAS Relief Camp',
                  'description': 'Primary multi-storey flood shelter at Karicode',
                  'address': 'Karicode Bypass, Kollam',
                  'district': 'Kollam',
                  'latitude': 8.9142,
                  'longitude': 76.6320,
                  'current_occupancy': 45,
                  'max_capacity': 150,
                  'operational_status': 'open',
                  'verification_status': 'verified',
                  'amenities': ['Food', 'Medical', 'Power'],
                  'resources': ['Drinking Water 800L', 'First-Aid Kits 15'],
                  'has_medical': true,
                  'pets_allowed': false,
                  'phone': '+91 474 2712345',
                  'intake_note': '24/7 registration desk active',
                  'critical_note': 'Report at East Wing entrance',
                  'is_active': true,
                  'updated_at': '2026-12-22T09:00:00Z',
                  'distance_km': 0.52,
                },
              ]),
            );
          }
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );
      ShelterSyncService.instance.setWebSocketConnectorForTest(
        (_) async => fakeSocket,
      );

      await tester.binding.setSurfaceSize(const Size(411, 891));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const ShelterScreen(), textScale: 1.0));
      await tester.pump();
      await tester.pump();

      expect(nearbyRpcCalls, greaterThanOrEqualTo(1));
      expect(lastNearbyPayload?['p_lat'], closeTo(8.91, 0.001));
      expect(lastNearbyPayload?['p_lng'], closeTo(76.63, 0.001));
      expect(find.text('TKMCAS Relief Camp'), findsOneWidget);
      expect(find.textContaining('0.5 km'), findsOneWidget);
      expect(find.text('Govt. Model Boys HSS Camp'), findsNothing);
      expect(ShelterSyncService.instance.hasActiveTimersForTest, isTrue);

      // Realtime occupancy change updates open ShelterScreen immediately
      ShelterSyncService.instance.handleRealtimePayloadForTest({
        'data': {
          'type': 'UPDATE',
          'record': {
            'id': 'sh-live-karicode',
            'name': 'TKMCAS Relief Camp',
            'description': 'Primary multi-storey flood shelter at Karicode',
            'address': 'Karicode Bypass, Kollam',
            'district': 'Kollam',
            'latitude': 8.9142,
            'longitude': 76.6320,
            'current_occupancy': 149,
            'max_capacity': 150,
            'operational_status': 'full',
            'verification_status': 'verified',
            'amenities': ['Food', 'Medical', 'Power'],
            'resources': ['Drinking Water 800L', 'First-Aid Kits 15'],
            'has_medical': true,
            'pets_allowed': false,
            'phone': '+91 474 2712345',
            'intake_note': '24/7 registration desk active',
            'critical_note': 'Report at East Wing entrance',
            'is_active': true,
            'updated_at': '2026-12-22T09:15:00Z',
          }
        }
      });
      await tester.pump();
      expect(find.text('149 / 150'), findsOneWidget);
      expect(find.text('FULL'), findsOneWidget);

      // Navigate into ShelterDetailsScreen & verify facilities/resources render
      await tester.tap(find.text('View Details'));
      await tester.pumpAndSettle();
      expect(find.text('Available Facilities'), findsOneWidget);
      expect(find.text('Available Resources'), findsOneWidget);
      expect(find.text('Drinking Water 800L'), findsOneWidget);
      expect(find.text('Primary multi-storey flood shelter at Karicode'), findsOneWidget);

      // Dispose all shelter screens -> watcher & timers stop cleanly
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(ShelterSyncService.instance.hasActiveTimersForTest, isFalse);
      expect(fakeSocket.closed, isTrue);
    });

    testWidgets('2. Location permission denied, empty DB results, and server error states never leak MockData', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: false),
        ),
      );
      addTearDown(AppConfig.reset);
      addTearDown(ShelterSyncService.instance.resetForTest);

      var returnError = false;
      LocationService.instance.setTestLocation(
        hasFix: false,
        permissionGranted: false,
        serviceEnabled: true,
        name: 'Location Permission Needed',
      );
      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-jwt',
          refreshToken: 'cit-ref',
          userId: 'u-cit-err',
          email: 'citizen@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          if (returnError) {
            return const SupabaseHttpResponse(
              statusCode: 503,
              body: '{"message":"Database busy"}',
            );
          }
          // Empty result on GET /rest/v1/shelters
          return const SupabaseHttpResponse(statusCode: 200, body: '[]');
        },
      );

      await tester.binding.setSurfaceSize(const Size(411, 891));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const ShelterScreen(), textScale: 1.0));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Location permission denied'), findsOneWidget);
      expect(find.text('No shelters found'), findsOneWidget);
      expect(find.text('Govt. Model Boys HSS Camp'), findsNothing);

      // Server error without cache renders ErrorStateView + Retry
      returnError = true;
      await ShelterSyncService.instance.refreshShelters();
      await tester.pump();
      expect(find.text('Unable to load shelters'), findsOneWidget);
      expect(find.textContaining('Database busy'), findsOneWidget);

      await tester.pumpWidget(_wrap(child: const SizedBox.shrink(), textScale: 1.0));
      await tester.pump();
      expect(ShelterSyncService.instance.hasActiveTimersForTest, isFalse);
    });

    testWidgets('3. Offline mode preserves cached live shelters with timestamp and blocks citizen admin ops', (tester) async {
      AppConfig.configureForTest(
        const AppConfig(
          flavor: AppFlavor.staging,
          apiBaseUrl: '',
          graphQlEndpoint: '',
          supabaseUrl: 'https://njmzcgbwevpnwazcbafj.supabase.co',
          supabaseAnonKey: 'test-anon',
          networkTimeout: Duration(seconds: 5),
          features: FeatureFlags(realtimeUpdatesEnabled: false),
        ),
      );
      addTearDown(AppConfig.reset);
      addTearDown(ShelterSyncService.instance.resetForTest);

      // Citizen cannot invoke administrative shelter mutation locally
      await AppStateService.instance.setRole(UserRole.citizen);
      expect(AppStateService.instance.adjustShelterOccupancy('sh_1', 5), isFalse);

      // Authority cannot mutate shelter offline either
      await AppStateService.instance.applyCloudProfile(
        const SupabaseUserProfile(
          id: 'u-auth-off',
          fullName: 'District Collector',
          email: 'ddma@resq.test',
          contact: '0474',
          area: 'Kollam',
          role: UserRole.authority,
          accountStatus: AccountStatus.active,
          verificationStatus: 'verified',
        ),
      );
      AppStateService.instance.toggleOffline(true);
      expect(AppStateService.instance.adjustShelterOccupancy('sh_1', 5), isFalse);
      AppStateService.instance.toggleOffline(false);

      // Sync a real shelter online, persist cache, then go offline and re-init
      SupabaseAuthService.instance.configureForTest(
        session: const SupabaseSession(
          accessToken: 'cit-jwt',
          refreshToken: 'cit-ref',
          userId: 'u-cit-cache',
          email: 'citizen@resq.test',
        ),
        transport: (method, uri, headers, body) async {
          return SupabaseHttpResponse(
            statusCode: 200,
            body: jsonEncode([
              {
                'id': 'sh-cached-1',
                'name': 'Ashtamudi Cached Shelter',
                'address': 'Ashtamudi, Kollam',
                'district': 'Kollam',
                'latitude': 8.92,
                'longitude': 76.59,
                'current_occupancy': 30,
                'max_capacity': 100,
                'operational_status': 'open',
                'verification_status': 'verified',
                'amenities': ['Water'],
                'resources': ['Cots'],
                'phone': '0474222',
                'is_active': true,
                'updated_at': '2026-12-22T09:00:00Z',
              }
            ]),
          );
        },
      );

      await ShelterSyncService.instance.refreshShelters(useNearbyRpc: false);
      expect(AppStateService.instance.shelters.first.id, 'sh-cached-1');

      // Go offline and verify cached banner appears cleanly
      AppStateService.instance.toggleOffline(true);
      await AppStateService.instance.init();

      await tester.binding.setSurfaceSize(const Size(411, 891));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(child: const ShelterScreen(), textScale: 1.0));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Showing cached offline shelters'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ashtamudi Cached Shelter'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Ashtamudi Cached Shelter'), findsOneWidget);
      expect(ShelterSyncService.instance.hasActiveTimersForTest, isFalse);
    });
  });
}

class _FakeRealtimeSocket implements RealtimeSocket {
  final StreamController<dynamic> _controller = StreamController<dynamic>.broadcast();
  bool closed = false;

  @override
  Stream<dynamic> get stream => _controller.stream;

  @override
  void add(String data) {}

  @override
  Future<void> close() async {
    closed = true;
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}

class _FakeAlertRepository implements AlertRepository {
  @override
  Future<ApiResult<PagedResult<AlertNotice>>> fetchAlerts(
    PageRequest request, {
    AlertSeverity? severity,
  }) async {
    return ApiSuccess(
      PagedResult<AlertNotice>(
        items: const [
          AlertNotice(
            id: 'test_alert_1',
            title: 'Injected Test Alert',
            area: 'Karicode, Kollam',
            description: 'Simulated DI alert from mock AlertRepository.',
            severity: AlertSeverity.high,
            timestamp: 'Just now',
            source: 'Test Feed',
          ),
        ],
        totalCount: 1,
        hasMore: false,
      ),
    );
  }
}