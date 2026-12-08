import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:resq/core/data/mock_data.dart';
import 'package:resq/core/localization/app_localizations.dart';
import 'package:resq/core/models/app_models.dart';
import 'package:resq/core/routes/app_router.dart';
import 'package:resq/core/services/app_state_service.dart';
import 'package:resq/core/services/geo_tag_service.dart';
import 'package:resq/core/services/location_service.dart';
import 'package:resq/core/services/theme_service.dart';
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
import 'package:resq/features/report/widgets/photo_upload_card.dart';
import 'package:resq/features/safety/safety_guides_screen.dart';
import 'package:resq/features/shelters/shelter_details_screen.dart';
import 'package:resq/features/shelters/shelter_screen.dart';
import 'package:resq/features/splash/splash_screen.dart';
import 'package:resq/features/volunteer/volunteer_screen.dart';
import 'package:resq/shared/widgets/app_shell.dart';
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

  setUpAll(() async {
    await AppLocalizations(const Locale('en')).load();
    await AppLocalizations(const Locale('ml')).load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppStateService.instance.setViewState(MockViewState.normal);
    AppStateService.instance.toggleOffline(false);
    AppStateService.instance.setRole(UserRole.citizen);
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
    expect(find.text('Safety Guide'), findsOneWidget);
    expect(find.text('Citizen'), findsNothing);

    AppStateService.instance.setRiskLevel(RiskLevel.low);
    await tester.pump();
    expect(find.text('Low Risk'), findsOneWidget);

    AppStateService.instance.setRiskLevel(RiskLevel.high);
    await tester.pump();
    expect(find.text('High Risk'), findsOneWidget);

    await AppStateService.instance.setRole(UserRole.authority);
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pump();
    expect(find.text('KSDMA Incident Command'), findsOneWidget);

    await AppStateService.instance.setRole(UserRole.donor);
    await tester.pump();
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

  testWidgets('Map shows road route, turn-by-turn banner, and Google Maps launch option', (tester) async {
    await tester.binding.setSurfaceSize(const Size(411, 891));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AppStateService.instance.stopNavigation();

    await tester.pumpWidget(_wrap(child: const MapScreen(), textScale: 1.5));
    await tester.pump();
    expect(find.text('Nearest open camp'), findsOneWidget);
    expect(find.text('Navigate'), findsOneWidget);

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

  testWidgets('SplashScreen renders redesigned two-tone layout without overflow and routes cleanly', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final errors = <FlutterErrorDetails>[];
    final prev = FlutterError.onError;
    FlutterError.onError = (details) => errors.add(details);

    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.light,
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('ml')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, widget) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: widget ?? const SizedBox.shrink(),
          ),
          onGenerateRoute: AppRouter.generateRoute,
          home: const SplashScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('KERALA FLOOD & RELIEF'), findsOneWidget);
      expect(find.text('ResQ'), findsOneWidget);
      expect(find.text('Predict. Respond. Recover.'), findsOneWidget);
      expect(errors, isEmpty);

      // Flush 3s routing timer cleanly.
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pumpAndSettle();
    } finally {
      FlutterError.onError = prev;
    }
  });

  test('LocationService resolves Kollam localities offline without network geocoding', () {
    expect(LocationService.resolveOfflineLocality(const LatLng(8.8968, 76.6015)), 'Thevally, Kollam');
    expect(LocationService.resolveOfflineLocality(const LatLng(8.8879, 76.5964)), 'Chinnakada, Kollam');
    expect(
      LocationService.resolveOfflineLocality(const LatLng(10.8505, 76.2711)),
      'Kerala (10.85, 76.27)',
    );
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

    LocationService.instance.currentLatLng = const LatLng(8.8968, 76.6015);
    LocationService.instance.serviceEnabled = true;
    LocationService.instance.permissionGranted = true;

    final fixedTime = DateTime(2026, 12, 8, 21, 10);
    final result = await GeoTagService.tagCameraPhoto(
      sourceFile,
      locationService: LocationService.instance,
      capturedAt: fixedTime,
      refreshGps: false,
    );

    expect(result.file.path, contains('resq_geotag_'));
    expect(await result.file.exists(), isTrue);
    expect(result.tag.locality, 'Thevally, Kollam');
    expect(result.tag.isGpsVerified, isTrue);
    expect(result.tag.formattedCoordinates, '8.89680° N, 76.60150° E');

    final stampedBytes = await result.file.readAsBytes();
    final meta = GeoTagService.readPngTextMetadata(stampedBytes);
    expect(meta['Software'], 'ResQ Offline GeoTag');
    expect(meta['ResQ-Locality'], 'Thevally, Kollam');
    expect(meta['ResQ-Latitude'], '8.896800');
    expect(meta['ResQ-Longitude'], '76.601500');
    expect(meta['ResQ-GPS-Verified'], 'true');

    // Confirm Persistence in AppStateService
    SharedPreferences.setMockInitialValues({});
    await AppStateService.instance.init();
    AppStateService.instance.addIncident(
      IncidentItem(
        id: 'inc_geotag_1',
        type: IncidentType.flood,
        title: 'Flood Reported',
        area: 'Thevally, Kollam',
        description: 'Bridge approach waterlogged.',
        timestamp: 'Just now',
        location: const LatLng(8.8968, 76.6015),
        photoPath: result.file.path,
        photoGeoTag: result.tag,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await AppStateService.instance.init();

    final loaded = AppStateService.instance.incidents.firstWhere((i) => i.id == 'inc_geotag_1');
    expect(loaded.photoPath, result.file.path);
    expect(loaded.photoGeoTag, isNotNull);
    expect(loaded.photoGeoTag!.locality, 'Thevally, Kollam');
    expect(loaded.photoGeoTag!.formattedCoordinates, '8.89680° N, 76.60150° E');
  });

  testWidgets('PhotoUploadCard shows Camera (Geo-Tag) option and renders tagged photo info cleanly', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('resq_card_test_');
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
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
      await tester.binding.setSurfaceSize(null);
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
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
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Geo-Tagged Photo Preview'), findsOneWidget);
    expect(find.text('GPS Verified'), findsOneWidget);
    expect(find.text('Thevally, Kollam • 8.89680° N, 76.60150° E'), findsOneWidget);
    expect(find.text('Retake'), findsOneWidget);
    expect(find.text('Discard'), findsOneWidget);
    expect(find.text('Use Photo'), findsOneWidget);

    final usePhotoFinder = find.text('Use Photo');
    await tester.ensureVisible(usePhotoFinder);
    await tester.tap(usePhotoFinder);
    await tester.pump(const Duration(milliseconds: 300));

    expect(decision, CameraPreviewDecision.confirm);
    expect(find.text('Geo-Tagged Photo Preview'), findsNothing);
  });
}