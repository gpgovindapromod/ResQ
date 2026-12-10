import 'package:shared_preferences/shared_preferences.dart';
import 'supabase_auth_service.dart';

class AuthService {
  static const String _keyIsLoggedIn = 'is_logged_in';
  static const String _keyOnboardingDone = 'onboarding_done';

  /// Saves the login state to shared preferences.
  static Future<void> setLoggedIn(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyIsLoggedIn, value);
  }

  /// Signs out from Supabase Auth (when active) and clears local login state.
  static Future<void> logout() async {
    await SupabaseAuthService.instance.signOut();
    await setLoggedIn(false);
  }

  /// Retrieves the current login state.
  static Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyIsLoggedIn) ?? false;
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
