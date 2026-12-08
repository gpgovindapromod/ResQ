import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Shared location service that activates permissions/GPS on app startup and resolves locality offline.
class LocationService extends ChangeNotifier {
  LocationService._();
  static final LocationService instance = LocationService._();

  static const List<(String name, LatLng center)> _offlineKollamHubs = [
    ('Thevally, Kollam', LatLng(8.8968, 76.6015)),
    ('Chinnakada, Kollam', LatLng(8.8879, 76.5964)),
    ('Kadappakada, Kollam', LatLng(8.8960, 76.6250)),
    ('Ashtamudi Basin, Kollam', LatLng(8.9020, 76.6080)),
    ('Kottarakkara, Kollam', LatLng(9.0056, 76.7831)),
    ('Paravur, Kollam', LatLng(8.8124, 76.6669)),
    ('Karunagappally, Kollam', LatLng(9.0597, 76.5356)),
  ];

  /// Resolves a Kollam/Kerala locality label offline using geodesic distance.
  @visibleForTesting
  static String resolveOfflineLocality(LatLng pos) {
    const dist = Distance();
    String? bestName;
    double bestMeters = double.infinity;
    for (final (name, hub) in _offlineKollamHubs) {
      final meters = dist.as(LengthUnit.Meter, pos, hub);
      if (meters < bestMeters) {
        bestMeters = meters;
        bestName = name;
      }
    }
    if (bestName != null && bestMeters <= 20000) {
      return bestName;
    }
    return 'Kerala (${pos.latitude.toStringAsFixed(2)}, ${pos.longitude.toStringAsFixed(2)})';
  }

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
      locationName = resolveOfflineLocality(currentLatLng);
    } catch (_) {
      // Keep safe Kollam fallback when GPS is unavailable offline.
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
