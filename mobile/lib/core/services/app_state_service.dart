import 'dart:collection';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/mock_data.dart';
import '../models/app_models.dart';
import 'location_service.dart';

/// Central offline-first state for roles, offline mode, cached reports, and relief workflows.
class AppStateService extends ChangeNotifier {
  AppStateService._();
  static final AppStateService instance = AppStateService._();

  static const String _rolePrefKey = 'selected_user_role';
  static const String _userNameKey = 'offline_user_name';
  static const String _userLocationKey = 'offline_user_location';
  static const String _riskLevelKey = 'offline_risk_level';
  static const String _incidentsKey = 'offline_incidents_v1';
  static const String _volunteerAvailKey = 'offline_volunteer_available';
  static const String _volunteerSkillsKey = 'offline_volunteer_skills';

  UserRole _role = UserRole.citizen;
  bool _isOffline = false;
  MockViewState _viewState = MockViewState.normal;
  RiskLevel _riskLevel = RiskLevel.medium;
  ShelterInfo? _activeNavShelter;
  String _navTravelMode = 'Walk';

  /// Fine-grained reactive slices allowing widgets to rebuild only on relevant
  /// domain mutations while retaining backwards-compatible [ChangeNotifier] support.
  final ValueNotifier<UserRole> roleNotifier = ValueNotifier<UserRole>(UserRole.citizen);
  final ValueNotifier<bool> offlineNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<MockViewState> viewStateNotifier =
      ValueNotifier<MockViewState>(MockViewState.normal);
  final ValueNotifier<RiskLevel> riskLevelNotifier = ValueNotifier<RiskLevel>(RiskLevel.medium);
  final ValueNotifier<ShelterInfo?> navShelterNotifier = ValueNotifier<ShelterInfo?>(null);
  final ValueNotifier<String> navTravelModeNotifier = ValueNotifier<String>('Walk');

  ValueListenable<UserRole> get roleListenable => roleNotifier;
  ValueListenable<bool> get offlineListenable => offlineNotifier;
  ValueListenable<MockViewState> get viewStateListenable => viewStateNotifier;
  ValueListenable<RiskLevel> get riskLevelListenable => riskLevelNotifier;
  ValueListenable<ShelterInfo?> get navShelterListenable => navShelterNotifier;
  ValueListenable<String> get navTravelModeListenable => navTravelModeNotifier;

  // User profile info (synced dynamically with LocationService when GPS is available)
  String userName = 'Govind A Promod';
  String userLocation = 'Waiting for GPS...';

  // Volunteer onboarding state
  bool volunteerAvailable = true;
  final Set<String> volunteerSkills = {'Boat / Logistics', 'First Aid'};

  // Mutable backing lists + O(1) zero-copy unmodifiable views
  final List<IncidentItem> _incidents = List.of(MockData.incidents);
  final List<ShelterInfo> _shelters = List.of(MockData.shelters);
  final List<VolunteerTask> _tasks = List.of(MockData.volunteerTasks);
  final List<DonationCampaign> _campaigns = List.of(MockData.campaigns);

  late final List<IncidentItem> _incidentsView = UnmodifiableListView(_incidents);
  late final List<ShelterInfo> _sheltersView = UnmodifiableListView(_shelters);
  late final List<VolunteerTask> _tasksView = UnmodifiableListView(_tasks);
  late final List<DonationCampaign> _campaignsView = UnmodifiableListView(_campaigns);

  int _sheltersVersion = 0;
  int _cachedSortVersion = -1;
  LatLng? _cachedSortOrigin;
  List<ShelterInfo>? _cachedSortedShelters;

  UserRole get role => _role;
  bool get isOffline => _isOffline;
  MockViewState get viewState => _viewState;
  RiskLevel get riskLevel => _riskLevel;
  ShelterInfo? get activeNavShelter => _activeNavShelter;
  String get navTravelMode => _navTravelMode;

  void startNavigationTo(ShelterInfo shelter, {String? mode}) {
    _activeNavShelter = shelter;
    navShelterNotifier.value = shelter;
    if (mode != null) {
      _navTravelMode = mode;
      navTravelModeNotifier.value = mode;
    }
    notifyListeners();
  }

  void setNavTravelMode(String mode) {
    _navTravelMode = mode;
    navTravelModeNotifier.value = mode;
    notifyListeners();
  }

  void stopNavigation() {
    _activeNavShelter = null;
    navShelterNotifier.value = null;
    notifyListeners();
  }

  FloodRiskInfo get currentFloodRisk {
    final loc = LocationService.instance;
    final dynamicArea = loc.hasLiveFix ? loc.locationName : 'Awaiting GPS Location';
    switch (_riskLevel) {
      case RiskLevel.low:
        return FloodRiskInfo(
          level: RiskLevel.low,
          areaName: dynamicArea,
          tag: 'Normal',
          description: 'Backwater flow is steady in $dynamicArea. Continue regular travel while keeping emergency contacts saved.',
          updatedAt: 'Live GPS • $dynamicArea',
        );
      case RiskLevel.medium:
        final base = MockData.currentRisk;
        return FloodRiskInfo(
          level: base.level,
          areaName: loc.hasLiveFix ? dynamicArea : base.areaName,
          tag: base.tag,
          description: base.description,
          updatedAt: loc.hasLiveFix ? 'Live GPS • $dynamicArea' : base.updatedAt,
          disclaimer: base.disclaimer,
        );
      case RiskLevel.high:
        return FloodRiskInfo(
          level: RiskLevel.high,
          areaName: dynamicArea,
          tag: 'Critical Alert',
          description: 'Rapid inflow reported near $dynamicArea. Move to higher ground or an open relief camp.',
          updatedAt: 'Live GPS • $dynamicArea',
        );
    }
  }

  void setRiskLevel(RiskLevel level) {
    _riskLevel = level;
    riskLevelNotifier.value = level;
    notifyListeners();
    _saveString(_riskLevelKey, level.name);
  }
  List<IncidentItem> get incidents => _incidentsView;
  List<ShelterInfo> get shelters {
    final loc = LocationService.instance;
    if (!loc.hasLiveFix) return _sheltersView;

    final origin = loc.currentLatLng;
    if (_cachedSortedShelters != null &&
        _cachedSortVersion == _sheltersVersion &&
        _cachedSortOrigin == origin) {
      return _cachedSortedShelters!;
    }

    const dist = Distance();
    final updated = _shelters.map((s) {
      final km = dist.as(LengthUnit.Meter, origin, s.location) / 1000.0;
      return s.copyWith(
        distanceKm: km,
        distanceText: '${km.toStringAsFixed(1)} km',
      );
    }).toList()
      ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));

    _cachedSortOrigin = origin;
    _cachedSortVersion = _sheltersVersion;
    return _cachedSortedShelters = UnmodifiableListView(updated);
  }
  List<VolunteerTask> get tasks => _tasksView;
  List<DonationCampaign> get campaigns => _campaignsView;

  int get offlineQueuedCount => _incidents.where((i) => i.savedOffline).length;

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedRole = prefs.getString(_rolePrefKey);
      if (savedRole != null) {
        _role = UserRole.values.firstWhere(
          (r) => r.key == savedRole,
          orElse: () => UserRole.citizen,
        );
        roleNotifier.value = _role;
      }

      final savedName = prefs.getString(_userNameKey);
      if (savedName != null && savedName.isNotEmpty) userName = savedName;

      final savedLocation = prefs.getString(_userLocationKey);
      if (savedLocation != null && savedLocation.isNotEmpty) userLocation = savedLocation;

      final savedRisk = prefs.getString(_riskLevelKey);
      if (savedRisk != null) {
        _riskLevel = RiskLevel.values.firstWhere(
          (r) => r.name == savedRisk,
          orElse: () => RiskLevel.medium,
        );
        riskLevelNotifier.value = _riskLevel;
      }

      final savedAvail = prefs.getBool(_volunteerAvailKey);
      if (savedAvail != null) volunteerAvailable = savedAvail;

      final savedSkills = prefs.getStringList(_volunteerSkillsKey);
      if (savedSkills != null) {
        volunteerSkills
          ..clear()
          ..addAll(savedSkills);
      }

      final rawIncidents = prefs.getString(_incidentsKey);
      _incidents
        ..clear()
        ..addAll(MockData.incidents);
      if (rawIncidents != null && rawIncidents.isNotEmpty) {
        final decoded = jsonDecode(rawIncidents);
        if (decoded is List) {
          final restored = decoded
              .whereType<Map<String, dynamic>>()
              .map(IncidentItem.fromJson)
              .toList();
          if (restored.isNotEmpty) {
            _incidents
              ..clear()
              ..addAll(restored);
          }
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _saveString(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (_) {}
  }

  Future<void> _persistIncidents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_incidents.map((e) => e.toJson()).toList());
      await prefs.setString(_incidentsKey, encoded);
    } catch (_) {}
  }

  Future<void> _persistVolunteer() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_volunteerAvailKey, volunteerAvailable);
      await prefs.setStringList(_volunteerSkillsKey, volunteerSkills.toList());
    } catch (_) {}
  }

  Future<void> setRole(UserRole newRole) async {
    _role = newRole;
    roleNotifier.value = newRole;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_rolePrefKey, newRole.key);
    } catch (_) {}
  }

  void toggleOffline(bool offline) {
    _isOffline = offline;
    offlineNotifier.value = offline;
    notifyListeners();
  }

  void setViewState(MockViewState state) {
    _viewState = state;
    viewStateNotifier.value = state;
    notifyListeners();
  }

  void updateProfile({required String name, required String location}) {
    if (name.trim().isNotEmpty) {
      userName = name.trim();
      _saveString(_userNameKey, userName);
    }
    if (location.trim().isNotEmpty) {
      userLocation = location.trim();
      _saveString(_userLocationKey, userLocation);
    }
    notifyListeners();
  }

  void setVolunteerAvailability(bool available) {
    volunteerAvailable = available;
    notifyListeners();
    _persistVolunteer();
  }

  void toggleVolunteerSkill(String skill) {
    if (volunteerSkills.contains(skill)) {
      volunteerSkills.remove(skill);
    } else {
      volunteerSkills.add(skill);
    }
    notifyListeners();
    _persistVolunteer();
  }

  void addIncident(IncidentItem item) {
    _incidents.insert(0, item);
    notifyListeners();
    _persistIncidents();
  }

  void syncOfflineIncidents() {
    for (var i = 0; i < _incidents.length; i++) {
      if (_incidents[i].savedOffline) {
        _incidents[i] = _incidents[i].copyWith(savedOffline: false, status: 'Active');
      }
    }
    _isOffline = false;
    notifyListeners();
    _persistIncidents();
  }

  void toggleTaskAccepted(String taskId) {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx != -1) {
      final current = _tasks[idx];
      _tasks[idx] = current.copyWith(
        accepted: !current.accepted,
        assignedVolunteer: !current.accepted ? userName : null,
      );
      notifyListeners();
    }
  }

  void assignIncident(String incidentId, String team) {
    final idx = _incidents.indexWhere((i) => i.id == incidentId);
    if (idx != -1) {
      _incidents[idx] = _incidents[idx].copyWith(
        status: 'Dispatched',
        verification: VerificationStatus.verified,
        assignedTeam: team,
      );
      notifyListeners();
      _persistIncidents();
    }
  }

  void adjustShelterOccupancy(String shelterId, int delta) {
    final idx = _shelters.indexWhere((s) => s.id == shelterId);
    if (idx != -1) {
      final s = _shelters[idx];
      final next = (s.currentOccupancy + delta).clamp(0, s.maxCapacity);
      _shelters[idx] = s.copyWith(currentOccupancy: next);
      _sheltersVersion++;
      notifyListeners();
    }
  }

  void pledgeDonation(String campaignId, int amountInr) {
    final idx = _campaigns.indexWhere((c) => c.id == campaignId);
    if (idx != -1) {
      final c = _campaigns[idx];
      _campaigns[idx] = c.copyWith(
        raisedInr: c.raisedInr + amountInr,
        donorsCount: c.donorsCount + 1,
      );
      notifyListeners();
    }
  }
}
