import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/rbac.dart';
import '../config/app_config.dart';
import '../models/app_models.dart';
import '../network/api_client.dart';

/// Raw HTTP response abstraction allowing clean unit tests without network sockets.
@immutable
class SupabaseHttpResponse {
  final int statusCode;
  final String body;

  const SupabaseHttpResponse({
    required this.statusCode,
    required this.body,
  });
}

typedef SupabaseHttpTransport = Future<SupabaseHttpResponse> Function(
  String method,
  Uri uri,
  Map<String, String> headers,
  String? body,
);

/// Exception raised for Supabase Auth or PostgREST profile failures.
class SupabaseAuthException implements Exception {
  final String message;
  final int? statusCode;

  const SupabaseAuthException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Persisted Supabase Auth session tokens for the signed-in user.
@immutable
class SupabaseSession {
  final String accessToken;
  final String refreshToken;
  final String userId;
  final String email;
  final int? expiresAtEpochSeconds;

  const SupabaseSession({
    required this.accessToken,
    required this.refreshToken,
    required this.userId,
    required this.email,
    this.expiresAtEpochSeconds,
  });

  static int? _extractJwtExpiry(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is Map<String, dynamic> && payload['exp'] is num) {
        return (payload['exp'] as num).toInt();
      }
    } catch (_) {}
    return null;
  }

  /// True when an explicit expiration timestamp exists and is within 30s of expiry.
  bool get isExpired {
    final exp = expiresAtEpochSeconds;
    if (exp == null) return false;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return nowSec >= (exp - 30);
  }

  factory SupabaseSession.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final access = (json['access_token'] as String? ?? '').trim();
    int? expiresAt;
    if (json['expires_at'] is num) {
      expiresAt = (json['expires_at'] as num).toInt();
    } else if (json['expires_in'] is num) {
      expiresAt = (DateTime.now().millisecondsSinceEpoch ~/ 1000) +
          (json['expires_in'] as num).toInt();
    } else if (access.isNotEmpty) {
      expiresAt = _extractJwtExpiry(access);
    }
    return SupabaseSession(
      accessToken: access,
      refreshToken: (json['refresh_token'] as String? ?? '').trim(),
      userId: (json['user_id'] as String? ?? user['id'] as String? ?? '').trim(),
      email: (json['email'] as String? ?? user['email'] as String? ?? '').trim(),
      expiresAtEpochSeconds: expiresAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'user_id': userId,
        'email': email,
        if (expiresAtEpochSeconds != null) 'expires_at': expiresAtEpochSeconds,
      };
}

/// Profile record stored in `public.profiles` in Supabase Postgres.
@immutable
class SupabaseUserProfile {
  final String id;
  final String fullName;
  final String email;
  final String phone;
  final String contact;
  final String area;
  final String emergencyContact;
  final String bloodGroup;
  final UserRole role;
  final UserRole? requestedRole;
  final AccountStatus accountStatus;
  final String verificationStatus;
  final String organizationId;
  final String roleDetail;
  final String avatarUrl;
  final bool emailVerified;
  final bool locationSharing;
  final bool emergencyAlerts;
  final bool nearbyAlerts;
  final bool shelterUpdates;
  final String preferredLanguage;
  final bool darkMode;
  final bool offlineData;

  const SupabaseUserProfile({
    required this.id,
    required this.fullName,
    this.email = '',
    this.phone = '',
    required this.contact,
    required this.area,
    this.emergencyContact = '',
    this.bloodGroup = 'Unknown',
    required this.role,
    this.requestedRole,
    this.accountStatus = AccountStatus.active,
    this.verificationStatus = 'not_required',
    this.organizationId = '',
    this.roleDetail = '',
    this.avatarUrl = '',
    this.emailVerified = false,
    this.locationSharing = true,
    this.emergencyAlerts = true,
    this.nearbyAlerts = true,
    this.shelterUpdates = true,
    this.preferredLanguage = 'en',
    this.darkMode = false,
    this.offlineData = true,
  });

  bool get isPrivilegedRoleVerified =>
      verificationStatus == 'verified' && accountStatus == AccountStatus.active;

  SupabaseUserProfile copyWith({
    String? id,
    String? fullName,
    String? email,
    String? phone,
    String? contact,
    String? area,
    String? emergencyContact,
    String? bloodGroup,
    UserRole? role,
    UserRole? requestedRole,
    AccountStatus? accountStatus,
    String? verificationStatus,
    String? organizationId,
    String? roleDetail,
    String? avatarUrl,
    bool? emailVerified,
    bool? locationSharing,
    bool? emergencyAlerts,
    bool? nearbyAlerts,
    bool? shelterUpdates,
    String? preferredLanguage,
    bool? darkMode,
    bool? offlineData,
  }) {
    return SupabaseUserProfile(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      contact: contact ?? this.contact,
      area: area ?? this.area,
      emergencyContact: emergencyContact ?? this.emergencyContact,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      role: role ?? this.role,
      requestedRole: requestedRole ?? this.requestedRole,
      accountStatus: accountStatus ?? this.accountStatus,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      organizationId: organizationId ?? this.organizationId,
      roleDetail: roleDetail ?? this.roleDetail,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      emailVerified: emailVerified ?? this.emailVerified,
      locationSharing: locationSharing ?? this.locationSharing,
      emergencyAlerts: emergencyAlerts ?? this.emergencyAlerts,
      nearbyAlerts: nearbyAlerts ?? this.nearbyAlerts,
      shelterUpdates: shelterUpdates ?? this.shelterUpdates,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      darkMode: darkMode ?? this.darkMode,
      offlineData: offlineData ?? this.offlineData,
    );
  }

  factory SupabaseUserProfile.fromJson(Map<String, dynamic> json) {
    final roleKey = (json['role'] as String? ?? 'citizen').trim();
    final matchedRole = UserRole.values.firstWhere(
      (r) => r.key == roleKey,
      orElse: () => UserRole.citizen,
    );
    final rawReqRole = (json['requested_role'] as String? ?? '').trim();
    final matchedRequestedRole = rawReqRole.isEmpty
        ? null
        : UserRole.values.cast<UserRole?>().firstWhere(
            (r) => r?.key == rawReqRole,
            orElse: () => null,
          );
    final phone = (json['phone'] as String? ?? '').trim();
    final contact = (json['contact'] as String? ?? phone).trim();
    return SupabaseUserProfile(
      id: (json['id'] as String? ?? '').trim(),
      fullName: (json['full_name'] as String? ?? 'ResQ User').trim(),
      email: (json['email'] as String? ?? '').trim(),
      phone: phone,
      contact: contact,
      area: (json['area'] as String? ?? 'Thevally, Kollam').trim(),
      emergencyContact: (json['emergency_contact'] as String? ?? '').trim(),
      bloodGroup: (json['blood_group'] as String? ?? 'Unknown').trim(),
      role: matchedRole,
      requestedRole: matchedRequestedRole,
      accountStatus: AccountStatus.fromKey(json['account_status'] as String?),
      verificationStatus: (json['verification_status'] as String? ?? 'not_required').trim(),
      organizationId: (json['organization_id'] as String? ?? '').trim(),
      roleDetail: (json['role_detail'] as String? ?? '').trim(),
      avatarUrl: (json['avatar_url'] as String? ?? '').trim(),
      emailVerified: json['email_verified'] as bool? ?? false,
      locationSharing: json['location_sharing'] as bool? ?? true,
      emergencyAlerts: json['emergency_alerts'] as bool? ?? true,
      nearbyAlerts: json['nearby_alerts'] as bool? ?? true,
      shelterUpdates: json['shelter_updates'] as bool? ?? true,
      preferredLanguage: (json['preferred_language'] as String? ?? 'en').trim(),
      darkMode: json['dark_mode'] as bool? ?? false,
      offlineData: json['offline_data'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'email': email,
        'phone': phone,
        'contact': contact,
        'area': area,
        'emergency_contact': emergencyContact,
        'blood_group': bloodGroup,
        'role': role.key,
        if (requestedRole != null) 'requested_role': requestedRole!.key,
        'account_status': accountStatus.key,
        'verification_status': verificationStatus,
        if (organizationId.isNotEmpty) 'organization_id': organizationId,
        'role_detail': roleDetail,
        'avatar_url': avatarUrl,
        'email_verified': emailVerified,
        'location_sharing': locationSharing,
        'emergency_alerts': emergencyAlerts,
        'nearby_alerts': nearbyAlerts,
        'shelter_updates': shelterUpdates,
        'preferred_language': preferredLanguage,
        'dark_mode': darkMode,
        'offline_data': offlineData,
      };
}

/// Result returned by [SupabaseAuthService.signUp], [verifyEmailOtp], or [signIn].
@immutable
class SupabaseAuthOutcome {
  final bool requiresEmailConfirmation;
  final String? pendingEmail;
  final String? message;
  final SupabaseSession? session;
  final SupabaseUserProfile? profile;

  const SupabaseAuthOutcome({
    this.requiresEmailConfirmation = false,
    this.pendingEmail,
    this.message,
    this.session,
    this.profile,
  });
}

/// Cloud authentication (Email OTP + password) and `public.profiles` sync client
/// powered by Supabase REST/Auth APIs over pure `dart:io` [HttpClient].
class SupabaseAuthService extends ChangeNotifier implements AuthTokenProvider {
  SupabaseAuthService._();
  static final SupabaseAuthService instance = SupabaseAuthService._();

  static const String _legacySessionPrefsKey = 'supabase_session_v1';
  static const String _legacyProfilePrefsKey = 'supabase_profile_v1';
  static const String _secureSessionKey = 'resq_supabase_session_v1';
  static const String _secureProfileKey = 'resq_supabase_profile_v1';

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );
  SupabaseHttpTransport? _testTransport;
  HttpClient? _httpClient;
  SupabaseSession? _session;
  SupabaseUserProfile? _cachedProfile;
  bool _profileMissing = false;
  Future<String?>? _refreshing;
  SupabaseUserProfile? _pendingSignupProfile;

  SupabaseSession? get session => _session;
  SupabaseUserProfile? get cachedProfile => _cachedProfile;
  bool get isConfigured => AppConfig.current.hasConfiguredSupabase;
  bool get hasSession => _session != null && _session!.accessToken.isNotEmpty;
  bool get hasValidSession => hasSession && !_session!.isExpired;

  /// Returns true when the server-returned profile permits [targetRole].
  bool isRolePermittedForCloudUser(UserRole targetRole) {
    if (targetRole == UserRole.citizen || targetRole == UserRole.donor) {
      return _cachedProfile?.accountStatus != AccountStatus.suspended;
    }
    final profile = _cachedProfile;
    if (profile == null) return false;
    return profile.role == targetRole &&
        profile.accountStatus == AccountStatus.active &&
        profile.verificationStatus == 'verified';
  }

  /// Normalizes an entered email or phone identifier for password login.
  static String normalizeLoginEmail(String contact) {
    final trimmed = contact.trim();
    if (trimmed.contains('@')) {
      return trimmed.toLowerCase();
    }
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return trimmed.toLowerCase();
    return 'phone_$digits@resqapp.org';
  }

  @visibleForTesting
  void configureForTest({
    SupabaseHttpTransport? transport,
    SupabaseSession? session,
    SupabaseUserProfile? profile,
  }) {
    _testTransport = transport;
    _session = session;
    _cachedProfile = profile;
    _pendingSignupProfile = null;
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    _testTransport = null;
    _session = null;
    _cachedProfile = null;
    _pendingSignupProfile = null;
    notifyListeners();
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Migrate any legacy plaintext tokens from SharedPreferences to secure storage and delete legacy keys.
      var rawSession = await _secureStorage.read(key: _secureSessionKey);
      if (rawSession == null || rawSession.isEmpty) {
        final legacySession = prefs.getString(_legacySessionPrefsKey);
        if (legacySession != null && legacySession.isNotEmpty) {
          await _secureStorage.write(key: _secureSessionKey, value: legacySession);
          rawSession = legacySession;
        }
      }
      if (prefs.containsKey(_legacySessionPrefsKey)) {
        await prefs.remove(_legacySessionPrefsKey);
      }

      if (rawSession != null && rawSession.isNotEmpty) {
        final decoded = jsonDecode(rawSession);
        if (decoded is Map<String, dynamic>) {
          final parsed = SupabaseSession.fromJson(decoded);
          if (parsed.accessToken.isNotEmpty && parsed.userId.isNotEmpty) {
            _session = parsed;
          }
        }
      }

      var rawProfile = await _secureStorage.read(key: _secureProfileKey);
      if (rawProfile == null || rawProfile.isEmpty) {
        final legacyProfile = prefs.getString(_legacyProfilePrefsKey);
        if (legacyProfile != null && legacyProfile.isNotEmpty) {
          await _secureStorage.write(key: _secureProfileKey, value: legacyProfile);
          rawProfile = legacyProfile;
        }
      }
      if (prefs.containsKey(_legacyProfilePrefsKey)) {
        await prefs.remove(_legacyProfilePrefsKey);
      }

      if (rawProfile != null && rawProfile.isNotEmpty) {
        final decoded = jsonDecode(rawProfile);
        if (decoded is Map<String, dynamic>) {
          _cachedProfile = SupabaseUserProfile.fromJson(decoded);
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Validates the restored session on startup, refreshing expired tokens when online.
  /// Returns true if a usable session remains active (or offline with a refresh token).
  Future<bool> restoreAndValidateSession({required bool isOffline}) async {
    final active = _session;
    if (active == null || active.accessToken.isEmpty) {
      return false;
    }
    if (!active.isExpired) {
      return true;
    }
    if (active.refreshToken.isEmpty) {
      await clearTokens();
      return false;
    }
    if (isOffline || !isConfigured) {
      // Offline with expired JWT: retain refresh token for later online refresh,
      // but report false so online APIs don't treat the expired JWT as live.
      return false;
    }
    final refreshed = await refreshAccessToken();
    return refreshed != null && refreshed.isNotEmpty;
  }

  Future<void> _persistSession(SupabaseSession? session) async {
    _session = session;
    notifyListeners();
    try {
      if (session == null) {
        await _secureStorage.delete(key: _secureSessionKey);
      } else {
        await _secureStorage.write(
          key: _secureSessionKey,
          value: jsonEncode(session.toJson()),
        );
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_legacySessionPrefsKey);
    } catch (_) {}
  }

  Future<void> _persistProfile(SupabaseUserProfile? profile) async {
    _cachedProfile = profile;
    notifyListeners();
    try {
      if (profile == null) {
        await _secureStorage.delete(key: _secureProfileKey);
      } else {
        await _secureStorage.write(
          key: _secureProfileKey,
          value: jsonEncode(profile.toJson()),
        );
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_legacyProfilePrefsKey);
    } catch (_) {}
  }

  Uri _buildUri(String path, [Map<String, String>? queryParameters]) {
    final base = AppConfig.current.supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final parsed = Uri.parse('$base$path');
    if (queryParameters == null || queryParameters.isEmpty) return parsed;
    return parsed.replace(queryParameters: queryParameters);
  }

  Future<SupabaseHttpResponse> _sendRaw(
    String method,
    Uri uri, {
    Map<String, String>? extraHeaders,
    Object? body,
    String? bearerToken,
  }) async {
    final config = AppConfig.current;
    if (!config.hasConfiguredSupabase) {
      throw const SupabaseAuthException('Cloud authentication is currently unavailable.');
    }

    final apiKey = config.supabaseAnonKey.trim();
    final effectiveAuth = bearerToken ??
        (apiKey.startsWith('sb_publishable_') ? null : apiKey);
    final encodedBody = body is List<int>
        ? null
        : (body == null ? null : jsonEncode(body));
    final rawBytes = body is List<int> ? body : null;
    final headers = <String, String>{
      'apikey': apiKey,
      if (effectiveAuth != null && effectiveAuth.isNotEmpty)
        'Authorization': 'Bearer $effectiveAuth',
      'Accept': 'application/json',
      if (encodedBody != null) 'Content-Type': 'application/json',
      ...?extraHeaders,
    };

    if (_testTransport != null) {
      return _testTransport!(
        method,
        uri,
        headers,
        encodedBody ?? (rawBytes != null ? '<binary:${rawBytes.length}>' : null),
      );
    }

    final client = _httpClient ??= HttpClient()
      ..connectionTimeout = config.networkTimeout;
    try {
      final req = await client.openUrl(method, uri).timeout(config.networkTimeout);
      headers.forEach(req.headers.set);
      if (rawBytes != null) {
        req.add(rawBytes);
      } else if (encodedBody != null) {
        req.write(encodedBody);
      }
      final res = await req.close().timeout(config.networkTimeout);
      final responseBody = await utf8.decodeStream(res).timeout(config.networkTimeout);
      return SupabaseHttpResponse(statusCode: res.statusCode, body: responseBody);
    } on TimeoutException {
      throw const SupabaseAuthException('Cloud login request timed out. Check internet connection.');
    } on SocketException {
      throw const SupabaseAuthException('No internet connection. Use Offline or Guest mode.');
    }
  }

  String _extractErrorMessage(SupabaseHttpResponse res, String fallback) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final msg = decoded['error_description'] ??
            decoded['msg'] ??
            decoded['message'] ??
            decoded['error'];
        if (msg is String && msg.trim().isNotEmpty) return msg.trim();
      }
    } catch (_) {}
    return fallback;
  }

  /// Registers a new ResQ user in Supabase Auth (triggering free Email OTP when enabled)
  /// and caches/provisions their full profile record.
  Future<SupabaseAuthOutcome> signUp({
    required String fullName,
    required String email,
    String phone = '',
    required String area,
    String emergencyContact = '',
    String bloodGroup = 'Unknown',
    required UserRole role,
    String roleDetail = '',
    required String password,
  }) async {
    final cleanEmail = normalizeLoginEmail(email);
    final cleanName = fullName.trim().isEmpty ? 'ResQ User' : fullName.trim();
    final cleanPhone = phone.trim();
    final cleanArea = area.trim().isEmpty ? 'Thevally, Kollam' : area.trim();
    final cleanEmergency = emergencyContact.trim();
    final cleanBlood = bloodGroup.trim().isEmpty ? 'Unknown' : bloodGroup.trim();
    final cleanRoleDetail = roleDetail.trim();
    final primaryContact = cleanPhone.isNotEmpty ? cleanPhone : cleanEmail;

    final requiresVerification =
        role == UserRole.volunteer ||
        role == UserRole.ngoRelief ||
        role == UserRole.authority;
    final draftProfile = SupabaseUserProfile(
      id: '',
      fullName: cleanName,
      email: cleanEmail,
      phone: cleanPhone,
      contact: primaryContact,
      area: cleanArea,
      emergencyContact: cleanEmergency,
      bloodGroup: cleanBlood,
      role: requiresVerification ? UserRole.citizen : role,
      requestedRole: requiresVerification ? role : null,
      accountStatus:
          requiresVerification ? AccountStatus.pending : AccountStatus.active,
      verificationStatus: requiresVerification ? 'pending' : 'not_required',
      roleDetail: cleanRoleDetail,
    );
    _pendingSignupProfile = draftProfile;

    final res = await _sendRaw(
      'POST',
      _buildUri('/auth/v1/signup'),
      body: {
        'email': cleanEmail,
        'password': password,
        'data': {
          'full_name': cleanName,
          'email': cleanEmail,
          'phone': cleanPhone,
          'contact': primaryContact,
          'area': cleanArea,
          'emergency_contact': cleanEmergency,
          'blood_group': cleanBlood,
          'role': role.key,
          'role_detail': cleanRoleDetail,
        },
      },
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseAuthException(
        _extractErrorMessage(res, 'Sign up failed (${res.statusCode}).'),
        statusCode: res.statusCode,
      );
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw const SupabaseAuthException('Unexpected authentication response. Please try again.');
    }

    final parsedSession = SupabaseSession.fromJson(decoded);
    if (parsedSession.accessToken.isEmpty || parsedSession.userId.isEmpty) {
      // Standard free Supabase Confirm-Email OTP flow: ask user for the email verification code.
      return SupabaseAuthOutcome(
        requiresEmailConfirmation: true,
        pendingEmail: cleanEmail,
        message: 'Enter the verification OTP sent to $cleanEmail',
      );
    }

    await _persistSession(parsedSession);
    final initialProfile = draftProfile.copyWith(
      id: parsedSession.userId,
      emailVerified: true,
    );
    final synced = await _upsertProfile(initialProfile) ?? initialProfile;
    _pendingSignupProfile = null;
    await _persistProfile(synced);

    return SupabaseAuthOutcome(
      session: parsedSession,
      profile: synced,
    );
  }

  /// Verifies the free 6-digit Email OTP code sent by Supabase (`POST /auth/v1/verify`).
  Future<SupabaseAuthOutcome> verifyEmailOtp({
    required String email,
    required String token,
    String type = 'signup',
  }) async {
    final cleanEmail = normalizeLoginEmail(email);
    final cleanToken = token.trim();
    if (cleanToken.length < 6) {
      throw const SupabaseAuthException('Enter the verification code from your email.');
    }

    final res = await _sendRaw(
      'POST',
      _buildUri('/auth/v1/verify'),
      body: {
        'type': type,
        'email': cleanEmail,
        'token': cleanToken,
      },
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseAuthException(
        _extractErrorMessage(res, 'Invalid or expired Email OTP code.'),
        statusCode: res.statusCode,
      );
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw const SupabaseAuthException('Unexpected OTP verification response.');
    }

    final parsedSession = SupabaseSession.fromJson(decoded);
    if (parsedSession.accessToken.isEmpty || parsedSession.userId.isEmpty) {
      throw const SupabaseAuthException('Email verified! Please sign in with your password.');
    }

    await _persistSession(parsedSession);

    final pending = _pendingSignupProfile;
    final meta = _extractUserMeta(decoded);
    final resolvedProfile = (pending != null)
        ? pending.copyWith(id: parsedSession.userId, emailVerified: true)
        : SupabaseUserProfile(
            id: parsedSession.userId,
            fullName: (meta['full_name'] as String? ?? 'ResQ User').trim(),
            email: cleanEmail,
            phone: (meta['phone'] as String? ?? '').trim(),
            contact: (meta['contact'] as String? ?? cleanEmail).trim(),
            area: (meta['area'] as String? ?? 'Thevally, Kollam').trim(),
            emergencyContact: (meta['emergency_contact'] as String? ?? '').trim(),
            bloodGroup: (meta['blood_group'] as String? ?? 'Unknown').trim(),
            role: UserRole.values.firstWhere(
              (r) => r.key == (meta['role'] as String? ?? ''),
              orElse: () => UserRole.citizen,
            ),
            roleDetail: (meta['role_detail'] as String? ?? '').trim(),
            emailVerified: true,
          );

    final synced = await _upsertProfile(resolvedProfile) ?? await fetchProfile() ?? resolvedProfile;
    _pendingSignupProfile = null;
    await _persistProfile(synced);

    return SupabaseAuthOutcome(session: parsedSession, profile: synced);
  }

  /// Resends the free signup Email OTP verification code (`POST /auth/v1/resend`).
  Future<void> resendSignupOtp(String email) async {
    final cleanEmail = normalizeLoginEmail(email);
    final res = await _sendRaw(
      'POST',
      _buildUri('/auth/v1/resend'),
      body: {
        'type': 'signup',
        'email': cleanEmail,
      },
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseAuthException(
        _extractErrorMessage(res, 'Could not resend Email OTP right now.'),
        statusCode: res.statusCode,
      );
    }
  }

  Map<String, dynamic> _extractUserMeta(Map<String, dynamic> decoded) {
    final rawUser = decoded['user'];
    if (rawUser is Map<String, dynamic> &&
        rawUser['user_metadata'] is Map<String, dynamic>) {
      return rawUser['user_metadata'] as Map<String, dynamic>;
    }
    return const <String, dynamic>{};
  }

  /// Authenticates an existing user with Supabase Auth and loads their profile.
  Future<SupabaseAuthOutcome> signIn({
    required String contact,
    required String password,
  }) async {
    final cleanContact = contact.trim();
    final email = normalizeLoginEmail(cleanContact);

    final res = await _sendRaw(
      'POST',
      _buildUri('/auth/v1/token', {'grant_type': 'password'}),
      body: {
        'email': email,
        'password': password,
      },
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseAuthException(
        _extractErrorMessage(res, 'Invalid login credentials.'),
        statusCode: res.statusCode,
      );
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw const SupabaseAuthException('Unexpected login response. Please try again.');
    }

    final parsedSession = SupabaseSession.fromJson(decoded);
    if (parsedSession.accessToken.isEmpty || parsedSession.userId.isEmpty) {
      throw const SupabaseAuthException('Could not start user session. Please try again.');
    }
    await _persistSession(parsedSession);

    SupabaseUserProfile? profile = await fetchProfile();
    if (profile == null) {
      final meta = _extractUserMeta(decoded);
      final fallbackProfile = SupabaseUserProfile(
        id: parsedSession.userId,
        fullName: (meta['full_name'] as String? ?? 'ResQ User').trim(),
        email: (meta['email'] as String? ?? email).trim(),
        phone: (meta['phone'] as String? ?? '').trim(),
        contact: (meta['contact'] as String? ?? cleanContact).trim(),
        area: (meta['area'] as String? ?? 'Thevally, Kollam').trim(),
        emergencyContact: (meta['emergency_contact'] as String? ?? '').trim(),
        bloodGroup: (meta['blood_group'] as String? ?? 'Unknown').trim(),
        role: UserRole.values.firstWhere(
          (r) => r.key == (meta['role'] as String? ?? ''),
          orElse: () => UserRole.citizen,
        ),
        roleDetail: (meta['role_detail'] as String? ?? '').trim(),
        emailVerified: true,
      );
      profile = _profileMissing
          ? await _upsertProfile(fallbackProfile) ?? fallbackProfile
          : fallbackProfile;
    }

    await _persistProfile(profile);
    return SupabaseAuthOutcome(session: parsedSession, profile: profile);
  }

  static const List<String> _optionalSchemaColumns = [
    'requested_role',
    'account_status',
    'verification_status',
    'organization_id',
    'role_detail',
    'avatar_url',
    'emergency_alerts',
    'nearby_alerts',
    'shelter_updates',
    'preferred_language',
    'dark_mode',
  ];

  Map<String, dynamic> _stripUnsupportedColumns(
    Map<String, dynamic> source,
    String responseBody,
  ) {
    final copy = Map<String, dynamic>.from(source);
    for (final col in _optionalSchemaColumns) {
      if (responseBody.contains(col)) {
        copy.remove(col);
      }
    }
    return copy;
  }

  Future<SupabaseUserProfile?> _upsertProfile(SupabaseUserProfile profile) async {
    final active = _session;
    if (active == null) return null;
    try {
      final payload = profile.toJson();
      var res = await _sendAuthorized(
        'POST',
        _buildUri('/rest/v1/profiles'),
        extraHeaders: const {
          'Prefer': 'resolution=merge-duplicates,return=representation',
        },
        body: payload,
      );
      if (res.statusCode == 400) {
        final compatPayload = _stripUnsupportedColumns(payload, res.body);
        if (compatPayload.length != payload.length) {
          res = await _sendAuthorized(
            'POST',
            _buildUri('/rest/v1/profiles'),
            extraHeaders: const {
              'Prefer': 'resolution=merge-duplicates,return=representation',
            },
            body: compatPayload,
          );
        }
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty && decoded.first is Map<String, dynamic>) {
          return SupabaseUserProfile.fromJson(decoded.first as Map<String, dynamic>);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Fetches the currently signed-in user's row from `public.profiles`.
  Future<SupabaseUserProfile?> fetchProfile() async {
    _profileMissing = false;
    final active = _session;
    if (!isConfigured || active == null || active.userId.isEmpty) return null;
    try {
      final res = await _sendAuthorized(
        'GET',
        _buildUri('/rest/v1/profiles', {
          'id': 'eq.${active.userId}',
          'select': '*',
        }),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        _profileMissing = decoded is List && decoded.isEmpty;
        if (decoded is List && decoded.isNotEmpty && decoded.first is Map<String, dynamic>) {
          final loaded = SupabaseUserProfile.fromJson(decoded.first as Map<String, dynamic>);
          await _persistProfile(loaded);
          return loaded;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Uploads a compressed profile avatar image to Supabase Storage (`avatars/<uid>/...`)
  /// and saves the resulting public URL in `public.profiles.avatar_url`.
  Future<String?> uploadAvatarBytes({
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async {
    final active = _session;
    if (!isConfigured || active == null || active.userId.isEmpty || bytes.isEmpty) {
      return null;
    }
    final cleanExt = fileExtension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final ext = cleanExt.isEmpty ? 'jpg' : cleanExt.toLowerCase();
    final objectPath =
        '${active.userId}/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';

    final uploadUri = _buildUri('/storage/v1/object/avatars/$objectPath');
    final res = await _sendAuthorized(
      'POST',
      uploadUri,
      extraHeaders: {
        'Content-Type': contentType,
        'x-upsert': 'true',
      },
      body: bytes,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseAuthException(
        _extractErrorMessage(res, 'Could not upload profile photo (${res.statusCode}).'),
        statusCode: res.statusCode,
      );
    }

    final publicUrl = _buildUri('/storage/v1/object/public/avatars/$objectPath').toString();
    await syncProfile(avatarUrl: publicUrl);
    if (_cachedProfile?.avatarUrl != publicUrl) {
      throw const SupabaseAuthException('Photo uploaded, but profile was not updated.');
    }
    return publicUrl;
  }

  /// Submits a Volunteer, NGO, or Authority verification application to
  /// `public.role_verification_requests` instead of mutating `profiles.role`.
  Future<bool> submitRoleVerificationRequest({
    required UserRole requestedRole,
    required String organizationName,
    String jurisdictionOrRegNo = '',
    String supportingNotes = '',
  }) async {
    if (requestedRole != UserRole.volunteer &&
        requestedRole != UserRole.ngoRelief &&
        requestedRole != UserRole.authority) {
      return false;
    }
    final active = _session;
    if (!isConfigured || active == null || active.userId.isEmpty) {
      return false;
    }

    try {
      final res = await _sendAuthorized(
        'POST',
        _buildUri('/rest/v1/role_verification_requests'),
        extraHeaders: const {'Prefer': 'return=representation'},
        body: {
          'user_id': active.userId,
          'requested_role': requestedRole.key,
          'organization_name': organizationName.trim(),
          'jurisdiction_or_reg_no': jurisdictionOrRegNo.trim(),
          'supporting_notes': supportingNotes.trim(),
          'status': 'pending',
        },
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        if (_cachedProfile != null) {
          await _persistProfile(
            _cachedProfile!.copyWith(
              requestedRole: requestedRole,
              accountStatus: AccountStatus.pending,
              verificationStatus: 'pending',
            ),
          );
        }
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Trusted Authority RPC: reviews a pending Volunteer/NGO/Authority application.
  Future<bool> reviewRoleVerificationRequest({
    required String requestId,
    required bool approve,
    String reviewerNote = '',
    String organizationName = '',
  }) async {
    final active = _session;
    if (!isConfigured || active == null || active.userId.isEmpty) return false;
    try {
      final res = await _sendAuthorized(
        'POST',
        _buildUri('/rest/v1/rpc/approve_role_verification'),
        body: {
          'p_request_id': requestId,
          'p_approve': approve,
          'p_reviewer_note': reviewerNote,
          'p_organization_name': organizationName,
        },
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {}
    return false;
  }

  /// Trusted Authority RPC: updates another user's `account_status` (e.g. suspend/reactivate).
  Future<bool> setUserAccountStatus({
    required String targetUserId,
    required AccountStatus status,
    String reason = '',
  }) async {
    final active = _session;
    if (!isConfigured || active == null || active.userId.isEmpty) return false;
    try {
      final res = await _sendAuthorized(
        'POST',
        _buildUri('/rest/v1/rpc/set_user_account_status'),
        body: {
          'p_target_user_id': targetUserId,
          'p_status': status.key,
          'p_reason': reason,
        },
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {}
    return false;
  }

  /// Fetches immutable audit logs (enforced server-side by Authority-only RLS).
  Future<List<Map<String, dynamic>>> fetchAuditLogs({int limit = 25}) async {
    final active = _session;
    if (!isConfigured || active == null || active.userId.isEmpty) return const [];
    try {
      final res = await _sendAuthorized(
        'GET',
        _buildUri('/rest/v1/audit_logs', {
          'select': '*',
          'order': 'created_at.desc',
          'limit': '$limit',
        }),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          return decoded.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (_) {}
    return const [];
  }

  /// Pushes safe profile preferences to `public.profiles`.
  /// Never sends `role`, `account_status`, `verification_status`, `organization_id`,
  /// or `email_verified` — those are server-controlled and blocked by DB triggers.
  Future<bool> syncProfile({
    String? fullName,
    String? phone,
    String? area,
    String? emergencyContact,
    String? bloodGroup,
    String? roleDetail,
    String? avatarUrl,
    bool? locationSharing,
    bool? emergencyAlerts,
    bool? nearbyAlerts,
    bool? shelterUpdates,
    String? preferredLanguage,
    bool? darkMode,
    bool? offlineData,
  }) async {
    final active = _session;
    if (!isConfigured || active == null || active.userId.isEmpty) return false;

    final updates = <String, dynamic>{
      if (fullName != null && fullName.trim().isNotEmpty) 'full_name': fullName.trim(),
      if (phone != null) 'phone': phone.trim(),
      if (phone != null && phone.trim().isNotEmpty) 'contact': phone.trim(),
      if (area != null && area.trim().isNotEmpty) 'area': area.trim(),
      if (emergencyContact != null) 'emergency_contact': emergencyContact.trim(),
      if (bloodGroup != null && bloodGroup.trim().isNotEmpty) 'blood_group': bloodGroup.trim(),
      if (roleDetail != null) 'role_detail': roleDetail.trim(),
      if (avatarUrl != null) 'avatar_url': avatarUrl.trim(),
      'location_sharing': ?locationSharing,
      'emergency_alerts': ?emergencyAlerts,
      'nearby_alerts': ?nearbyAlerts,
      'shelter_updates': ?shelterUpdates,
      if (preferredLanguage != null && preferredLanguage.trim().isNotEmpty)
        'preferred_language': preferredLanguage.trim(),
      'dark_mode': ?darkMode,
      'offline_data': ?offlineData,
    };
    if (updates.isEmpty) return true;

    try {
      var res = await _sendAuthorized(
        'PATCH',
        _buildUri('/rest/v1/profiles', {'id': 'eq.${active.userId}'}),
        extraHeaders: const {'Prefer': 'return=representation'},
        body: updates,
      );
      if (res.statusCode == 400) {
        final compatUpdates = _stripUnsupportedColumns(updates, res.body);
        if (compatUpdates.isEmpty) return true;
        if (compatUpdates.length != updates.length) {
          res = await _sendAuthorized(
            'PATCH',
            _buildUri('/rest/v1/profiles', {'id': 'eq.${active.userId}'}),
            extraHeaders: const {'Prefer': 'return=representation'},
            body: compatUpdates,
          );
        }
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty && decoded.first is Map<String, dynamic>) {
          await _persistProfile(
            SupabaseUserProfile.fromJson(decoded.first as Map<String, dynamic>),
          );
        }
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Sends a password recovery email via Supabase Auth.
  Future<void> sendPasswordReset(String contact) async {
    final email = normalizeLoginEmail(contact);
    final res = await _sendRaw(
      'POST',
      _buildUri('/auth/v1/recover'),
      body: {'email': email},
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SupabaseAuthException(
        _extractErrorMessage(res, 'Could not send reset email.'),
        statusCode: res.statusCode,
      );
    }
  }

  /// Executes an authenticated Supabase REST/RPC request, transparently refreshing
  /// expired access tokens when possible.
  Future<SupabaseHttpResponse> sendAuthenticatedRest(
    String method,
    String path, {
    Map<String, String>? queryParameters,
    Map<String, String>? extraHeaders,
    Object? body,
  }) {
    return _sendAuthorized(
      method,
      _buildUri(path, queryParameters),
      extraHeaders: extraHeaders,
      body: body,
    );
  }

  Future<SupabaseHttpResponse> _sendAuthorized(
    String method,
    Uri uri, {
    Map<String, String>? extraHeaders,
    Object? body,
  }) async {
    var current = _session;
    if (current == null) {
      throw const SupabaseAuthException('Not signed in.');
    }
    if (current.isExpired && current.refreshToken.isNotEmpty) {
      await refreshAccessToken();
      current = _session;
      if (current == null) {
        throw const SupabaseAuthException('Session expired. Please sign in again.');
      }
    }
    var res = await _sendRaw(
      method,
      uri,
      extraHeaders: extraHeaders,
      body: body,
      bearerToken: current.accessToken,
    );
    if (res.statusCode == 401 && current.refreshToken.isNotEmpty) {
      final refreshed = await refreshAccessToken();
      if (refreshed != null && refreshed.isNotEmpty) {
        res = await _sendRaw(
          method,
          uri,
          extraHeaders: extraHeaders,
          body: body,
          bearerToken: refreshed,
        );
      }
    }
    return res;
  }

  /// Signs out cleanly on Supabase (best-effort) and clears cached tokens.
  Future<void> signOut() async {
    final active = _session;
    if (isConfigured && active != null && active.accessToken.isNotEmpty) {
      try {
        await _sendRaw(
          'POST',
          _buildUri('/auth/v1/logout'),
          bearerToken: active.accessToken,
        );
      } catch (_) {}
    }
    await clearTokens();
  }

  @override
  Future<String?> getAccessToken() async => _session?.accessToken;

  @override
  Future<String?> refreshAccessToken() =>
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<String?> _doRefresh() async {
    final current = _session;
    if (!isConfigured || current == null || current.refreshToken.isEmpty) {
      return null;
    }
    try {
      final res = await _sendRaw(
        'POST',
        _buildUri('/auth/v1/token', {'grant_type': 'refresh_token'}),
        body: {'refresh_token': current.refreshToken},
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          final updated = SupabaseSession.fromJson(decoded);
          if (updated.accessToken.isNotEmpty) {
            final preserved = SupabaseSession(
              accessToken: updated.accessToken,
              refreshToken: updated.refreshToken.isNotEmpty
                  ? updated.refreshToken
                  : current.refreshToken,
              userId: updated.userId.isNotEmpty ? updated.userId : current.userId,
              email: updated.email.isNotEmpty ? updated.email : current.email,
              expiresAtEpochSeconds: updated.expiresAtEpochSeconds,
            );
            await _persistSession(preserved);
            return preserved.accessToken;
          }
        }
      } else if (res.statusCode == 400 || res.statusCode == 401) {
        await clearTokens();
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<void> clearTokens() async {
    _pendingSignupProfile = null;
    await _persistSession(null);
    await _persistProfile(null);
  }
}
