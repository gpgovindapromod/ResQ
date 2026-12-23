import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/rbac.dart';
import '../data/mock_data.dart';
import '../models/app_models.dart';
import 'auth_service.dart';
import 'incident_sync_service.dart';
import 'language_service.dart';
import 'location_service.dart';
import 'shelter_sync_service.dart';
import 'sos_service.dart';
import 'supabase_auth_service.dart';
import 'theme_service.dart';

/// Central offline-first state for roles, offline mode, cached reports, and relief workflows.
class AppStateService extends ChangeNotifier {
  AppStateService._();
  static final AppStateService instance = AppStateService._();

  static const String _rolePrefKey = 'selected_user_role';
  static const String _userNameKey = 'offline_user_name';
  static const String _userLocationKey = 'offline_user_location';
  static const String _userEmailKey = 'offline_user_email';
  static const String _userPhoneKey = 'offline_user_phone';
  static const String _emergencyContactKey = 'offline_emergency_contact';
  static const String _bloodGroupKey = 'offline_blood_group';
  static const String _roleDetailKey = 'offline_role_detail';
  static const String _avatarPathKey = 'offline_avatar_path';
  static const String _avatarUrlKey = 'offline_avatar_url';
  static const String _requestedRoleKey = 'offline_requested_role';
  static const String _accountStatusKey = 'offline_account_status';
  static const String _verificationStatusKey = 'offline_verification_status';
  static const String _organizationIdKey = 'offline_organization_id';
  static const String _locationSharingKey = 'offline_location_sharing';
  static const String _emergencyAlertsKey = 'offline_emergency_alerts';
  static const String _nearbyAlertsKey = 'offline_nearby_alerts';
  static const String _shelterUpdatesKey = 'offline_shelter_updates';
  static const String _offlineDataSyncKey = 'offline_data_sync_pref';
  static const String _riskLevelKey = 'offline_risk_level';
  static const String _incidentsKey = 'offline_incidents_v1';
  static const String _cachedSheltersKey = 'cached_shelters_v1';
  static const String _cachedSheltersTsKey = 'cached_shelters_ts_v1';
  static const String _volunteerAvailKey = 'offline_volunteer_available';
  static const String _volunteerSkillsKey = 'offline_volunteer_skills';

  UserRole _role = UserRole.citizen;
  AccountStatus _accountStatus = AccountStatus.active;
  bool _isOffline = false;
  MockViewState _viewState = MockViewState.normal;
  RiskLevel _riskLevel = RiskLevel.medium;
  ShelterInfo? _activeNavShelter;
  String _navTravelMode = 'Walk';

  /// Fine-grained reactive slices allowing widgets to rebuild only on relevant
  /// domain mutations while retaining backwards-compatible [ChangeNotifier] support.
  final ValueNotifier<UserRole> roleNotifier = ValueNotifier<UserRole>(UserRole.citizen);
  final ValueNotifier<AccountStatus> accountStatusNotifier =
      ValueNotifier<AccountStatus>(AccountStatus.active);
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
  String userName = 'ResQ User';
  String userLocation = 'Waiting for GPS...';
  String userEmail = '';
  String userPhone = '';
  String emergencyContact = '';
  String bloodGroup = 'Unknown';
  String roleDetail = '';
  String avatarPath = '';
  String avatarUrl = '';
  UserRole? requestedRole;
  String verificationStatus = 'not_required';
  String organizationId = '';
  bool locationSharing = true;
  bool emergencyAlerts = true;
  bool nearbyAlerts = true;
  bool shelterUpdates = true;
  bool offlineDataSync = true;
  bool isUploadingAvatar = false;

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
  bool _sheltersSyncedFromCloud = false;
  bool _sheltersUsingCachedData = false;
  DateTime? _sheltersLastSyncedAt;

  bool get sheltersSyncedFromCloud => _sheltersSyncedFromCloud;
  bool get sheltersUsingCachedData => _sheltersUsingCachedData;
  DateTime? get sheltersLastSyncedAt => _sheltersLastSyncedAt;

  UserRole get role => _role;
  AccountStatus get accountStatus => _accountStatus;
  bool get isOffline => _isOffline;
  MockViewState get viewState => _viewState;
  RiskLevel get riskLevel => _riskLevel;
  ShelterInfo? get activeNavShelter => _activeNavShelter;
  String get navTravelMode => _navTravelMode;

  /// Canonical authorization subject consumed by [AuthorizationService].
  AuthorizationSubject get authorizationSubject {
    final supa = SupabaseAuthService.instance;
    final hasCloud = supa.hasSession;
    return AuthorizationSubject(
      userId: supa.session?.userId ?? 'local-user',
      role: _role,
      requestedRole: requestedRole,
      accountStatus: _accountStatus,
      verificationStatus: verificationStatus,
      organizationId: organizationId,
      isAuthenticated: true,
      isGuest: AuthService.isGuestSync,
      isCloudBacked: hasCloud,
    );
  }

  /// Centralized permission check backed by [AuthorizationService].
  bool hasPermission(AppPermission permission) {
    return AuthorizationService.hasPermission(authorizationSubject, permission);
  }

  /// Updates account lifecycle status & optional verified organization ID.
  Future<void> setAccountStatus(
    AccountStatus status, {
    String? organizationId,
    String? verificationStatus,
  }) async {
    _accountStatus = status;
    accountStatusNotifier.value = status;
    if (organizationId != null) {
      this.organizationId = organizationId;
      await _saveString(_organizationIdKey, organizationId);
    }
    if (verificationStatus != null) {
      this.verificationStatus = verificationStatus;
      await _saveString(_verificationStatusKey, verificationStatus);
    }
    await _saveString(_accountStatusKey, status.key);
    notifyListeners();
  }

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

  /// Filters incidents visible to the active user cleanly:
  /// authorities see all records; citizens/others see verified non-rejected
  /// public incidents plus their own submissions or local drafts.
  List<IncidentItem> get visiblePublicIncidents {
    if (hasPermission(AppPermission.verifyAndDispatchIncident)) {
      return _incidentsView;
    }
    final uid = SupabaseAuthService.instance.session?.userId ?? '';
    return _incidents.where((inc) {
      if (inc.isPublicVerified) return true;
      if (inc.savedOffline) return true;
      if (uid.isNotEmpty && inc.reporterId == uid) return true;
      return false;
    }).toList(growable: false);
  }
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

  int get offlineQueuedCount =>
      _incidents.where((i) => i.savedOffline).length +
      SosService.instance.unsentCount;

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

      final savedEmail = prefs.getString(_userEmailKey);
      if (savedEmail != null && savedEmail.isNotEmpty) userEmail = savedEmail;

      final savedPhone = prefs.getString(_userPhoneKey);
      if (savedPhone != null && savedPhone.isNotEmpty) userPhone = savedPhone;

      final savedEmergency = prefs.getString(_emergencyContactKey);
      if (savedEmergency != null && savedEmergency.isNotEmpty) {
        emergencyContact = savedEmergency;
      }

      final savedBlood = prefs.getString(_bloodGroupKey);
      if (savedBlood != null && savedBlood.isNotEmpty) bloodGroup = savedBlood;

      final savedRoleDetail = prefs.getString(_roleDetailKey);
      if (savedRoleDetail != null) roleDetail = savedRoleDetail;

      final savedAvatarPath = prefs.getString(_avatarPathKey);
      if (savedAvatarPath != null) avatarPath = savedAvatarPath;

      final savedAvatarUrl = prefs.getString(_avatarUrlKey);
      if (savedAvatarUrl != null) avatarUrl = savedAvatarUrl;

      final savedReqRole = prefs.getString(_requestedRoleKey);
      if (savedReqRole != null && savedReqRole.isNotEmpty) {
        requestedRole = UserRole.values.cast<UserRole?>().firstWhere(
              (r) => r?.key == savedReqRole,
              orElse: () => null,
            );
      }

      final savedVerifStatus = prefs.getString(_verificationStatusKey);
      if (savedVerifStatus != null && savedVerifStatus.isNotEmpty) {
        verificationStatus = savedVerifStatus;
      }

      final savedAcctStatus = prefs.getString(_accountStatusKey);
      if (savedAcctStatus != null && savedAcctStatus.isNotEmpty) {
        _accountStatus = AccountStatus.fromKey(savedAcctStatus);
        accountStatusNotifier.value = _accountStatus;
      }

      final savedOrgId = prefs.getString(_organizationIdKey);
      if (savedOrgId != null) {
        organizationId = savedOrgId;
      }

      final savedLocSharing = prefs.getBool(_locationSharingKey);
      if (savedLocSharing != null) locationSharing = savedLocSharing;

      final savedEmergAlerts = prefs.getBool(_emergencyAlertsKey);
      if (savedEmergAlerts != null) emergencyAlerts = savedEmergAlerts;

      final savedNearbyAlerts = prefs.getBool(_nearbyAlertsKey);
      if (savedNearbyAlerts != null) nearbyAlerts = savedNearbyAlerts;

      final savedShelterUpdates = prefs.getBool(_shelterUpdatesKey);
      if (savedShelterUpdates != null) shelterUpdates = savedShelterUpdates;

      final savedOfflineSync = prefs.getBool(_offlineDataSyncKey);
      if (savedOfflineSync != null) offlineDataSync = savedOfflineSync;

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

      final rawShelters = prefs.getString(_cachedSheltersKey);
      final rawSheltersTs = prefs.getString(_cachedSheltersTsKey);
      _sheltersLastSyncedAt = DateTime.tryParse(rawSheltersTs ?? '')?.toUtc();
      if (rawShelters != null && rawShelters.isNotEmpty) {
        final decoded = jsonDecode(rawShelters);
        if (decoded is List) {
          final cached = decoded
              .whereType<Map<String, dynamic>>()
              .map((row) => ShelterInfo.fromJson(row, isFromCache: true))
              .where((s) => s.id.isNotEmpty)
              .toList();
          _shelters
            ..clear()
            ..addAll(cached);
          _sheltersSyncedFromCloud = true;
          _sheltersUsingCachedData = true;
          _sheltersVersion++;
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

  Future<bool> setRole(UserRole newRole) async {
    final hasCloudSession = SupabaseAuthService.instance.hasSession;
    if (AuthService.isGuestSync && newRole != UserRole.citizen) {
      return false;
    }
    if (_accountStatus == AccountStatus.suspended && newRole != UserRole.citizen) {
      return false;
    }
    if (hasCloudSession &&
        !SupabaseAuthService.instance.isRolePermittedForCloudUser(newRole)) {
      return false;
    }
    _role = newRole;
    roleNotifier.value = newRole;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_rolePrefKey, newRole.key);
    } catch (_) {}
    // Never send `role` to `public.profiles`; role promotion is server-side only.
    return true;
  }

  /// Clears sensitive personal & session data from memory and SharedPreferences on logout.
  Future<void> clearSensitiveDataOnLogout() async {
    userName = 'ResQ User';
    userLocation = 'Waiting for GPS...';
    userEmail = '';
    userPhone = '';
    emergencyContact = '';
    bloodGroup = 'Unknown';
    roleDetail = '';
    avatarPath = '';
    avatarUrl = '';
    requestedRole = null;
    verificationStatus = 'not_required';
    organizationId = '';
    _accountStatus = AccountStatus.active;
    accountStatusNotifier.value = AccountStatus.active;
    volunteerAvailable = true;
    volunteerSkills
      ..clear()
      ..addAll({'Boat / Logistics', 'First Aid'});
    _role = UserRole.citizen;
    roleNotifier.value = UserRole.citizen;
    _activeNavShelter = null;
    navShelterNotifier.value = null;
    _incidents
      ..clear()
      ..addAll(MockData.incidents);
    _shelters
      ..clear()
      ..addAll(MockData.shelters);
    _sheltersVersion++;
    _cachedSortedShelters = null;
    _sheltersSyncedFromCloud = false;
    _sheltersUsingCachedData = false;
    _sheltersLastSyncedAt = null;
    await SosService.instance.clearOnLogout();
    IncidentSyncService.instance.clearOnLogout();
    ShelterSyncService.instance.clearOnLogout();
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in const [
        _rolePrefKey,
        _userNameKey,
        _userLocationKey,
        _userEmailKey,
        _userPhoneKey,
        _emergencyContactKey,
        _bloodGroupKey,
        _roleDetailKey,
        _avatarPathKey,
        _avatarUrlKey,
        _requestedRoleKey,
        _accountStatusKey,
        _verificationStatusKey,
        _organizationIdKey,
        _incidentsKey,
        _cachedSheltersKey,
        _cachedSheltersTsKey,
        _volunteerAvailKey,
        _volunteerSkillsKey,
      ]) {
        await prefs.remove(key);
      }
    } catch (_) {}
  }

  void toggleOffline(bool offline) {
    _isOffline = offline;
    offlineNotifier.value = offline;
    notifyListeners();
    if (!offline) {
      unawaited(SosService.instance.onConnectivityRestored());
      unawaited(IncidentSyncService.instance.onConnectivityRestored());
      unawaited(ShelterSyncService.instance.onConnectivityRestored());
    }
  }

  void setViewState(MockViewState state) {
    _viewState = state;
    viewStateNotifier.value = state;
    notifyListeners();
  }

  void updateProfile({
    required String name,
    required String location,
    String? email,
    String? phone,
    String? emergencyContact,
    String? bloodGroup,
    String? roleDetail,
    bool? volunteerAvailableOverride,
    Set<String>? volunteerSkillsOverride,
  }) {
    if (name.trim().isNotEmpty) {
      userName = name.trim();
      _saveString(_userNameKey, userName);
    }
    if (location.trim().isNotEmpty) {
      userLocation = location.trim();
      _saveString(_userLocationKey, userLocation);
    }
    if (email != null && email.trim().isNotEmpty) {
      userEmail = email.trim();
      _saveString(_userEmailKey, userEmail);
    }
    if (phone != null && phone.trim().isNotEmpty) {
      userPhone = phone.trim();
      _saveString(_userPhoneKey, userPhone);
    }
    if (emergencyContact != null) {
      this.emergencyContact = emergencyContact.trim();
      _saveString(_emergencyContactKey, this.emergencyContact);
    }
    if (bloodGroup != null && bloodGroup.trim().isNotEmpty) {
      this.bloodGroup = bloodGroup.trim();
      _saveString(_bloodGroupKey, this.bloodGroup);
    }
    if (roleDetail != null) {
      this.roleDetail = roleDetail.trim();
      _saveString(_roleDetailKey, this.roleDetail);
    }
    if (volunteerAvailableOverride != null) {
      volunteerAvailable = volunteerAvailableOverride;
    }
    if (volunteerSkillsOverride != null) {
      volunteerSkills
        ..clear()
        ..addAll(volunteerSkillsOverride);
    }
    if (volunteerAvailableOverride != null || volunteerSkillsOverride != null) {
      _persistVolunteer();
    }
    notifyListeners();
    if (!_isOffline) {
      unawaited(
        SupabaseAuthService.instance.syncProfile(
          fullName: userName,
          phone: userPhone,
          area: userLocation,
          emergencyContact: this.emergencyContact,
          bloodGroup: this.bloodGroup,
          roleDetail: this.roleDetail,
        ),
      );
    }
  }

  /// Applies a fetched cloud profile from Supabase without echoing back an API write.
  Future<void> applyCloudProfile(SupabaseUserProfile profile) async {
    if (profile.fullName.trim().isNotEmpty) {
      userName = profile.fullName.trim();
      await _saveString(_userNameKey, userName);
    }
    if (profile.area.trim().isNotEmpty) {
      userLocation = profile.area.trim();
      await _saveString(_userLocationKey, userLocation);
    }
    if (profile.email.trim().isNotEmpty) {
      userEmail = profile.email.trim();
      await _saveString(_userEmailKey, userEmail);
    }
    if (profile.phone.trim().isNotEmpty) {
      userPhone = profile.phone.trim();
      await _saveString(_userPhoneKey, userPhone);
    }
    if (profile.emergencyContact.trim().isNotEmpty) {
      emergencyContact = profile.emergencyContact.trim();
      await _saveString(_emergencyContactKey, emergencyContact);
    }
    if (profile.bloodGroup.trim().isNotEmpty) {
      bloodGroup = profile.bloodGroup.trim();
      await _saveString(_bloodGroupKey, bloodGroup);
    }
    if (profile.roleDetail.trim().isNotEmpty) {
      roleDetail = profile.roleDetail.trim();
      await _saveString(_roleDetailKey, roleDetail);
    }
    if (profile.avatarUrl.trim().isNotEmpty) {
      avatarUrl = profile.avatarUrl.trim();
      await _saveString(_avatarUrlKey, avatarUrl);
    }
    requestedRole = profile.requestedRole;
    _accountStatus = profile.accountStatus;
    accountStatusNotifier.value = profile.accountStatus;
    verificationStatus = profile.verificationStatus;
    organizationId = profile.organizationId;
    locationSharing = profile.locationSharing;
    emergencyAlerts = profile.emergencyAlerts;
    nearbyAlerts = profile.nearbyAlerts;
    shelterUpdates = profile.shelterUpdates;
    offlineDataSync = profile.offlineData;
    _role = profile.role;
    roleNotifier.value = profile.role;
    if (profile.preferredLanguage == 'en' || profile.preferredLanguage == 'ml') {
      await LanguageService.instance.setLanguage(profile.preferredLanguage);
    }
    await ThemeService.instance.toggleTheme(profile.darkMode);
    if (profile.role == UserRole.volunteer && roleDetail.trim().isNotEmpty) {
      final parsedSkills = roleDetail
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (parsedSkills.isNotEmpty) {
        volunteerSkills
          ..clear()
          ..addAll(parsedSkills);
        await _persistVolunteer();
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_rolePrefKey, profile.role.key);
      await prefs.setString(_requestedRoleKey, profile.requestedRole?.key ?? '');
      await prefs.setString(_accountStatusKey, profile.accountStatus.key);
      await prefs.setString(_verificationStatusKey, profile.verificationStatus);
      await prefs.setString(_organizationIdKey, profile.organizationId);
      await prefs.setBool(_locationSharingKey, locationSharing);
      await prefs.setBool(_emergencyAlertsKey, emergencyAlerts);
      await prefs.setBool(_nearbyAlertsKey, nearbyAlerts);
      await prefs.setBool(_shelterUpdatesKey, shelterUpdates);
      await prefs.setBool(_offlineDataSyncKey, offlineDataSync);
    } catch (_) {}
    notifyListeners();
  }

  /// Updates the user's profile picture locally and uploads to Supabase Storage when online.
  Future<bool> updateProfilePicture(File imageFile) async {
    avatarPath = imageFile.path;
    await _saveString(_avatarPathKey, avatarPath);
    isUploadingAvatar = true;
    notifyListeners();

    try {
      final bytes = await imageFile.readAsBytes();
      final lower = imageFile.path.toLowerCase();
      final isPng = lower.endsWith('.png');
      final uploadedUrl = await SupabaseAuthService.instance.uploadAvatarBytes(
        bytes: bytes,
        fileExtension: isPng ? 'png' : 'jpg',
        contentType: isPng ? 'image/png' : 'image/jpeg',
      );
      final synced = uploadedUrl != null && uploadedUrl.isNotEmpty;
      if (synced) {
        avatarUrl = uploadedUrl;
        await _saveString(_avatarUrlKey, avatarUrl);
      } else {
        debugPrint('[ResQ Avatar] uploadAvatarBytes returned empty URL');
      }
      isUploadingAvatar = false;
      notifyListeners();
      return synced;
    } catch (e) {
      debugPrint('[ResQ Avatar] upload failed: $e');
      // Retain local file path cleanly if offline or upload skipped.
      isUploadingAvatar = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> removeProfilePicture() async {
    avatarPath = '';
    avatarUrl = '';
    await _saveString(_avatarPathKey, '');
    await _saveString(_avatarUrlKey, '');
    notifyListeners();
    if (!_isOffline) {
      unawaited(SupabaseAuthService.instance.syncProfile(avatarUrl: ''));
    }
  }

  Future<void> updateGeneralSettings({
    bool? locationSharing,
    bool? emergencyAlerts,
    bool? nearbyAlerts,
    bool? shelterUpdates,
    bool? offlineDataSync,
    String? preferredLanguage,
    bool? darkMode,
  }) async {
    if (locationSharing != null) this.locationSharing = locationSharing;
    if (emergencyAlerts != null) this.emergencyAlerts = emergencyAlerts;
    if (nearbyAlerts != null) this.nearbyAlerts = nearbyAlerts;
    if (shelterUpdates != null) this.shelterUpdates = shelterUpdates;
    if (offlineDataSync != null) this.offlineDataSync = offlineDataSync;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      if (locationSharing != null) {
        await prefs.setBool(_locationSharingKey, locationSharing);
      }
      if (emergencyAlerts != null) {
        await prefs.setBool(_emergencyAlertsKey, emergencyAlerts);
      }
      if (nearbyAlerts != null) {
        await prefs.setBool(_nearbyAlertsKey, nearbyAlerts);
      }
      if (shelterUpdates != null) {
        await prefs.setBool(_shelterUpdatesKey, shelterUpdates);
      }
      if (offlineDataSync != null) {
        await prefs.setBool(_offlineDataSyncKey, offlineDataSync);
      }
    } catch (_) {}

    if (!_isOffline) {
      unawaited(
        SupabaseAuthService.instance.syncProfile(
          locationSharing: locationSharing,
          emergencyAlerts: emergencyAlerts,
          nearbyAlerts: nearbyAlerts,
          shelterUpdates: shelterUpdates,
          offlineData: offlineDataSync,
          preferredLanguage: preferredLanguage,
          darkMode: darkMode,
        ),
      );
    }
  }

  bool setVolunteerAvailability(bool available) {
    if (!hasPermission(AppPermission.updateVolunteerAvailability)) return false;
    volunteerAvailable = available;
    notifyListeners();
    _persistVolunteer();
    return true;
  }

  bool toggleVolunteerSkill(String skill) {
    if (!hasPermission(AppPermission.updateVolunteerAvailability)) return false;
    if (volunteerSkills.contains(skill)) {
      volunteerSkills.remove(skill);
    } else {
      volunteerSkills.add(skill);
    }
    notifyListeners();
    _persistVolunteer();
    return true;
  }

  bool addIncident(IncidentItem item) {
    if (!hasPermission(AppPermission.reportIncident)) return false;
    _incidents.insert(0, item);
    notifyListeners();
    _persistIncidents();
    return true;
  }

  void upsertIncident(IncidentItem item) {
    final idx = _incidents.indexWhere(
      (i) =>
          i.id == item.id ||
          (item.clientRequestId != null &&
              item.clientRequestId!.isNotEmpty &&
              i.clientRequestId == item.clientRequestId),
    );
    if (idx != -1) {
      _incidents[idx] = item;
    } else {
      _incidents.insert(0, item);
    }
    notifyListeners();
    _persistIncidents();
  }

  void replaceQueuedIncident(String clientReqId, IncidentItem confirmed) {
    final idx = _incidents.indexWhere(
      (i) =>
          i.clientRequestId == clientReqId ||
          i.id == clientReqId ||
          i.id == confirmed.id,
    );
    if (idx != -1) {
      _incidents[idx] = confirmed;
    } else {
      _incidents.insert(0, confirmed);
    }
    notifyListeners();
    _persistIncidents();
  }

  void mergeCloudIncidents(List<IncidentItem> cloudItems) {
    // Keep unsent offline drafts first, then merge server-confirmed cloud rows.
    final offlineDrafts = _incidents.where((i) => i.savedOffline).toList();
    final merged = <IncidentItem>[...offlineDrafts];
    for (final item in cloudItems) {
      final matchesOffline = offlineDrafts.any(
        (d) =>
            d.id == item.id ||
            (item.clientRequestId != null &&
                item.clientRequestId!.isNotEmpty &&
                d.clientRequestId == item.clientRequestId),
      );
      if (!matchesOffline) {
        merged.add(item);
      }
    }
    _incidents
      ..clear()
      ..addAll(merged);
    notifyListeners();
    _persistIncidents();
  }

  void syncOfflineIncidents() {
    unawaited(SosService.instance.flushQueue());
    unawaited(IncidentSyncService.instance.flushQueue());
    if (!hasPermission(AppPermission.reportIncident)) return;
    // Clear only legacy local-only mock items (no clientRequestId).
    // Genuine server-backed queued reports are flushed by IncidentSyncService.
    var clearedLegacy = false;
    for (var i = 0; i < _incidents.length; i++) {
      if (_incidents[i].savedOffline &&
          (_incidents[i].clientRequestId ?? '').isEmpty) {
        _incidents[i] =
            _incidents[i].copyWith(savedOffline: false, status: 'Active');
        clearedLegacy = true;
      }
    }
    _isOffline = false;
    offlineNotifier.value = false;
    if (clearedLegacy) {
      _persistIncidents();
    }
    notifyListeners();
  }

  bool toggleTaskAccepted(String taskId) {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return false;
    final current = _tasks[idx];
    final canAct = hasPermission(AppPermission.acceptVolunteerTask) ||
        hasPermission(AppPermission.assignVolunteerTasks);
    if (!canAct) return false;
    if (!hasPermission(AppPermission.assignVolunteerTasks) &&
        !AuthorizationService.canAccessVolunteerTask(
          authorizationSubject,
          assignedToUserId: current.assignedVolunteer,
        )) {
      return false;
    }
    _tasks[idx] = current.copyWith(
      accepted: !current.accepted,
      assignedVolunteer: !current.accepted ? userName : null,
    );
    notifyListeners();
    return true;
  }

  bool assignIncident(String incidentId, String team) {
    if (!hasPermission(AppPermission.verifyAndDispatchIncident)) return false;
    final idx = _incidents.indexWhere((i) => i.id == incidentId);
    if (idx != -1) {
      _incidents[idx] = _incidents[idx].copyWith(
        status: 'Dispatched',
        verification: VerificationStatus.verified,
        assignedTeam: team,
      );
      notifyListeners();
      _persistIncidents();
      return true;
    }
    return false;
  }

  void replaceSyncedShelters(
    List<ShelterInfo> items, {
    DateTime? syncedAt,
    bool isFromCache = false,
  }) {
    _shelters
      ..clear()
      ..addAll(items);
    _sheltersVersion++;
    _cachedSortedShelters = null;
    _sheltersSyncedFromCloud = true;
    _sheltersUsingCachedData = isFromCache;
    if (syncedAt != null) {
      _sheltersLastSyncedAt = syncedAt.toUtc();
    }
    notifyListeners();
    if (!isFromCache) {
      unawaited(_persistSheltersCache());
    }
  }

  void markSheltersCached() {
    if (_shelters.isEmpty) return;
    for (var i = 0; i < _shelters.length; i++) {
      _shelters[i] = _shelters[i].copyWith(isFromCache: true, isLiveSynced: false);
    }
    _sheltersVersion++;
    _cachedSortedShelters = null;
    _sheltersUsingCachedData = true;
    notifyListeners();
  }

  void upsertSyncedShelter(ShelterInfo item) {
    final idx = _shelters.indexWhere((s) => s.id == item.id);
    if (idx != -1) {
      _shelters[idx] = item;
    } else if (!_sheltersSyncedFromCloud) {
      _shelters
        ..clear()
        ..add(item);
      _sheltersSyncedFromCloud = true;
    } else {
      _shelters.insert(0, item);
    }
    _sheltersVersion++;
    _cachedSortedShelters = null;
    _sheltersLastSyncedAt = DateTime.now().toUtc();
    _sheltersUsingCachedData = false;
    notifyListeners();
    unawaited(_persistSheltersCache());
  }

  void removeSyncedShelter(String shelterId) {
    final before = _shelters.length;
    _shelters.removeWhere((s) => s.id == shelterId);
    if (_shelters.length != before) {
      _sheltersVersion++;
      _cachedSortedShelters = null;
      notifyListeners();
      unawaited(_persistSheltersCache());
    }
  }

  Future<void> _persistSheltersCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cachedSheltersKey,
        jsonEncode(_shelters.map((s) => s.toJson()).toList()),
      );
      if (_sheltersLastSyncedAt != null) {
        await prefs.setString(
          _cachedSheltersTsKey,
          _sheltersLastSyncedAt!.toUtc().toIso8601String(),
        );
      }
    } catch (_) {}
  }

  bool adjustShelterOccupancy(String shelterId, int delta) {
    if (!hasPermission(AppPermission.manageShelters)) return false;
    if (_isOffline) return false;
    final idx = _shelters.indexWhere((s) => s.id == shelterId);
    if (idx != -1) {
      final s = _shelters[idx];
      final next = (s.currentOccupancy + delta).clamp(0, s.maxCapacity);
      _shelters[idx] = s.copyWith(currentOccupancy: next);
      _sheltersVersion++;
      _cachedSortedShelters = null;
      notifyListeners();
      return true;
    }
    return false;
  }

  bool pledgeDonation(String campaignId, int amountInr) {
    if (!hasPermission(AppPermission.pledgeDonation)) return false;
    final idx = _campaigns.indexWhere((c) => c.id == campaignId);
    if (idx != -1) {
      final c = _campaigns[idx];
      _campaigns[idx] = c.copyWith(
        raisedInr: c.raisedInr + amountInr,
        donorsCount: c.donorsCount + 1,
      );
      notifyListeners();
      return true;
    }
    return false;
  }
}
