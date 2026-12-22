import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// User roles supported in ResQ Kerala.
enum UserRole {
  citizen('Citizen', 'citizen', Icons.person_outline_rounded, 'Flood alerts, shelters & SOS'),
  volunteer('Volunteer', 'volunteer', Icons.volunteer_activism_outlined, 'Field tasks, skills & rapid aid'),
  ngoRelief('NGO / Relief', 'ngo', Icons.handshake_outlined, 'Camp supplies & team dispatch'),
  authority('Authority', 'authority', Icons.admin_panel_settings_outlined, 'KSDMA command, incidents & camps'),
  donor('Donor', 'donor', Icons.favorite_outline_rounded, 'Verified relief fund contributions');

  final String label;
  final String key;
  final IconData icon;
  final String summary;
  const UserRole(this.label, this.key, this.icon, this.summary);
}

enum RiskLevel { low, medium, high }

enum VerificationStatus { verified, community, unverified, rejected }

enum MockViewState { normal, loading, empty, error }

class FloodRiskInfo {
  final RiskLevel level;
  final String areaName;
  final String tag;
  final String description;
  final String updatedAt;
  final String disclaimer;

  const FloodRiskInfo({
    required this.level,
    required this.areaName,
    required this.tag,
    required this.description,
    required this.updatedAt,
    this.disclaimer = 'AI-assisted classification, not an exact prediction',
  });
}

enum IncidentType {
  flood('Flood', Icons.water_drop_rounded),
  roadBlock('Road Block', Icons.block_rounded),
  structuralCollapse('Structural Collapse', Icons.domain_disabled_rounded),
  rescueNeed('Rescue Need', Icons.sos_rounded);

  final String label;
  final IconData icon;
  const IncidentType(this.label, this.icon);
}

class PhotoGeoTag {
  final double latitude;
  final double longitude;
  final String locality;
  final DateTime capturedAt;
  final bool isGpsVerified;

  const PhotoGeoTag({
    required this.latitude,
    required this.longitude,
    required this.locality,
    required this.capturedAt,
    this.isGpsVerified = true,
  });

  String get formattedCoordinates {
    final latDir = latitude >= 0 ? 'N' : 'S';
    final lngDir = longitude >= 0 ? 'E' : 'W';
    return '${latitude.abs().toStringAsFixed(5)}° $latDir, ${longitude.abs().toStringAsFixed(5)}° $lngDir';
  }

  String get formattedTimestamp {
    final y = capturedAt.year.toString().padLeft(4, '0');
    final m = capturedAt.month.toString().padLeft(2, '0');
    final d = capturedAt.day.toString().padLeft(2, '0');
    final hh = capturedAt.hour.toString().padLeft(2, '0');
    final mm = capturedAt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'lat': latitude,
      'lng': longitude,
      'locality': locality,
      'capturedAt': capturedAt.toIso8601String(),
      'isGpsVerified': isGpsVerified,
    };
  }

  factory PhotoGeoTag.fromJson(Map<String, dynamic> json) {
    return PhotoGeoTag(
      latitude: (json['lat'] as num?)?.toDouble() ?? 8.8932,
      longitude: (json['lng'] as num?)?.toDouble() ?? 76.6141,
      locality: json['locality'] as String? ?? 'Kollam, Kerala',
      capturedAt: DateTime.tryParse(json['capturedAt'] as String? ?? '') ?? DateTime.now(),
      isGpsVerified: json['isGpsVerified'] as bool? ?? true,
    );
  }
}

class IncidentItem {
  final String id;
  final IncidentType type;
  final String title;
  final String area;
  final String description;
  final String timestamp;
  final LatLng location;
  final VerificationStatus verification;
  final bool savedOffline;
  final String status;
  final String? assignedTeam;
  final String? photoPath;
  final PhotoGeoTag? photoGeoTag;
  final String? clientRequestId;
  final String? reporterId;
  final List<String> imagePaths;
  final String? rejectionReason;
  final String? resolutionNote;
  final String? syncError;
  final DateTime? clientCreatedAt;

  const IncidentItem({
    required this.id,
    required this.type,
    required this.title,
    required this.area,
    required this.description,
    required this.timestamp,
    required this.location,
    this.verification = VerificationStatus.community,
    this.savedOffline = false,
    this.status = 'Active',
    this.assignedTeam,
    this.photoPath,
    this.photoGeoTag,
    this.clientRequestId,
    this.reporterId,
    this.imagePaths = const [],
    this.rejectionReason,
    this.resolutionNote,
    this.syncError,
    this.clientCreatedAt,
  });

  bool get isVerified => verification == VerificationStatus.verified;
  bool get isPublicVerified =>
      verification == VerificationStatus.verified &&
      status.toLowerCase() != 'rejected';

  IncidentItem copyWith({
    String? id,
    String? status,
    VerificationStatus? verification,
    bool? savedOffline,
    String? assignedTeam,
    String? photoPath,
    PhotoGeoTag? photoGeoTag,
    String? clientRequestId,
    String? reporterId,
    List<String>? imagePaths,
    String? rejectionReason,
    String? resolutionNote,
    String? syncError,
    bool clearSyncError = false,
    DateTime? clientCreatedAt,
  }) {
    return IncidentItem(
      id: id ?? this.id,
      type: type,
      title: title,
      area: area,
      description: description,
      timestamp: timestamp,
      location: location,
      verification: verification ?? this.verification,
      savedOffline: savedOffline ?? this.savedOffline,
      status: status ?? this.status,
      assignedTeam: assignedTeam ?? this.assignedTeam,
      photoPath: photoPath ?? this.photoPath,
      photoGeoTag: photoGeoTag ?? this.photoGeoTag,
      clientRequestId: clientRequestId ?? this.clientRequestId,
      reporterId: reporterId ?? this.reporterId,
      imagePaths: imagePaths ?? this.imagePaths,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      resolutionNote: resolutionNote ?? this.resolutionNote,
      syncError: clearSyncError ? null : (syncError ?? this.syncError),
      clientCreatedAt: clientCreatedAt ?? this.clientCreatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'type': type.name,
      'title': title,
      'area': area,
      'description': description,
      'timestamp': timestamp,
      'lat': location.latitude,
      'lng': location.longitude,
      'verification': verification.name,
      'savedOffline': savedOffline,
      'status': status,
      'assignedTeam': assignedTeam,
      'photoPath': photoPath,
      'photoGeoTag': photoGeoTag?.toJson(),
      'clientRequestId': clientRequestId,
      'reporterId': reporterId,
      'imagePaths': imagePaths,
      'rejectionReason': rejectionReason,
      'resolutionNote': resolutionNote,
      'syncError': syncError,
      'clientCreatedAt': clientCreatedAt?.toUtc().toIso8601String(),
    };
  }

  factory IncidentItem.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? IncidentType.flood.name;
    final verName = json['verification'] as String? ?? VerificationStatus.community.name;
    final rawGeoTag = json['photoGeoTag'];
    final rawImagePaths = json['imagePaths'];
    return IncidentItem(
      id: json['id'] as String? ?? '',
      type: IncidentType.values.firstWhere(
        (t) => t.name == typeName,
        orElse: () => IncidentType.flood,
      ),
      title: json['title'] as String? ?? '',
      area: json['area'] as String? ?? '',
      description: json['description'] as String? ?? '',
      timestamp: json['timestamp'] as String? ?? '',
      location: LatLng(
        (json['lat'] as num?)?.toDouble() ?? 8.8932,
        (json['lng'] as num?)?.toDouble() ?? 76.6141,
      ),
      verification: VerificationStatus.values.firstWhere(
        (v) => v.name == verName,
        orElse: () => VerificationStatus.community,
      ),
      savedOffline: json['savedOffline'] as bool? ?? false,
      status: json['status'] as String? ?? 'Active',
      assignedTeam: json['assignedTeam'] as String?,
      photoPath: json['photoPath'] as String?,
      photoGeoTag: rawGeoTag is Map<String, dynamic>
          ? PhotoGeoTag.fromJson(rawGeoTag)
          : rawGeoTag is Map
              ? PhotoGeoTag.fromJson(Map<String, dynamic>.from(rawGeoTag))
              : null,
      clientRequestId: json['clientRequestId'] as String?,
      reporterId: json['reporterId'] as String?,
      imagePaths: rawImagePaths is List
          ? rawImagePaths.map((e) => e.toString()).toList()
          : const [],
      rejectionReason: json['rejectionReason'] as String?,
      resolutionNote: json['resolutionNote'] as String?,
      syncError: json['syncError'] as String?,
      clientCreatedAt:
          DateTime.tryParse(json['clientCreatedAt'] as String? ?? '')?.toUtc(),
    );
  }

  factory IncidentItem.fromServerRow(
    Map<String, dynamic> row, {
    IncidentItem? localFallback,
  }) {
    final serverId = (row['id'] as String? ?? '').trim();
    final typeName = (row['type'] as String? ?? IncidentType.flood.name).trim();
    final verName =
        (row['verification_status'] as String? ?? VerificationStatus.unverified.name)
            .trim();
    final rawPaths = row['image_paths'];
    final paths = rawPaths is List
        ? rawPaths.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : (localFallback?.imagePaths ?? const <String>[]);
    final rawGeo = row['geotag_meta'];
    final createdRaw =
        row['client_created_at'] as String? ?? row['created_at'] as String?;
    final parsedCreated = DateTime.tryParse(createdRaw ?? '')?.toUtc();

    return IncidentItem(
      id: serverId.isNotEmpty ? serverId : (localFallback?.id ?? ''),
      type: IncidentType.values.firstWhere(
        (t) => t.name == typeName,
        orElse: () => localFallback?.type ?? IncidentType.flood,
      ),
      title: (row['title'] as String? ?? localFallback?.title ?? 'Field Incident')
          .trim(),
      area: (row['area'] as String? ?? localFallback?.area ?? 'Kollam, Kerala')
          .trim(),
      description:
          (row['description'] as String? ?? localFallback?.description ?? '').trim(),
      timestamp: parsedCreated != null
          ? parsedCreated.toLocal().toString().substring(0, 16)
          : (localFallback?.timestamp ?? 'Just now'),
      location: LatLng(
        (row['latitude'] as num?)?.toDouble() ??
            localFallback?.location.latitude ??
            8.8932,
        (row['longitude'] as num?)?.toDouble() ??
            localFallback?.location.longitude ??
            76.6141,
      ),
      verification: VerificationStatus.values.firstWhere(
        (v) => v.name == verName,
        orElse: () => VerificationStatus.unverified,
      ),
      savedOffline: false,
      status: (row['status'] as String? ?? 'Submitted').trim(),
      assignedTeam: (row['assigned_team'] as String?)?.trim().isNotEmpty == true
          ? (row['assigned_team'] as String).trim()
          : null,
      photoPath: localFallback?.photoPath,
      photoGeoTag: rawGeo is Map<String, dynamic>
          ? PhotoGeoTag.fromJson(rawGeo)
          : (rawGeo is Map
              ? PhotoGeoTag.fromJson(Map<String, dynamic>.from(rawGeo))
              : localFallback?.photoGeoTag),
      clientRequestId: (row['client_request_id'] as String?)?.trim().isNotEmpty == true
          ? (row['client_request_id'] as String).trim()
          : localFallback?.clientRequestId,
      reporterId: (row['reporter_id'] as String?)?.trim() ??
          localFallback?.reporterId,
      imagePaths: paths,
      rejectionReason: (row['rejected_reason'] as String?)?.trim(),
      resolutionNote: (row['resolution_note'] as String?)?.trim(),
      syncError: null,
      clientCreatedAt: parsedCreated ?? localFallback?.clientCreatedAt,
    );
  }
}

enum ShelterAvailability { open, fillingFast, full, closed, standby }

class ShelterInfo {
  final String id;
  final String name;
  final String description;
  final String address;
  final String district;
  final String distanceText;
  final double distanceKm;
  final int currentOccupancy;
  final int maxCapacity;
  final LatLng location;
  final List<String> amenities;
  final List<String> resources;
  final bool hasMedical;
  final bool petsAllowed;
  final VerificationStatus verification;
  final String operationalStatus;
  final bool isActive;
  final String phone;
  final String contactName;
  final String intakeNote;
  final String criticalNote;
  final DateTime? updatedAt;
  final bool isFromCache;
  final bool isLiveSynced;

  const ShelterInfo({
    required this.id,
    required this.name,
    this.description = '',
    required this.address,
    this.district = 'Kollam',
    required this.distanceText,
    required this.distanceKm,
    required this.currentOccupancy,
    required this.maxCapacity,
    required this.location,
    required this.amenities,
    this.resources = const [],
    this.hasMedical = false,
    this.petsAllowed = false,
    this.verification = VerificationStatus.verified,
    this.operationalStatus = 'open',
    this.isActive = true,
    required this.phone,
    this.contactName = '',
    required this.intakeNote,
    this.criticalNote = 'Enter via North Gate; carry ID if available.',
    this.updatedAt,
    this.isFromCache = false,
    this.isLiveSynced = false,
  });

  double get ratio => maxCapacity <= 0 ? 0 : (currentOccupancy / maxCapacity).clamp(0.0, 1.0);

  ShelterAvailability get availability {
    final normalized = operationalStatus.trim().toLowerCase();
    if (!isActive || normalized == 'closed') return ShelterAvailability.closed;
    if (normalized == 'standby') return ShelterAvailability.standby;
    if (normalized == 'full' || ratio >= 0.98) return ShelterAvailability.full;
    if (normalized == 'filling_fast' || ratio >= 0.78) {
      return ShelterAvailability.fillingFast;
    }
    return ShelterAvailability.open;
  }

  ShelterInfo copyWith({
    String? name,
    String? description,
    String? address,
    String? district,
    int? currentOccupancy,
    int? maxCapacity,
    String? distanceText,
    double? distanceKm,
    List<String>? amenities,
    List<String>? resources,
    bool? hasMedical,
    bool? petsAllowed,
    String? operationalStatus,
    bool? isActive,
    String? phone,
    String? contactName,
    String? intakeNote,
    String? criticalNote,
    DateTime? updatedAt,
    bool? isFromCache,
    bool? isLiveSynced,
  }) {
    return ShelterInfo(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      address: address ?? this.address,
      district: district ?? this.district,
      distanceText: distanceText ?? this.distanceText,
      distanceKm: distanceKm ?? this.distanceKm,
      currentOccupancy: currentOccupancy ?? this.currentOccupancy,
      maxCapacity: maxCapacity ?? this.maxCapacity,
      location: location,
      amenities: amenities ?? this.amenities,
      resources: resources ?? this.resources,
      hasMedical: hasMedical ?? this.hasMedical,
      petsAllowed: petsAllowed ?? this.petsAllowed,
      verification: verification,
      operationalStatus: operationalStatus ?? this.operationalStatus,
      isActive: isActive ?? this.isActive,
      phone: phone ?? this.phone,
      contactName: contactName ?? this.contactName,
      intakeNote: intakeNote ?? this.intakeNote,
      criticalNote: criticalNote ?? this.criticalNote,
      updatedAt: updatedAt ?? this.updatedAt,
      isFromCache: isFromCache ?? this.isFromCache,
      isLiveSynced: isLiveSynced ?? this.isLiveSynced,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'description': description,
      'address': address,
      'district': district,
      'distanceText': distanceText,
      'distanceKm': distanceKm,
      'currentOccupancy': currentOccupancy,
      'maxCapacity': maxCapacity,
      'lat': location.latitude,
      'lng': location.longitude,
      'amenities': amenities,
      'resources': resources,
      'hasMedical': hasMedical,
      'petsAllowed': petsAllowed,
      'verification': verification.name,
      'operationalStatus': operationalStatus,
      'isActive': isActive,
      'phone': phone,
      'contactName': contactName,
      'intakeNote': intakeNote,
      'criticalNote': criticalNote,
      'updatedAt': updatedAt?.toUtc().toIso8601String(),
    };
  }

  factory ShelterInfo.fromJson(
    Map<String, dynamic> json, {
    bool isFromCache = true,
  }) {
    final verName = json['verification'] as String? ?? VerificationStatus.verified.name;
    final rawAmenities = json['amenities'];
    final rawResources = json['resources'];
    return ShelterInfo(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      address: json['address'] as String? ?? '',
      district: json['district'] as String? ?? 'Kollam',
      distanceText: json['distanceText'] as String? ?? '—',
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0.0,
      currentOccupancy: (json['currentOccupancy'] as num?)?.toInt() ?? 0,
      maxCapacity: (json['maxCapacity'] as num?)?.toInt() ?? 100,
      location: LatLng(
        (json['lat'] as num?)?.toDouble() ?? 8.8932,
        (json['lng'] as num?)?.toDouble() ?? 76.6141,
      ),
      amenities: rawAmenities is List
          ? rawAmenities.map((e) => e.toString()).toList(growable: false)
          : const [],
      resources: rawResources is List
          ? rawResources.map((e) => e.toString()).toList(growable: false)
          : const [],
      hasMedical: json['hasMedical'] as bool? ?? false,
      petsAllowed: json['petsAllowed'] as bool? ?? false,
      verification: VerificationStatus.values.firstWhere(
        (v) => v.name == verName,
        orElse: () => VerificationStatus.verified,
      ),
      operationalStatus: json['operationalStatus'] as String? ?? 'open',
      isActive: json['isActive'] as bool? ?? true,
      phone: json['phone'] as String? ?? '',
      contactName: json['contactName'] as String? ?? '',
      intakeNote: json['intakeNote'] as String? ?? '24/7 emergency intake',
      criticalNote: json['criticalNote'] as String? ?? '',
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toUtc(),
      isFromCache: isFromCache,
      isLiveSynced: !isFromCache,
    );
  }

  factory ShelterInfo.fromServerRow(
    Map<String, dynamic> row, {
    LatLng? userLocation,
    bool isFromCache = false,
  }) {
    final lat = (row['latitude'] as num?)?.toDouble() ?? 8.8932;
    final lng = (row['longitude'] as num?)?.toDouble() ?? 76.6141;
    final coords = LatLng(lat, lng);
    final serverDistance = (row['distance_km'] as num?)?.toDouble();
    final computedKm = serverDistance ??
        (userLocation != null
            ? (const Distance().as(LengthUnit.Meter, userLocation, coords) / 1000.0)
            : 0.0);
    final distLabel = (serverDistance != null || userLocation != null)
        ? '${computedKm.toStringAsFixed(1)} km'
        : '—';

    final rawAmenities = row['amenities'];
    final amenities = rawAmenities is List
        ? rawAmenities.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList()
        : const <String>[];
    final rawResources = row['resources'];
    final resources = rawResources is List
        ? rawResources.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList()
        : const <String>[];
    final verStr = (row['verification_status'] as String? ?? 'verified').trim();

    return ShelterInfo(
      id: (row['id'] as String? ?? '').trim(),
      name: (row['name'] as String? ?? 'Relief Camp').trim(),
      description: (row['description'] as String? ?? '').trim(),
      address: (row['address'] as String? ?? 'Kollam').trim(),
      district: (row['district'] as String? ?? 'Kollam').trim(),
      distanceText: distLabel,
      distanceKm: computedKm,
      currentOccupancy: (row['current_occupancy'] as num?)?.toInt() ?? 0,
      maxCapacity: (row['max_capacity'] as num?)?.toInt() ?? 100,
      location: coords,
      amenities: amenities,
      resources: resources,
      hasMedical: row['has_medical'] as bool? ?? false,
      petsAllowed: row['pets_allowed'] as bool? ?? false,
      verification: VerificationStatus.values.firstWhere(
        (v) => v.name == verStr,
        orElse: () => VerificationStatus.verified,
      ),
      operationalStatus: (row['operational_status'] as String? ?? 'open').trim(),
      isActive: row['is_active'] as bool? ?? true,
      phone: (row['phone'] as String? ?? '').trim(),
      contactName: (row['contact_name'] as String? ?? '').trim(),
      intakeNote: (row['intake_note'] as String? ?? '').trim().isEmpty
          ? '24/7 emergency intake • Bring ID if available'
          : (row['intake_note'] as String).trim(),
      criticalNote: (row['critical_note'] as String? ?? '').trim(),
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? '')?.toUtc(),
      isFromCache: isFromCache,
      isLiveSynced: !isFromCache,
    );
  }
}

enum AlertSeverity { high, medium, low }

class AlertNotice {
  final String id;
  final String title;
  final String description;
  final String area;
  final String timestamp;
  final AlertSeverity severity;
  final String source;
  final VerificationStatus verification;
  final String category;
  final String district;
  final String publicationStatus;
  final DateTime? expiresAt;
  final DateTime? cancelledAt;
  final String cancellationReason;

  const AlertNotice({
    required this.id,
    required this.title,
    required this.description,
    required this.area,
    required this.timestamp,
    required this.severity,
    required this.source,
    this.verification = VerificationStatus.verified,
    this.category = 'general',
    this.district = '',
    this.publicationStatus = 'published',
    this.expiresAt,
    this.cancelledAt,
    this.cancellationReason = '',
  });

  bool get isCancelled => publicationStatus == 'cancelled' || cancelledAt != null;
  bool get isExpired =>
      publicationStatus == 'expired' ||
      (expiresAt != null && expiresAt!.isBefore(DateTime.now().toUtc()));

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'area': area,
        'timestamp': timestamp,
        'severity': severity.name,
        'source': source,
        'verification': verification.name,
        'category': category,
        'district': district,
        'publicationStatus': publicationStatus,
        'expiresAt': expiresAt?.toUtc().toIso8601String(),
        'cancelledAt': cancelledAt?.toUtc().toIso8601String(),
        'cancellationReason': cancellationReason,
      };

  factory AlertNotice.fromJson(Map<String, dynamic> json) {
    final sevName = (json['severity'] as String? ?? 'medium').toLowerCase();
    return AlertNotice(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      area: json['area'] as String? ?? '',
      timestamp: json['timestamp'] as String? ?? '',
      severity: _parseSeverity(sevName),
      source: json['source'] as String? ?? 'KSDMA',
      category: json['category'] as String? ?? 'general',
      district: json['district'] as String? ?? '',
      publicationStatus: json['publicationStatus'] as String? ?? 'published',
      expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? '')?.toUtc(),
      cancelledAt: DateTime.tryParse(json['cancelledAt'] as String? ?? '')?.toUtc(),
      cancellationReason: json['cancellationReason'] as String? ?? '',
    );
  }

  factory AlertNotice.fromServerRow(Map<String, dynamic> row) {
    final sevName = (row['severity'] as String? ?? 'warning').toLowerCase();
    final created = DateTime.tryParse(
      row['published_at'] as String? ?? row['created_at'] as String? ?? '',
    )?.toUtc();
    return AlertNotice(
      id: (row['id'] as String? ?? '').trim(),
      title: (row['title'] as String? ?? '').trim(),
      description: (row['description'] as String? ?? '').trim(),
      area: (row['area'] as String? ?? '').trim(),
      timestamp: created != null
          ? created.toLocal().toString().substring(0, 16)
          : 'Just now',
      severity: _parseSeverity(sevName),
      source: (row['issuing_authority'] as String? ?? row['source'] as String? ?? 'KSDMA').trim(),
      category: (row['category'] as String? ?? 'general').trim(),
      district: (row['district'] as String? ?? '').trim(),
      publicationStatus: (row['publication_status'] as String? ?? 'published').trim(),
      expiresAt: DateTime.tryParse(row['expires_at'] as String? ?? '')?.toUtc(),
      cancelledAt: DateTime.tryParse(row['cancelled_at'] as String? ?? '')?.toUtc(),
      cancellationReason: (row['cancellation_reason'] as String? ?? '').trim(),
    );
  }

  static AlertSeverity _parseSeverity(String raw) {
    return switch (raw) {
      'critical' || 'severe' || 'high' => AlertSeverity.high,
      'warning' || 'medium' => AlertSeverity.medium,
      _ => AlertSeverity.low,
    };
  }
}

class VolunteerTask {
  final String id;
  final String title;
  final String area;
  final String skillRequired;
  final RiskLevel urgency;
  final String eta;
  final bool accepted;
  final String? assignedVolunteer;

  const VolunteerTask({
    required this.id,
    required this.title,
    required this.area,
    required this.skillRequired,
    required this.urgency,
    required this.eta,
    this.accepted = false,
    this.assignedVolunteer,
  });

  VolunteerTask copyWith({bool? accepted, String? assignedVolunteer}) {
    return VolunteerTask(
      id: id,
      title: title,
      area: area,
      skillRequired: skillRequired,
      urgency: urgency,
      eta: eta,
      accepted: accepted ?? this.accepted,
      assignedVolunteer: assignedVolunteer ?? this.assignedVolunteer,
    );
  }
}

class SafetyGuide {
  final String id;
  final String category;
  final String title;
  final String summary;
  final List<String> steps;
  final String verifiedBy;
  final IconData icon;

  const SafetyGuide({
    required this.id,
    required this.category,
    required this.title,
    required this.summary,
    required this.steps,
    required this.verifiedBy,
    required this.icon,
  });
}

class DonationCampaign {
  final String id;
  final String title;
  final String organizer;
  final String district;
  final int raisedInr;
  final int goalInr;
  final int donorsCount;
  final VerificationStatus verification;
  final String lastAuditDate;
  final String auditNote;
  final List<String> fundBreakdown;

  const DonationCampaign({
    required this.id,
    required this.title,
    required this.organizer,
    required this.district,
    required this.raisedInr,
    required this.goalInr,
    required this.donorsCount,
    this.verification = VerificationStatus.verified,
    required this.lastAuditDate,
    required this.auditNote,
    required this.fundBreakdown,
  });

  double get progress => goalInr == 0 ? 0 : (raisedInr / goalInr).clamp(0.0, 1.0);

  DonationCampaign copyWith({int? raisedInr, int? donorsCount}) {
    return DonationCampaign(
      id: id,
      title: title,
      organizer: organizer,
      district: district,
      raisedInr: raisedInr ?? this.raisedInr,
      goalInr: goalInr,
      donorsCount: donorsCount ?? this.donorsCount,
      verification: verification,
      lastAuditDate: lastAuditDate,
      auditNote: auditNote,
      fundBreakdown: fundBreakdown,
    );
  }
}

class RiskZonePolygon {
  final String id;
  final String name;
  final RiskLevel level;
  final List<LatLng> points;
  final String advisory;

  const RiskZonePolygon({
    required this.id,
    required this.name,
    required this.level,
    required this.points,
    required this.advisory,
  });
}

class SosHotline {
  final String title;
  final String number;
  final String subtitle;
  final IconData icon;

  const SosHotline({
    required this.title,
    required this.number,
    required this.subtitle,
    required this.icon,
  });
}

class RouteStep {
  final String instruction;
  final String roadName;
  final int distanceMeters;
  final IconData icon;
  final LatLng waypoint;

  const RouteStep({
    required this.instruction,
    required this.roadName,
    required this.distanceMeters,
    required this.icon,
    required this.waypoint,
  });
}

class RoadRoute {
  final String shelterId;
  final List<LatLng> polyline;
  final List<RouteStep> steps;
  final String avoidanceNote;

  const RoadRoute({
    required this.shelterId,
    required this.polyline,
    required this.steps,
    required this.avoidanceNote,
  });
}
