import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import '../data/mock_data.dart';
import '../models/app_models.dart';
import '../network/api_client.dart';
import '../network/api_models.dart';
import '../services/app_state_service.dart';
import '../services/location_service.dart';

/// Contract for querying alerts with pagination and severity/keyword filtering.
abstract interface class AlertRepository {
  Future<ApiResult<PagedResult<AlertNotice>>> fetchAlerts(
    PageRequest request, {
    AlertSeverity? severity,
  });
}

/// Contract for querying relief shelters with pagination and attribute filtering.
abstract interface class ShelterRepository {
  Future<ApiResult<PagedResult<ShelterInfo>>> fetchShelters(
    PageRequest request, {
    bool onlyAvailable = false,
    bool medicalOnly = false,
    bool petsOnly = false,
    LatLng? userLocation,
  });
}

/// Contract for querying and submitting incidents (local queue or remote API).
abstract interface class IncidentRepository {
  Future<ApiResult<PagedResult<IncidentItem>>> fetchIncidents(PageRequest request);
  Future<ApiResult<IncidentItem>> submitIncident(IncidentItem item);
}

/// Contract for volunteer tasks, relief campaigns, and safety guides.
abstract interface class ReliefRepository {
  Future<ApiResult<PagedResult<VolunteerTask>>> fetchVolunteerTasks(PageRequest request);
  Future<ApiResult<PagedResult<DonationCampaign>>> fetchCampaigns(PageRequest request);
  Future<ApiResult<PagedResult<SafetyGuide>>> fetchSafetyGuides(
    PageRequest request, {
    String? category,
  });
}

/// Offline-first local alert repository reading from bundled alert records.
class LocalAlertRepository implements AlertRepository {
  const LocalAlertRepository();

  @override
  Future<ApiResult<PagedResult<AlertNotice>>> fetchAlerts(
    PageRequest request, {
    AlertSeverity? severity,
  }) async {
    final q = (request.query ?? '').trim().toLowerCase();
    final filtered = MockData.alerts.where((a) {
      if (severity != null && a.severity != severity) return false;
      if (q.isEmpty) return true;
      return a.title.toLowerCase().contains(q) ||
          a.area.toLowerCase().contains(q) ||
          a.description.toLowerCase().contains(q);
    }).toList(growable: false);
    return ApiSuccess(PagedResult.sliceLocal(filtered, request));
  }
}

/// Offline-first shelter repository computing live geodesic distances when GPS is active.
class LocalShelterRepository implements ShelterRepository {
  const LocalShelterRepository();

  @override
  Future<ApiResult<PagedResult<ShelterInfo>>> fetchShelters(
    PageRequest request, {
    bool onlyAvailable = false,
    bool medicalOnly = false,
    bool petsOnly = false,
    LatLng? userLocation,
  }) async {
    final q = (request.query ?? '').trim().toLowerCase();
    final activeLoc = userLocation ??
        (LocationService.instance.hasLiveFix ? LocationService.instance.currentLatLng : null);
    const dist = Distance();

    final list = AppStateService.instance.shelters.map((s) {
      if (activeLoc == null) return s;
      final km = dist.as(LengthUnit.Meter, activeLoc, s.location) / 1000.0;
      return s.copyWith(distanceKm: km, distanceText: '${km.toStringAsFixed(1)} km');
    }).where((s) {
      if (onlyAvailable &&
          (s.availability == ShelterAvailability.full ||
              s.availability == ShelterAvailability.closed ||
              s.availability == ShelterAvailability.standby)) {
        return false;
      }
      if (medicalOnly && !s.hasMedical) return false;
      if (petsOnly && !s.petsAllowed) return false;
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.address.toLowerCase().contains(q) ||
          s.amenities.any((a) => a.toLowerCase().contains(q));
    }).toList();

    list.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return ApiSuccess(PagedResult.sliceLocal(list, request));
  }
}

/// Offline-first incident repository delegating to persistent [AppStateService].
class LocalIncidentRepository implements IncidentRepository {
  const LocalIncidentRepository();

  @override
  Future<ApiResult<PagedResult<IncidentItem>>> fetchIncidents(PageRequest request) async {
    final q = (request.query ?? '').trim().toLowerCase();
    final list = AppStateService.instance.incidents.where((inc) {
      if (q.isEmpty) return true;
      return inc.title.toLowerCase().contains(q) ||
          inc.area.toLowerCase().contains(q) ||
          inc.description.toLowerCase().contains(q);
    }).toList(growable: false);
    return ApiSuccess(PagedResult.sliceLocal(list, request));
  }

  @override
  Future<ApiResult<IncidentItem>> submitIncident(IncidentItem item) async {
    AppStateService.instance.addIncident(item);
    return ApiSuccess(item);
  }
}

/// Offline-first relief repository for tasks, donations, and cached safety guides.
class LocalReliefRepository implements ReliefRepository {
  const LocalReliefRepository();

  @override
  Future<ApiResult<PagedResult<VolunteerTask>>> fetchVolunteerTasks(PageRequest request) async {
    return ApiSuccess(PagedResult.sliceLocal(AppStateService.instance.tasks, request));
  }

  @override
  Future<ApiResult<PagedResult<DonationCampaign>>> fetchCampaigns(PageRequest request) async {
    return ApiSuccess(PagedResult.sliceLocal(AppStateService.instance.campaigns, request));
  }

  @override
  Future<ApiResult<PagedResult<SafetyGuide>>> fetchSafetyGuides(
    PageRequest request, {
    String? category,
  }) async {
    final q = (request.query ?? '').trim().toLowerCase();
    final filtered = MockData.safetyGuides.where((g) {
      if (category != null && category != 'All' && g.category != category) return false;
      if (q.isEmpty) return true;
      return g.title.toLowerCase().contains(q) ||
          g.summary.toLowerCase().contains(q) ||
          g.steps.any((step) => step.toLowerCase().contains(q));
    }).toList(growable: false);
    return ApiSuccess(PagedResult.sliceLocal(filtered, request));
  }
}

/// Lightweight dependency container decoupling feature modules from concrete
/// local/remote implementations and enabling hermetic mock injection in tests.
class RepositoryRegistry {
  RepositoryRegistry._({
    required this.apiClient,
    required this.alerts,
    required this.shelters,
    required this.incidents,
    required this.relief,
  });

  static RepositoryRegistry _instance = _createDefault();

  static RepositoryRegistry get instance => _instance;

  final ApiClient apiClient;
  final AlertRepository alerts;
  final ShelterRepository shelters;
  final IncidentRepository incidents;
  final ReliefRepository relief;

  static RepositoryRegistry _createDefault() {
    return RepositoryRegistry._(
      apiClient: RestApiClient(),
      alerts: const LocalAlertRepository(),
      shelters: const LocalShelterRepository(),
      incidents: const LocalIncidentRepository(),
      relief: const LocalReliefRepository(),
    );
  }

  /// Replaces one or more repositories for unit/widget testing.
  @visibleForTesting
  static void configureForTest({
    ApiClient? apiClient,
    AlertRepository? alerts,
    ShelterRepository? shelters,
    IncidentRepository? incidents,
    ReliefRepository? relief,
  }) {
    _instance = RepositoryRegistry._(
      apiClient: apiClient ?? _instance.apiClient,
      alerts: alerts ?? _instance.alerts,
      shelters: shelters ?? _instance.shelters,
      incidents: incidents ?? _instance.incidents,
      relief: relief ?? _instance.relief,
    );
  }

  /// Restores default offline-first repositories.
  @visibleForTesting
  static void reset() {
    _instance = _createDefault();
  }
}
