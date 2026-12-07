import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Shared location service that activates permissions/GPS on app startup and broadcasts live coordinates.
class LocationService extends ChangeNotifier {
  LocationService._();
  static final LocationService instance = LocationService._();

  LatLng currentLatLng = const LatLng(8.8932, 76.6141); // Kollam fallback
  String locationName = 'Kollam, Kerala';
  bool isLoading = false;
  bool permissionGranted = false;
  bool serviceEnabled = true;
  bool _hasPromptedSettings = false;
  bool _hasPromptedPermission = false;
  Future<void>? _activeInit;

  /// Checks location status on startup; prompts only when disabled or permission is missing (unless forced).
  Future<void> initOnAppStart({
    bool promptSettingsIfDisabled = false,
    bool forcePrompt = false,
  }) {
    if (_activeInit != null) return _activeInit!;
    final task = _performInit(
      promptSettingsIfDisabled: promptSettingsIfDisabled,
      promptPermission: true,
      forcePrompt: forcePrompt,
    );
    _activeInit = task;
    return task.whenComplete(() => _activeInit = null);
  }

  /// Silently refreshes GPS coordinates if location service and permission are already enabled (never prompts).
  Future<void> refreshSilently() {
    if (_activeInit != null) return _activeInit!;
    final task = _performInit(
      promptSettingsIfDisabled: false,
      promptPermission: false,
      forcePrompt: false,
    );
    _activeInit = task;
    return task.whenComplete(() => _activeInit = null);
  }

  /// Resets in-memory session prompt flags (intended for tests).
  @visibleForTesting
  void resetPromptStateForTest() {
    _hasPromptedSettings = false;
    _hasPromptedPermission = false;
  }

  Future<void> _performInit({
    required bool promptSettingsIfDisabled,
    required bool promptPermission,
    required bool forcePrompt,
  }) async {
    isLoading = true;
    notifyListeners();

    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if ((forcePrompt || (promptSettingsIfDisabled && !_hasPromptedSettings))) {
          _hasPromptedSettings = true;
          await Geolocator.openLocationSettings();
          serviceEnabled = await Geolocator.isLocationServiceEnabled();
        }
        if (!serviceEnabled) {
          isLoading = false;
          notifyListeners();
          return;
        }
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied &&
          (forcePrompt || (promptPermission && !_hasPromptedPermission))) {
        _hasPromptedPermission = true;
        permission = await Geolocator.requestPermission();
      }

      permissionGranted =
          permission == LocationPermission.whileInUse || permission == LocationPermission.always;

      if (!permissionGranted) {
        isLoading = false;
        notifyListeners();
        return;
      }

      final pos = await Geolocator.getCurrentPosition();
      currentLatLng = LatLng(pos.latitude, pos.longitude);

      try {
        final placemarks = await Geocoding().placemarkFromCoordinates(pos.latitude, pos.longitude);
        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          locationName = place.locality ?? place.subAdministrativeArea ?? 'Kollam, Kerala';
        }
      } catch (_) {}
    } catch (_) {
      // Keep safe Kollam fallback when GPS/geocoder is unavailable.
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
