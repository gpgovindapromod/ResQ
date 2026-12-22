import 'package:flutter/material.dart';

/// Emergency category supported by `public.sos_events.emergency_type`.
enum SosEmergencyType {
  rescue('rescue', 'Rescue Needed', Icons.sos_rounded),
  floodTrap('flood_trap', 'Trapped by Flood', Icons.water_damage_rounded),
  medical('medical', 'Medical Emergency', Icons.medical_services_rounded),
  structuralCollapse('structural_collapse', 'Building Collapse', Icons.domain_disabled_rounded),
  fire('fire', 'Fire Hazard', Icons.local_fire_department_rounded),
  other('other', 'Other Emergency', Icons.warning_amber_rounded);

  final String dbKey;
  final String label;
  final IconData icon;
  const SosEmergencyType(this.dbKey, this.label, this.icon);

  static SosEmergencyType fromDbKey(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return SosEmergencyType.values.firstWhere(
      (t) => t.dbKey == normalized,
      orElse: () => SosEmergencyType.rescue,
    );
  }
}

/// Client-side delivery state of an SOS request.
/// IMPORTANT: Only [confirmed] means Supabase Postgres actually accepted and stored the row.
enum SosSyncState {
  queuedOffline('Not sent — waiting for connection'),
  sending('Sending SOS to emergency desk...'),
  authRequired('Sign in required to send cloud SOS'),
  rejectedByServer('SOS blocked by server'),
  confirmed('Received by emergency server');

  final String summary;
  const SosSyncState(this.summary);

  bool get isServerConfirmed => this == SosSyncState.confirmed;
  bool get isPendingUpload =>
      this == SosSyncState.queuedOffline || this == SosSyncState.sending;
}

/// Server-side SOS lifecycle statuses enforced in `public.sos_events.status`.
enum SosServerStatus {
  open('open', 'Open — Awaiting Authority'),
  acknowledged('acknowledged', 'Acknowledged by Authority'),
  dispatched('dispatched', 'Rescue Team Dispatched'),
  inProgress('in_progress', 'Rescue In Progress'),
  resolved('resolved', 'Resolved'),
  cancelled('cancelled', 'Cancelled');

  final String dbKey;
  final String label;
  const SosServerStatus(this.dbKey, this.label);

  bool get isTerminal =>
      this == SosServerStatus.resolved || this == SosServerStatus.cancelled;

  static SosServerStatus fromDbKey(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return SosServerStatus.values.firstWhere(
      (s) => s.dbKey == normalized,
      orElse: () => SosServerStatus.open,
    );
  }
}

/// Persistent offline-first + Realtime SOS request model synced with `public.sos_events`.
@immutable
class SosRequestItem {
  final String clientRequestId;
  final String userId;
  final double latitude;
  final double longitude;
  final String locality;
  final SosEmergencyType emergencyType;
  final String details;
  final DateTime clientCreatedAt;
  final SosSyncState syncState;
  final String? serverId;
  final SosServerStatus serverStatus;
  final String assignedResponderLabel;
  final String resolutionNote;
  final DateTime? acknowledgedAt;
  final DateTime? resolvedAt;
  final DateTime? updatedAt;
  final String? lastError;
  final int retryCount;

  const SosRequestItem({
    required this.clientRequestId,
    required this.userId,
    required this.latitude,
    required this.longitude,
    required this.locality,
    required this.emergencyType,
    this.details = '',
    required this.clientCreatedAt,
    this.syncState = SosSyncState.queuedOffline,
    this.serverId,
    this.serverStatus = SosServerStatus.open,
    this.assignedResponderLabel = '',
    this.resolutionNote = '',
    this.acknowledgedAt,
    this.resolvedAt,
    this.updatedAt,
    this.lastError,
    this.retryCount = 0,
  });

  bool get isUnsentOffline =>
      !syncState.isServerConfirmed &&
      syncState != SosSyncState.rejectedByServer &&
      serverStatus != SosServerStatus.cancelled;

  String get formattedCoordinates {
    final latDir = latitude >= 0 ? 'N' : 'S';
    final lngDir = longitude >= 0 ? 'E' : 'W';
    return '${latitude.abs().toStringAsFixed(4)}° $latDir, ${longitude.abs().toStringAsFixed(4)}° $lngDir';
  }

  SosRequestItem copyWith({
    SosSyncState? syncState,
    String? serverId,
    SosServerStatus? serverStatus,
    String? assignedResponderLabel,
    String? resolutionNote,
    DateTime? acknowledgedAt,
    DateTime? resolvedAt,
    DateTime? updatedAt,
    String? lastError,
    bool clearError = false,
    int? retryCount,
  }) {
    return SosRequestItem(
      clientRequestId: clientRequestId,
      userId: userId,
      latitude: latitude,
      longitude: longitude,
      locality: locality,
      emergencyType: emergencyType,
      details: details,
      clientCreatedAt: clientCreatedAt,
      syncState: syncState ?? this.syncState,
      serverId: serverId ?? this.serverId,
      serverStatus: serverStatus ?? this.serverStatus,
      assignedResponderLabel:
          assignedResponderLabel ?? this.assignedResponderLabel,
      resolutionNote: resolutionNote ?? this.resolutionNote,
      acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
      retryCount: retryCount ?? this.retryCount,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'clientRequestId': clientRequestId,
        'userId': userId,
        'latitude': latitude,
        'longitude': longitude,
        'locality': locality,
        'emergencyType': emergencyType.dbKey,
        'details': details,
        'clientCreatedAt': clientCreatedAt.toUtc().toIso8601String(),
        'syncState': syncState.name,
        'serverId': serverId,
        'serverStatus': serverStatus.dbKey,
        'assignedResponderLabel': assignedResponderLabel,
        'resolutionNote': resolutionNote,
        'acknowledgedAt': acknowledgedAt?.toUtc().toIso8601String(),
        'resolvedAt': resolvedAt?.toUtc().toIso8601String(),
        'updatedAt': updatedAt?.toUtc().toIso8601String(),
        'lastError': lastError,
        'retryCount': retryCount,
      };

  factory SosRequestItem.fromJson(Map<String, dynamic> json) {
    final rawSync = (json['syncState'] as String? ?? '').trim();
    var sync = SosSyncState.values.firstWhere(
      (s) => s.name == rawSync,
      orElse: () => SosSyncState.queuedOffline,
    );
    // If an SOS was in-flight ('sending') when the app closed/crashed,
    // restore it as queuedOffline ("Not sent — waiting for connection") so it retries safely.
    if (sync == SosSyncState.sending) {
      sync = SosSyncState.queuedOffline;
    }
    final srvId = (json['serverId'] as String?)?.trim();
    if (sync == SosSyncState.confirmed && (srvId == null || srvId.isEmpty)) {
      sync = SosSyncState.queuedOffline;
    }

    return SosRequestItem(
      clientRequestId: (json['clientRequestId'] as String? ?? '').trim(),
      userId: (json['userId'] as String? ?? '').trim(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 8.8932,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 76.6141,
      locality: (json['locality'] as String? ?? '').trim(),
      emergencyType: SosEmergencyType.fromDbKey(json['emergencyType'] as String?),
      details: (json['details'] as String? ?? '').trim(),
      clientCreatedAt:
          DateTime.tryParse(json['clientCreatedAt'] as String? ?? '')?.toUtc() ??
              DateTime.now().toUtc(),
      syncState: sync,
      serverId: (srvId == null || srvId.isEmpty) ? null : srvId,
      serverStatus: SosServerStatus.fromDbKey(json['serverStatus'] as String?),
      assignedResponderLabel:
          (json['assignedResponderLabel'] as String? ?? '').trim(),
      resolutionNote: (json['resolutionNote'] as String? ?? '').trim(),
      acknowledgedAt:
          DateTime.tryParse(json['acknowledgedAt'] as String? ?? '')?.toUtc(),
      resolvedAt:
          DateTime.tryParse(json['resolvedAt'] as String? ?? '')?.toUtc(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toUtc(),
      lastError: (json['lastError'] as String?)?.trim(),
      retryCount: (json['retryCount'] as num?)?.toInt() ?? 0,
    );
  }

  /// Hydrates a canonical server row returned by `submit_sos_event`, REST `GET`,
  /// or Supabase Realtime `postgres_changes`.
  factory SosRequestItem.fromServerRow(
    Map<String, dynamic> row, {
    SosRequestItem? localFallback,
  }) {
    final serverId = (row['id'] as String? ?? '').trim();
    final clientReqId = (row['client_request_id'] as String? ?? '').trim();
    final createdRaw = row['client_created_at'] as String? ?? row['created_at'] as String?;
    return SosRequestItem(
      clientRequestId: clientReqId.isNotEmpty
          ? clientReqId
          : (localFallback?.clientRequestId ?? serverId),
      userId: (row['user_id'] as String? ?? localFallback?.userId ?? '').trim(),
      latitude: (row['latitude'] as num?)?.toDouble() ?? localFallback?.latitude ?? 8.8932,
      longitude: (row['longitude'] as num?)?.toDouble() ?? localFallback?.longitude ?? 76.6141,
      locality: (row['locality'] as String? ?? localFallback?.locality ?? '').trim(),
      emergencyType: SosEmergencyType.fromDbKey(row['emergency_type'] as String?),
      details: (row['details'] as String? ?? localFallback?.details ?? '').trim(),
      clientCreatedAt:
          DateTime.tryParse(createdRaw ?? '')?.toUtc() ??
              localFallback?.clientCreatedAt ??
              DateTime.now().toUtc(),
      syncState: serverId.isNotEmpty ? SosSyncState.confirmed : SosSyncState.queuedOffline,
      serverId: serverId.isNotEmpty ? serverId : localFallback?.serverId,
      serverStatus: SosServerStatus.fromDbKey(row['status'] as String?),
      assignedResponderLabel:
          (row['assigned_responder_label'] as String? ?? '').trim(),
      resolutionNote: (row['resolution_note'] as String? ?? '').trim(),
      acknowledgedAt:
          DateTime.tryParse(row['acknowledged_at'] as String? ?? '')?.toUtc(),
      resolvedAt: DateTime.tryParse(row['resolved_at'] as String? ?? '')?.toUtc(),
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? '')?.toUtc(),
      lastError: null,
      retryCount: localFallback?.retryCount ?? 0,
    );
  }
}
