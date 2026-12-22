import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

typedef PlacemarkLookup = Future<List<Placemark>> Function(double latitude, double longitude);

/// Shared location service that dynamically acquires live device GPS
/// coordinates and reverse-geocodes place names without hardcoded town lists.
class LocationService extends ChangeNotifier {
  LocationService._();
  static final LocationService instance = LocationService._();

  /// Formats any coordinate pair as `8.9164° N, 76.6326° E`.
  static String formatCoordinates(LatLng pos) {
    final latDir = pos.latitude >= 0 ? 'N' : 'S';
    final lngDir = pos.longitude >= 0 ? 'E' : 'W';
    return '${pos.latitude.abs().toStringAsFixed(4)}° $latDir, '
        '${pos.longitude.abs().toStringAsFixed(4)}° $lngDir';
  }

  /// Extracts a concise human-readable locality from a device [Placemark],
  /// falling back to formatted coordinates when fields are absent.
  static String formatPlacemark(Placemark place, LatLng fallbackPos) {
    final candidates = <String?>[
      place.subLocality,
      place.locality,
      place.subAdministrativeArea,
      place.administrativeArea,
    ];
    final parts = <String>[];
    for (final raw in candidates) {
      final trimmed = raw?.trim() ?? '';
      if (trimmed.isEmpty) continue;
      final alreadyIncluded = parts.any(
        (existing) => existing.toLowerCase() == trimmed.toLowerCase(),
      );
      if (!alreadyIncluded) {
        parts.add(trimmed);
      }
      if (parts.length >= 2) break;
    }
    return parts.isEmpty ? formatCoordinates(fallbackPos) : parts.join(', ');
  }

  /// Dynamically resolves a place name via platform reverse geocoding and
  /// cleanly falls back to live coordinates when offline or unavailable.
  static Future<String> resolveLocalityName(
    LatLng pos, {
    PlacemarkLookup? lookup,
  }) async {
    try {
      final resolver = lookup ??
          ((double lat, double lng) =>
              Geocoding().placemarkFromCoordinates(lat, lng));
      final placemarks = await resolver(pos.latitude, pos.longitude)
          .timeout(const Duration(seconds: 4));
      if (placemarks.isNotEmpty) {
        return formatPlacemark(placemarks.first, pos);
      }
    } catch (_) {
      // Offline or unavailable platform geocoder -> return live GPS coordinates.
    }
    return formatCoordinates(pos);
  }

  /// Resolves a free-text place query to coordinates via platform geocoding
  /// when network/geocoder is available, returning null cleanly offline.
  static Future<LatLng?> searchAddress(
    String query, {
    Future<List<Location>> Function(String address)? lookup,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return null;
    try {
      final resolver =
          lookup ?? ((String addr) => Geocoding().locationFromAddress(addr));
      final matches = await resolver(trimmed).timeout(const Duration(seconds: 4));
      if (matches.isNotEmpty) {
        return LatLng(matches.first.latitude, matches.first.longitude);
      }
    } catch (_) {
      // Offline or unavailable platform geocoder -> caller keeps local matches.
    }
    return null;
  }

  LatLng currentLatLng = const LatLng(8.8932, 76.6141);
  String locationName = 'Waiting for GPS...';
  double? accuracyMeters;
  bool hasLiveFix = false;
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
    hasLiveFix = false;
    permissionGranted = false;
    serviceEnabled = true;
    accuracyMeters = null;
    locationName = 'Waiting for GPS...';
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
        if (forcePrompt || (promptSettingsIfDisabled && !_hasPromptedSettings)) {
          _hasPromptedSettings = true;
          await Geolocator.openLocationSettings();
          serviceEnabled = await Geolocator.isLocationServiceEnabled();
        }
        if (!serviceEnabled) {
          if (!hasLiveFix) locationName = 'GPS Off';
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
        if (!hasLiveFix) locationName = 'Location Permission Needed';
        isLoading = false;
        notifyListeners();
        return;
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best,
            timeLimit: Duration(seconds: 12),
          ),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }

      if (pos != null) {
        currentLatLng = LatLng(pos.latitude, pos.longitude);
        accuracyMeters = pos.accuracy;
        hasLiveFix = true;
        locationName = await resolveLocalityName(currentLatLng);
      }
    } catch (_) {
      if (!hasLiveFix) {
        locationName = 'GPS Unavailable';
      }
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  @visibleForTesting
  void setTestLocation({
    required bool hasFix,
    LatLng? coordinates,
    String? name,
    bool? permissionGranted,
    bool? serviceEnabled,
  }) {
    hasLiveFix = hasFix;
    if (permissionGranted != null) this.permissionGranted = permissionGranted;
    if (serviceEnabled != null) this.serviceEnabled = serviceEnabled;
    if (coordinates != null) currentLatLng = coordinates;
    if (name != null) locationName = name;
    notifyListeners();
  }
}
