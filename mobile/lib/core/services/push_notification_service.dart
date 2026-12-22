import 'dart:async';
import 'package:flutter/foundation.dart';
import 'location_service.dart';
import 'supabase_auth_service.dart';

/// Clean FCM token & notification lifecycle scaffold.
/// Does NOT fabricate Firebase project credentials; real push delivery requires
/// provisioning `google-services.json` / `GoogleService-Info.plist` / `firebase_options.dart`
/// and adding `firebase_core` + `firebase_messaging` + `flutter_local_notifications`.
class PushNotificationService extends ChangeNotifier {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  final Set<String> _seenNotificationIds = <String>{};
  String? _currentToken;
  bool _permissionGranted = false;
  void Function(String alertId)? onAlertTap;

  String? get currentToken => _currentToken;
  bool get permissionGranted => _permissionGranted;
  bool get isFirebaseConfigured => false;

  @visibleForTesting
  void resetForTest() {
    _seenNotificationIds.clear();
    _currentToken = null;
    _permissionGranted = false;
    onAlertTap = null;
  }

  /// Registers a device push token with Supabase `register_push_token` RPC.
  Future<bool> registerToken(
    String token, {
    String platform = 'android',
    String deviceId = '',
  }) async {
    final clean = token.trim();
    if (clean.isEmpty) return false;
    final supa = SupabaseAuthService.instance;
    if (!supa.isConfigured || !supa.hasSession) return false;

    final loc = LocationService.instance;
    try {
      final res = await supa.sendAuthenticatedRest(
        'POST',
        '/rest/v1/rpc/register_push_token',
        body: {
          'p_token': clean,
          'p_platform': platform,
          'p_device_id': deviceId,
          if (loc.hasLiveFix) 'p_lat': loc.currentLatLng.latitude,
          if (loc.hasLiveFix) 'p_lng': loc.currentLatLng.longitude,
          'p_district': loc.hasLiveFix ? loc.locationName : '',
        },
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        _currentToken = clean;
        _permissionGranted = true;
        notifyListeners();
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Unregisters the active device token on logout via `unregister_push_token`.
  Future<void> unregisterOnLogout() async {
    final token = _currentToken;
    _currentToken = null;
    _seenNotificationIds.clear();
    if (token == null || token.isEmpty) return;
    final supa = SupabaseAuthService.instance;
    if (!supa.isConfigured || !supa.hasSession) return;
    try {
      await supa.sendAuthenticatedRest(
        'POST',
        '/rest/v1/rpc/unregister_push_token',
        body: {'p_token': token},
      );
    } catch (_) {}
  }

  /// Deduplicates incoming notification IDs and routes tap events to [onAlertTap].
  bool handleIncomingAlertNotification({
    required String notificationId,
    required String alertId,
    bool tapped = false,
  }) {
    if (!_seenNotificationIds.add(notificationId)) {
      return false;
    }
    if (tapped && alertId.trim().isNotEmpty) {
      onAlertTap?.call(alertId.trim());
    }
    return true;
  }
}
