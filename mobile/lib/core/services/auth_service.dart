import 'package:shared_preferences/shared_preferences.dart';
import 'app_state_service.dart';
import 'supabase_auth_service.dart';

class AuthService {
  static const String _keyIsLoggedIn = 'is_logged_in';
  static const String _keyIsGuestMode = 'is_guest_mode';
  static const String _keyOnboardingDone = 'onboarding_done';

  static bool _cachedLoggedIn = false;
  static bool _cachedGuestMode = false;

  static bool get isLoggedInSync => _cachedLoggedIn;
  static bool get isGuestSync => _cachedGuestMode;
  static bool get isAuthenticatedNonGuestSync => _cachedLoggedIn && !_cachedGuestMode;

  /// Hydrates login and guest flags synchronously for startup & route guards.
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _cachedLoggedIn = prefs.getBool(_keyIsLoggedIn) ?? false;
    _cachedGuestMode = prefs.getBool(_keyIsGuestMode) ?? false;
  }

  /// Saves the login state to shared preferences.
  static Future<void> setLoggedIn(bool value, {bool isGuest = false}) async {
    _cachedLoggedIn = value;
    _cachedGuestMode = value ? isGuest : false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyIsLoggedIn, value);
    if (value) {
      await prefs.setBool(_keyIsGuestMode, isGuest);
    } else {
      await prefs.remove(_keyIsGuestMode);
    }
  }

  /// Signs out from Supabase Auth (when active), clears secure tokens,
  /// and wipes sensitive local user data.
  static Future<void> logout() async {
    await SupabaseAuthService.instance.signOut();
    await setLoggedIn(false);
    await AppStateService.instance.clearSensitiveDataOnLogout();
  }

  /// Retrieves the current login state.
  static Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    _cachedLoggedIn = prefs.getBool(_keyIsLoggedIn) ?? false;
    _cachedGuestMode = prefs.getBool(_keyIsGuestMode) ?? false;
    return _cachedLoggedIn;
  }

  static Future<bool> isGuestMode() async {
    final prefs = await SharedPreferences.getInstance();
    _cachedGuestMode = prefs.getBool(_keyIsGuestMode) ?? false;
    return _cachedGuestMode;
  }

  static Future<void> setOnboardingDone(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyOnboardingDone, value);
  }

  static Future<bool> isOnboardingDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyOnboardingDone) ?? false;
  }
}
