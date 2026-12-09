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

enum VerificationStatus { verified, community, unverified }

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
  });

  bool get isVerified => verification == VerificationStatus.verified;

  IncidentItem copyWith({
    String? status,
    VerificationStatus? verification,
    bool? savedOffline,
    String? assignedTeam,
    String? photoPath,
    PhotoGeoTag? photoGeoTag,
  }) {
    return IncidentItem(
      id: id,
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
    };
  }

  factory IncidentItem.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? IncidentType.flood.name;
    final verName = json['verification'] as String? ?? VerificationStatus.community.name;
    final rawGeoTag = json['photoGeoTag'];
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
    );
  }
}

enum ShelterAvailability { open, fillingFast, full }

class ShelterInfo {
  final String id;
  final String name;
  final String address;
  final String distanceText;
  final double distanceKm;
  final int currentOccupancy;
  final int maxCapacity;
  final LatLng location;
  final List<String> amenities;
  final bool hasMedical;
  final bool petsAllowed;
  final VerificationStatus verification;
  final String phone;
  final String intakeNote;
  final String criticalNote;

  const ShelterInfo({
    required this.id,
    required this.name,
    required this.address,
    required this.distanceText,
    required this.distanceKm,
    required this.currentOccupancy,
    required this.maxCapacity,
    required this.location,
    required this.amenities,
    this.hasMedical = false,
    this.petsAllowed = false,
    this.verification = VerificationStatus.verified,
    required this.phone,
    required this.intakeNote,
    this.criticalNote = 'Enter via North Gate; carry ID if available.',
  });

  double get ratio => maxCapacity == 0 ? 0 : (currentOccupancy / maxCapacity).clamp(0.0, 1.0);

  ShelterAvailability get availability {
    if (ratio >= 0.98) return ShelterAvailability.full;
    if (ratio >= 0.78) return ShelterAvailability.fillingFast;
    return ShelterAvailability.open;
  }

  ShelterInfo copyWith({
    int? currentOccupancy,
    String? distanceText,
    double? distanceKm,
  }) {
    return ShelterInfo(
      id: id,
      name: name,
      address: address,
      distanceText: distanceText ?? this.distanceText,
      distanceKm: distanceKm ?? this.distanceKm,
      currentOccupancy: currentOccupancy ?? this.currentOccupancy,
      maxCapacity: maxCapacity,
      location: location,
      amenities: amenities,
      hasMedical: hasMedical,
      petsAllowed: petsAllowed,
      verification: verification,
      phone: phone,
      intakeNote: intakeNote,
      criticalNote: criticalNote,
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

  const AlertNotice({
    required this.id,
    required this.title,
    required this.description,
    required this.area,
    required this.timestamp,
    required this.severity,
    required this.source,
    this.verification = VerificationStatus.verified,
  });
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
