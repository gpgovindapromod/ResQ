import 'package:flutter/foundation.dart';
import '../models/app_models.dart';

/// Lifecycle status of a ResQ account enforced both client-side and in PostgreSQL RLS.
enum AccountStatus {
  active('active', 'Active'),
  pending('pending', 'Pending Approval'),
  rejected('rejected', 'Rejected'),
  suspended('suspended', 'Suspended');

  final String key;
  final String label;
  const AccountStatus(this.key, this.label);

  static AccountStatus fromKey(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return AccountStatus.values.firstWhere(
      (s) => s.key == normalized,
      orElse: () => AccountStatus.active,
    );
  }
}

/// Fine-grained capabilities across every protected ResQ module.
enum AppPermission {
  // Navigation & Workspaces
  viewPublicFeatures,
  viewAuthorityDashboard,
  viewNgoWorkspace,
  viewVolunteerHub,
  viewDonationsPortal,

  // Incident Management
  reportIncident,
  verifyAndDispatchIncident,

  // Alerts
  viewAlerts,
  publishAlert,

  // Shelters
  viewShelters,
  manageShelters,

  // Volunteer Tasks
  viewAssignedVolunteerTasks,
  acceptVolunteerTask,
  updateVolunteerAvailability,
  assignVolunteerTasks,

  // NGO Campaigns & Private Records
  viewPublicCampaigns,
  createNgoCampaign,
  manageOwnNgoCampaigns,
  viewOtherNgoPrivateRecords,

  // Donations
  pledgeDonation,
  viewOwnDonations,
  auditAllDonations,

  // SOS & Emergency Operations
  triggerSos,
  manageSosDispatches,

  // Governance & Audit
  reviewRoleVerificationRequests,
  suspendUsers,
  viewAuditLogs,
}

/// Immutable authorization subject separating WHO is signed in (Authentication)
/// from WHAT they may access (Authorization).
@immutable
class AuthorizationSubject {
  final String userId;
  final UserRole role;
  final UserRole? requestedRole;
  final AccountStatus accountStatus;
  final String verificationStatus;
  final String organizationId;
  final bool isAuthenticated;
  final bool isGuest;
  final bool isCloudBacked;

  const AuthorizationSubject({
    required this.userId,
    required this.role,
    this.requestedRole,
    required this.accountStatus,
    this.verificationStatus = 'not_required',
    this.organizationId = '',
    required this.isAuthenticated,
    this.isGuest = false,
    this.isCloudBacked = false,
  });

  bool get isSuspended => accountStatus == AccountStatus.suspended;
  bool get isPending => accountStatus == AccountStatus.pending;
  bool get isRejected => accountStatus == AccountStatus.rejected;
  bool get isActive => accountStatus == AccountStatus.active;

  /// Effective role after clamping unapproved/pending/rejected/guest accounts.
  UserRole get effectiveRole {
    if (isSuspended) return UserRole.citizen;
    if (isGuest) return UserRole.citizen;
    if (!isActive &&
        (role == UserRole.volunteer ||
            role == UserRole.ngoRelief ||
            role == UserRole.authority)) {
      return UserRole.citizen;
    }
    if (isCloudBacked &&
        (role == UserRole.volunteer ||
            role == UserRole.ngoRelief ||
            role == UserRole.authority) &&
        verificationStatus != 'verified') {
      return UserRole.citizen;
    }
    return role;
  }
}

/// Centralized, single-source-of-truth Role-Based Access Control (RBAC) policy engine.
/// Avoids scattered `role == UserRole.*` checks across screens, router, and repositories.
class AuthorizationService {
  AuthorizationService._();

  static const Set<AppPermission> _citizenPermissions = {
    AppPermission.viewPublicFeatures,
    AppPermission.viewAlerts,
    AppPermission.viewShelters,
    AppPermission.viewPublicCampaigns,
    AppPermission.viewDonationsPortal,
    AppPermission.reportIncident,
    AppPermission.pledgeDonation,
    AppPermission.viewOwnDonations,
    AppPermission.triggerSos,
  };

  static const Set<AppPermission> _donorPermissions = {
    AppPermission.viewPublicFeatures,
    AppPermission.viewAlerts,
    AppPermission.viewShelters,
    AppPermission.viewPublicCampaigns,
    AppPermission.viewDonationsPortal,
    AppPermission.reportIncident,
    AppPermission.pledgeDonation,
    AppPermission.viewOwnDonations,
    AppPermission.triggerSos,
  };

  static const Set<AppPermission> _volunteerPermissions = {
    ..._citizenPermissions,
    AppPermission.viewVolunteerHub,
    AppPermission.viewAssignedVolunteerTasks,
    AppPermission.acceptVolunteerTask,
    AppPermission.updateVolunteerAvailability,
  };

  static const Set<AppPermission> _ngoPermissions = {
    ..._citizenPermissions,
    AppPermission.viewNgoWorkspace,
    AppPermission.viewAuthorityDashboard,
    AppPermission.viewAssignedVolunteerTasks,
    AppPermission.assignVolunteerTasks,
    AppPermission.createNgoCampaign,
    AppPermission.manageOwnNgoCampaigns,
  };

  static const Set<AppPermission> _authorityPermissions = {
    ..._citizenPermissions,
    AppPermission.viewAuthorityDashboard,
    AppPermission.viewNgoWorkspace,
    AppPermission.viewVolunteerHub,
    AppPermission.verifyAndDispatchIncident,
    AppPermission.publishAlert,
    AppPermission.manageShelters,
    AppPermission.viewAssignedVolunteerTasks,
    AppPermission.assignVolunteerTasks,
    AppPermission.viewOtherNgoPrivateRecords,
    AppPermission.auditAllDonations,
    AppPermission.manageSosDispatches,
    AppPermission.reviewRoleVerificationRequests,
    AppPermission.suspendUsers,
    AppPermission.viewAuditLogs,
  };

  /// Canonical role-permission matrix.
  static Set<AppPermission> permissionsForRole(UserRole role) {
    return switch (role) {
      UserRole.citizen => _citizenPermissions,
      UserRole.donor => _donorPermissions,
      UserRole.volunteer => _volunteerPermissions,
      UserRole.ngoRelief => _ngoPermissions,
      UserRole.authority => _authorityPermissions,
    };
  }

  /// Resolves the active permission set for [subject], enforcing account status,
  /// verification state, and guest restrictions before checking role grants.
  static Set<AppPermission> effectivePermissions(AuthorizationSubject subject) {
    if (!subject.isAuthenticated || subject.isSuspended) {
      return const {};
    }
    if (subject.isGuest) {
      // Emergency Guest receives read/report/SOS essentials without donor/account mutations.
      return const {
        AppPermission.viewPublicFeatures,
        AppPermission.viewAlerts,
        AppPermission.viewShelters,
        AppPermission.viewPublicCampaigns,
        AppPermission.reportIncident,
        AppPermission.triggerSos,
      };
    }
    final role = subject.effectiveRole;
    return permissionsForRole(role);
  }

  /// Primary permission check used across UI, router, and repositories.
  static bool hasPermission(
    AuthorizationSubject subject,
    AppPermission permission,
  ) {
    return effectivePermissions(subject).contains(permission);
  }

  /// Enforces ownership/organization boundaries on NGO private records & campaigns.
  /// - Authorities may audit records (`viewOtherNgoPrivateRecords`).
  /// - NGOs may ONLY access records matching their verified `organizationId`
  ///   (or owned by `userId` when no org ID is attached locally), never peer NGOs.
  static bool canAccessNgoRecord(
    AuthorizationSubject subject, {
    required String recordOrganizationId,
    String? recordOwnerUserId,
    bool isPublic = false,
  }) {
    if (!subject.isAuthenticated || subject.isSuspended) return false;
    if (isPublic && hasPermission(subject, AppPermission.viewPublicCampaigns)) {
      return true;
    }
    if (hasPermission(subject, AppPermission.viewOtherNgoPrivateRecords)) {
      return true;
    }
    if (!hasPermission(subject, AppPermission.manageOwnNgoCampaigns)) {
      return false;
    }
    final sameOrg = subject.organizationId.isNotEmpty &&
        recordOrganizationId.isNotEmpty &&
        subject.organizationId == recordOrganizationId;
    final sameOwner = recordOwnerUserId != null &&
        recordOwnerUserId.isNotEmpty &&
        subject.userId.isNotEmpty &&
        subject.userId == recordOwnerUserId;
    return sameOrg || sameOwner;
  }

  /// Checks whether an approved volunteer (or admin/NGO) may access/act on a task.
  static bool canAccessVolunteerTask(
    AuthorizationSubject subject, {
    String? assignedToUserId,
  }) {
    if (!subject.isAuthenticated || subject.isSuspended) return false;
    if (hasPermission(subject, AppPermission.assignVolunteerTasks)) {
      return true;
    }
    if (!hasPermission(subject, AppPermission.viewAssignedVolunteerTasks)) {
      return false;
    }
    // Unassigned open tasks or tasks assigned specifically to this volunteer
    return assignedToUserId == null ||
        assignedToUserId.isEmpty ||
        assignedToUserId == subject.userId;
  }

  /// Checks whether a user can read a specific donation record.
  static bool canViewDonationRecord(
    AuthorizationSubject subject, {
    required String donorUserId,
    String? campaignOrganizationId,
  }) {
    if (!subject.isAuthenticated || subject.isSuspended) return false;
    if (hasPermission(subject, AppPermission.auditAllDonations)) return true;
    if (donorUserId.isNotEmpty && donorUserId == subject.userId) {
      return hasPermission(subject, AppPermission.viewOwnDonations);
    }
    if (campaignOrganizationId != null &&
        campaignOrganizationId.isNotEmpty &&
        subject.organizationId == campaignOrganizationId &&
        hasPermission(subject, AppPermission.manageOwnNgoCampaigns)) {
      return true;
    }
    return false;
  }

  /// Returns an honest, user-facing explanation when a permission check fails.
  static String denialReason(
    AuthorizationSubject subject,
    AppPermission permission,
  ) {
    if (!subject.isAuthenticated) {
      return 'Authentication required to perform this action.';
    }
    if (subject.isSuspended) {
      return 'Account suspended. Protected actions are disabled.';
    }
    if (subject.isPending) {
      final target = subject.requestedRole?.label ?? 'Elevated';
      return '$target application is pending approval. Standard Citizen access applies.';
    }
    if (subject.isRejected) {
      return 'Verification request was declined. Elevated permissions are unavailable.';
    }
    if (subject.isGuest) {
      return 'Sign in with a verified account to access this feature.';
    }
    return 'Access denied: ${subject.effectiveRole.label} role lacks ${permission.name}.';
  }
}
