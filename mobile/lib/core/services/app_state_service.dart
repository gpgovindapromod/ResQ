import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/mock_data.dart';
import '../models/app_models.dart';

/// Central UI-only mock state for roles, offline mode, queued reports, and state previews.
class AppStateService extends ChangeNotifier {
  AppStateService._();
  static final AppStateService instance = AppStateService._();

  static const String _rolePrefKey = 'selected_user_role';

  UserRole _role = UserRole.citizen;
  bool _isOffline = false;
  MockViewState _viewState = MockViewState.normal;
  RiskLevel _riskLevel = RiskLevel.medium;
  ShelterInfo? _activeNavShelter;
  String _navTravelMode = 'Walk';

  // User profile mock info
  String userName = 'Govind A Promod';
  String userLocation = 'Kottarakkara, Kollam';

  // Volunteer onboarding state
  bool volunteerAvailable = true;
  final Set<String> volunteerSkills = {'Boat / Logistics', 'First Aid'};

  // Mutable mock lists
  final List<IncidentItem> _incidents = List.of(MockData.incidents);
  final List<ShelterInfo> _shelters = List.of(MockData.shelters);
  final List<VolunteerTask> _tasks = List.of(MockData.volunteerTasks);
  final List<DonationCampaign> _campaigns = List.of(MockData.campaigns);

  UserRole get role => _role;
  bool get isOffline => _isOffline;
  MockViewState get viewState => _viewState;
  RiskLevel get riskLevel => _riskLevel;
  ShelterInfo? get activeNavShelter => _activeNavShelter;
  String get navTravelMode => _navTravelMode;

  void startNavigationTo(ShelterInfo shelter, {String? mode}) {
    _activeNavShelter = shelter;
    if (mode != null) _navTravelMode = mode;
    notifyListeners();
  }

  void setNavTravelMode(String mode) {
    _navTravelMode = mode;
    notifyListeners();
  }

  void stopNavigation() {
    _activeNavShelter = null;
    notifyListeners();
  }

  FloodRiskInfo get currentFloodRisk {
    switch (_riskLevel) {
      case RiskLevel.low:
        return const FloodRiskInfo(
          level: RiskLevel.low,
          areaName: 'Kollam – Ashtamudi Basin',
          tag: 'Normal',
          description: 'Backwater flow is steady across Kollam. Continue regular travel while keeping emergency contacts saved.',
          updatedAt: 'Updated 8 mins ago',
        );
      case RiskLevel.medium:
        return MockData.currentRisk;
      case RiskLevel.high:
        return const FloodRiskInfo(
          level: RiskLevel.high,
          areaName: 'Kollam – Ashtamudi Basin',
          tag: 'Critical Alert',
          description: 'Rapid inflow reported along Kallada and Munroe Island belts. Move to higher ground or an open relief camp.',
          updatedAt: 'Updated 8 mins ago',
        );
    }
  }

  void setRiskLevel(RiskLevel level) {
    _riskLevel = level;
    notifyListeners();
  }
  List<IncidentItem> get incidents => List.unmodifiable(_incidents);
  List<ShelterInfo> get shelters => List.unmodifiable(_shelters);
  List<VolunteerTask> get tasks => List.unmodifiable(_tasks);
  List<DonationCampaign> get campaigns => List.unmodifiable(_campaigns);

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
      }
    } catch (_) {}
  }

  Future<void> setRole(UserRole newRole) async {
    _role = newRole;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_rolePrefKey, newRole.key);
    } catch (_) {}
  }

  void toggleOffline(bool offline) {
    _isOffline = offline;
    notifyListeners();
  }

  void setViewState(MockViewState state) {
    _viewState = state;
    notifyListeners();
  }

  void updateProfile({required String name, required String location}) {
    if (name.trim().isNotEmpty) userName = name.trim();
    if (location.trim().isNotEmpty) userLocation = location.trim();
    notifyListeners();
  }

  void setVolunteerAvailability(bool available) {
    volunteerAvailable = available;
    notifyListeners();
  }

  void toggleVolunteerSkill(String skill) {
    if (volunteerSkills.contains(skill)) {
      volunteerSkills.remove(skill);
    } else {
      volunteerSkills.add(skill);
    }
    notifyListeners();
  }

  void addIncident(IncidentItem item) {
    _incidents.insert(0, item);
    notifyListeners();
  }

  void syncOfflineIncidents() {
    for (var i = 0; i < _incidents.length; i++) {
      if (_incidents[i].savedOffline) {
        _incidents[i] = _incidents[i].copyWith(savedOffline: false, status: 'Active');
      }
    }
    _isOffline = false;
    notifyListeners();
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
    }
  }

  void adjustShelterOccupancy(String shelterId, int delta) {
    final idx = _shelters.indexWhere((s) => s.id == shelterId);
    if (idx != -1) {
      final s = _shelters[idx];
      final next = (s.currentOccupancy + delta).clamp(0, s.maxCapacity);
      _shelters[idx] = s.copyWith(currentOccupancy: next);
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
