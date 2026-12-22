import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../../core/auth/rbac.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/geo_tag_service.dart';
import '../../core/services/incident_sync_service.dart';
import '../../core/services/location_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';
import 'widgets/incident_type_selector.dart';
import 'widgets/location_selector_card.dart';
import 'widgets/photo_upload_card.dart';

class ReportScreen extends StatefulWidget {
  final VoidCallback? onOpenMap;

  const ReportScreen({super.key, this.onOpenMap});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _formKey = GlobalKey<FormState>();
  IncidentType _selectedType = IncidentType.flood;
  LatLng? _currentPosition = LocationService.instance.hasLiveFix
      ? LocationService.instance.currentLatLng
      : null;
  String _locationName = LocationService.instance.locationName;
  bool _isLoadingLocation = true;
  bool _isSubmitting = false;

  File? _imageFile;
  PhotoGeoTag? _photoGeoTag;
  bool _isTaggingPhoto = false;
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _descriptionController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncLocation(promptSettings: false);
    if (!AppStateService.instance.isOffline &&
        SupabaseAuthService.instance.hasSession &&
        SupabaseAuthService.instance.isConfigured) {
      IncidentSyncService.instance.refreshFromCloud();
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 90);
      if (picked == null || !mounted) return;

      final pickedFile = File(picked.path);
      if (source == ImageSource.camera) {
        setState(() => _isTaggingPhoto = true);
        final tagged = await GeoTagService.tagCameraPhoto(pickedFile);
        if (!mounted) return;
        setState(() => _isTaggingPhoto = false);

        final decision = await showCameraGeoTagPreview(
          context,
          imageFile: tagged.file,
          geoTag: tagged.tag,
        );
        if (!mounted) return;
        if (decision == CameraPreviewDecision.retake) {
          await _pickImage(ImageSource.camera);
          return;
        }
        if (decision != CameraPreviewDecision.confirm) {
          return;
        }

        setState(() {
          _imageFile = tagged.file;
          _photoGeoTag = tagged.tag;
          _currentPosition = LatLng(tagged.tag.latitude, tagged.tag.longitude);
          final coordStr = LocationService.formatCoordinates(_currentPosition!);
          _locationName = tagged.tag.locality == coordStr
              ? coordStr
              : '${tagged.tag.locality} ($coordStr)';
        });
      } else {
        setState(() {
          _imageFile = pickedFile;
          _photoGeoTag = null;
          _isTaggingPhoto = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isTaggingPhoto = false);
      }
    }
  }

  Future<void> _syncLocation({required bool promptSettings}) async {
    final state = AppStateService.instance;
    if (!promptSettings && !state.locationSharing) {
      if (!mounted) return;
      setState(() {
        _currentPosition = null;
        _locationName = 'Location sharing disabled in Profile (tap Update to fetch GPS)';
        _isLoadingLocation = false;
      });
      return;
    }

    final location = LocationService.instance;
    if (promptSettings) {
      await location.initOnAppStart(promptSettingsIfDisabled: true, forcePrompt: true);
    } else {
      await location.refreshSilently();
    }
    if (!mounted) return;
    final pos = location.currentLatLng;
    final coordStr = LocationService.formatCoordinates(pos);
    setState(() {
      if (!location.serviceEnabled && !location.hasLiveFix) {
        _currentPosition = null;
        _locationName = 'GPS off • Enable location to capture coordinates';
      } else if (!location.permissionGranted && !location.hasLiveFix) {
        _currentPosition = null;
        _locationName = 'Location permission required';
      } else {
        _currentPosition = pos;
        _locationName = location.locationName == coordStr || !location.hasLiveFix
            ? location.locationName
            : '${location.locationName} ($coordStr)';
      }
      _isLoadingLocation = false;
    });
  }

  Future<void> _submitReport() async {
    final state = AppStateService.instance;
    if (!state.hasPermission(AppPermission.reportIncident)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AuthorizationService.denialReason(
              state.authorizationSubject,
              AppPermission.reportIncident,
            ),
          ),
        ),
      );
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSubmitting = true);
    final desc = _descriptionController.text.trim();
    final created = await IncidentSyncService.instance.submitIncidentReport(
      type: _selectedType,
      area: _locationName,
      description: desc.isEmpty ? 'Field alert reported via ResQ app.' : desc,
      location: _currentPosition ?? const LatLng(8.8932, 76.6141),
      photoPath: _imageFile?.path,
      photoGeoTag: _photoGeoTag,
    );
    if (!mounted) return;

    setState(() => _isSubmitting = false);
    if (created == null) return;
    final notSent = created.savedOffline;
    final loc = AppLocalizations.of(context);
    final c = context.resqColors;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              notSent ? Icons.schedule_send_rounded : Icons.check_circle_rounded,
              color: notSent ? c.riskMedium : c.riskLow,
            ),
            const SizedBox(width: AppTokens.s8),
            Expanded(
              child: Text(
                context.tr(
                  notSent
                      ? 'Not sent — waiting for connection'
                      : 'Report Submitted (Pending Review)',
                ),
              ),
            ),
          ],
        ),
        content: Text(
          notSent
              ? (created.syncError != null && created.syncError!.isNotEmpty
                  ? created.syncError!
                  : 'Saved offline on device at $_locationName. It will auto-upload without duplicates once connected.')
              : 'Your "${_selectedType.label}" report was received by Supabase at $_locationName and is awaiting authority verification.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _descriptionController.clear();
                _imageFile = null;
                _photoGeoTag = null;
              });
            },
            child: Text(loc.translate('close')),
          ),
          if (widget.onOpenMap != null)
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onOpenMap!();
              },
              child: Text(loc.translate('view_live_map')),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.resqColors;
    final loc = AppLocalizations.of(context);
    final state = AppStateService.instance;

    return AnimatedBuilder(
      animation: Listenable.merge([state, IncidentSyncService.instance]),
      builder: (context, _) {
        final queued = state.incidents.where((i) => i.savedOffline).toList();
        final currentUid = SupabaseAuthService.instance.session?.userId ?? '';
        final myOrRecentReports = state.incidents
            .where((i) =>
                i.savedOffline ||
                (currentUid.isNotEmpty && i.reporterId == currentUid) ||
                (i.clientRequestId != null && i.clientRequestId!.isNotEmpty))
            .take(5)
            .toList();
        return Scaffold(
          appBar: UniversalHeader(title: loc.translate('report_incident'), showBackButton: true),
          body: SafeArea(
            child: ResponsiveContent(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s16, AppTokens.s16, 100),
                  children: [
                    Text(loc.translate('provide_details'), style: theme.textTheme.bodyMedium),
                    if (queued.isNotEmpty) ...[
                      const SizedBox(height: AppTokens.s12),
                      ResqCard(
                        backgroundColor: c.riskMediumBg,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.cloud_off_rounded, color: c.riskMediumText),
                                const SizedBox(width: AppTokens.s12),
                                Expanded(
                                  child: Text(
                                    '${queued.length} incident report(s) saved offline and waiting for sync.',
                                    style: theme.textTheme.titleSmall?.copyWith(color: c.riskMediumText),
                                  ),
                                ),
                              ],
                            ),
                            if (!state.isOffline) ...[
                              const SizedBox(height: AppTokens.s8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: state.syncOfflineIncidents,
                                  child: const Text('Sync Now'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppTokens.s16),
                    ResqCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(loc.translate('incident_type'), style: theme.textTheme.titleSmall),
                          const SizedBox(height: AppTokens.s12),
                          IncidentTypeSelector(
                            selectedType: _selectedType,
                            onChanged: (val) => setState(() => _selectedType = val),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.s16),
                    LocationSelectorCard(
                      currentPosition: _currentPosition,
                      locationName: _locationName,
                      isLoadingLocation: _isLoadingLocation,
                      onUpdateLocation: () {
                        setState(() => _isLoadingLocation = true);
                        _syncLocation(promptSettings: true);
                      },
                    ),
                    const SizedBox(height: AppTokens.s16),
                    PhotoUploadCard(
                      imageFile: _imageFile,
                      photoGeoTag: _photoGeoTag,
                      isProcessing: _isTaggingPhoto,
                      onPickImage: _pickImage,
                      onClearImage: () => setState(() {
                        _imageFile = null;
                        _photoGeoTag = null;
                      }),
                    ),
                    const SizedBox(height: AppTokens.s16),
                    ResqCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(loc.translate('description'), style: theme.textTheme.titleSmall),
                          const SizedBox(height: AppTokens.s12),
                          TextFormField(
                            controller: _descriptionController,
                            maxLines: 3,
                            validator: (v) {
                              if (v == null || v.trim().length < 5) {
                                return 'Please enter at least 5 characters describing the situation';
                              }
                              return null;
                            },
                            decoration: const InputDecoration(
                              hintText: 'Water depth, people stranded, landmark...',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.s24),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: state.isOffline ? c.riskMedium : c.sos,
                        foregroundColor: c.onSos,
                      ),
                      onPressed: _isSubmitting ? null : _submitReport,
                      icon: _isSubmitting
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: c.onSos),
                            )
                          : Icon(state.isOffline ? Icons.save_alt_rounded : Icons.warning_amber_rounded),
                      label: Text(
                        _isSubmitting
                            ? loc.translate('sending_alert')
                            : (state.isOffline ? 'Save Report Offline' : loc.translate('submit_emergency_report')),
                      ),
                    ),
                    if (state.isOffline) ...[
                      const SizedBox(height: AppTokens.s8),
                      const Center(child: OfflineSavedBadge(label: 'Offline queue mode active')),
                    ],
                    if (myOrRecentReports.isNotEmpty) ...[
                      const SizedBox(height: AppTokens.s24),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.tr('Your Submitted & Queued Reports'),
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          if (!state.isOffline && SupabaseAuthService.instance.hasSession)
                            TextButton.icon(
                              onPressed: IncidentSyncService.instance.refreshFromCloud,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: Text(context.tr('Refresh')),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppTokens.s8),
                      ...myOrRecentReports.map((item) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppTokens.s8),
                          child: ResqCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: AppTokens.s8,
                                  runSpacing: AppTokens.s4,
                                  children: [
                                    VerifiedBadge(status: item.verification),
                                    if (item.savedOffline)
                                      const OfflineSavedBadge(
                                        label: 'Not sent — waiting for connection',
                                      ),
                                    Chip(label: Text(context.tr(item.status))),
                                  ],
                                ),
                                const SizedBox(height: AppTokens.s8),
                                Text(item.title, style: theme.textTheme.titleSmall),
                                Text(
                                  '${item.area} • ${item.timestamp}',
                                  style: theme.textTheme.bodySmall,
                                ),
                                if (item.assignedTeam != null &&
                                    item.assignedTeam!.isNotEmpty) ...[
                                  const SizedBox(height: AppTokens.s4),
                                  Text(
                                    '${context.tr('Assigned')}: ${item.assignedTeam}',
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ],
                                if (item.rejectionReason != null &&
                                    item.rejectionReason!.isNotEmpty) ...[
                                  const SizedBox(height: AppTokens.s4),
                                  Text(
                                    '${context.tr('Note')}: ${item.rejectionReason}',
                                    style: theme.textTheme.bodySmall
                                        ?.copyWith(color: c.riskHighText),
                                  ),
                                ],
                                if (item.syncError != null &&
                                    item.syncError!.isNotEmpty) ...[
                                  const SizedBox(height: AppTokens.s4),
                                  Text(
                                    item.syncError!,
                                    style: theme.textTheme.bodySmall
                                        ?.copyWith(color: c.riskMediumText),
                                  ),
                                ],
                                if (item.savedOffline && !state.isOffline) ...[
                                  const SizedBox(height: AppTokens.s8),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: OutlinedButton.icon(
                                      onPressed: IncidentSyncService.instance.flushQueue,
                                      icon: const Icon(Icons.sync_rounded, size: 18),
                                      label: Text(context.tr('Retry Upload')),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
