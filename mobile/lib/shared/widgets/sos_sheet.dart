import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/auth/rbac.dart';
import '../../core/data/mock_data.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/models/sos_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/location_service.dart';
import '../../core/services/sos_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/theme/app_theme.dart';
import 'resq_card.dart';

/// Opens the 2nd-tap SOS confirmation & helpline sheet from the global SOS FAB.
Future<void> showSosBottomSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => const _SosSheetContent(),
  );
}

class _SosSheetContent extends StatefulWidget {
  const _SosSheetContent();

  @override
  State<_SosSheetContent> createState() => _SosSheetContentState();
}

class _SosSheetContentState extends State<_SosSheetContent> {
  final TextEditingController _detailsCtrl = TextEditingController();
  SosEmergencyType _selectedType = SosEmergencyType.rescue;
  bool _submitting = false;
  bool _locationShared = false;
  bool _contactsAlerted = false;

  @override
  void initState() {
    super.initState();
    SosService.instance.init().then((_) {
      if (!mounted) return;
      if (!AppStateService.instance.isOffline &&
          SupabaseAuthService.instance.hasSession &&
          SosService.instance.requests.isNotEmpty) {
        SosService.instance.ensureWatching();
        SosService.instance.refreshActiveStatuses();
      }
    });
  }

  @override
  void dispose() {
    _detailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitSos() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await SosService.instance.submitSos(
        emergencyType: _selectedType,
        details: _detailsCtrl.text,
      );
      if (mounted) {
        _detailsCtrl.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _callHotline(BuildContext context, SosHotline hotline) async {
    final messenger = ScaffoldMessenger.of(context);
    final loc = AppLocalizations.of(context);
    final cleanNumber = hotline.number.replaceAll(RegExp(r'[^0-9+]'), '');
    final telUri = Uri(scheme: 'tel', path: cleanNumber);

    var launched = false;
    try {
      launched = await launchUrl(telUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }

    if (!context.mounted) return;
    Navigator.pop(context);
    if (!launched) {
      await Clipboard.setData(ClipboardData(text: cleanNumber));
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${loc.tr('Dialer unavailable on this device. Number copied')}: ${hotline.title} (${hotline.number})',
          ),
        ),
      );
    }
  }

  (Color bg, Color fg, IconData icon, String label) _statusVisual(
    BuildContext context,
    SosRequestItem item,
  ) {
    final c = context.resqColors;
    final cs = Theme.of(context).colorScheme;

    if (!item.syncState.isServerConfirmed) {
      return switch (item.syncState) {
        SosSyncState.sending => (
            c.infoBg,
            c.infoText,
            Icons.sync_rounded,
            context.tr('Sending SOS to emergency desk...'),
          ),
        SosSyncState.authRequired => (
            c.riskHighBg,
            c.riskHighText,
            Icons.lock_outline_rounded,
            context.tr('Sign in required to send cloud SOS'),
          ),
        SosSyncState.rejectedByServer => (
            c.riskHighBg,
            c.riskHighText,
            Icons.block_rounded,
            item.lastError ?? context.tr('SOS blocked by server'),
          ),
        SosSyncState.queuedOffline => (
            c.riskMediumBg,
            c.riskMediumText,
            Icons.schedule_send_rounded,
            context.tr('Not sent — waiting for connection'),
          ),
        SosSyncState.confirmed => (c.infoBg, c.infoText, Icons.check, ''),
      };
    }

    return switch (item.serverStatus) {
      SosServerStatus.open => (
          c.infoBg,
          c.infoText,
          Icons.cloud_done_rounded,
          context.tr('Open — Awaiting Authority'),
        ),
      SosServerStatus.acknowledged => (
          c.infoBg,
          c.infoText,
          Icons.mark_chat_read_rounded,
          context.tr('Acknowledged by Authority'),
        ),
      SosServerStatus.dispatched => (
          c.riskMediumBg,
          c.riskMediumText,
          Icons.local_shipping_rounded,
          context.tr('Rescue Team Dispatched'),
        ),
      SosServerStatus.inProgress => (
          c.riskMediumBg,
          c.riskMediumText,
          Icons.support_agent_rounded,
          context.tr('Rescue In Progress'),
        ),
      SosServerStatus.resolved => (
          c.riskLowBg,
          c.riskLowText,
          Icons.verified_rounded,
          context.tr('Resolved'),
        ),
      SosServerStatus.cancelled => (
          cs.surfaceContainerHigh,
          cs.onSurfaceVariant,
          Icons.cancel_outlined,
          context.tr('Cancelled'),
        ),
    };
  }

  Widget _buildRequestCard(BuildContext context, SosRequestItem item) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (bg, fg, icon, statusLabel) = _statusVisual(context, item);
    final timeStr = item.clientCreatedAt.toLocal().toString().substring(0, 16);

    return ResqCard(
      backgroundColor: bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: fg, size: 20),
              const SizedBox(width: AppTokens.s8),
              Expanded(
                child: Text(
                  statusLabel,
                  style: theme.textTheme.titleSmall?.copyWith(color: fg),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.s8),
          Text(
            '${context.tr(item.emergencyType.label)} • ${item.locality} (${item.formattedCoordinates})',
            style: theme.textTheme.bodySmall?.copyWith(color: fg),
          ),
          Text(
            timeStr,
            style: theme.textTheme.labelSmall?.copyWith(color: fg),
          ),
          if (item.details.isNotEmpty) ...[
            const SizedBox(height: AppTokens.s4),
            Text(item.details, style: theme.textTheme.bodySmall?.copyWith(color: fg)),
          ],
          if (item.assignedResponderLabel.isNotEmpty) ...[
            const SizedBox(height: AppTokens.s4),
            Text(
              '${context.tr('Responder')}: ${item.assignedResponderLabel}',
              style: theme.textTheme.labelMedium?.copyWith(color: fg),
            ),
          ],
          if (item.resolutionNote.isNotEmpty) ...[
            const SizedBox(height: AppTokens.s4),
            Text(
              '${context.tr('Note')}: ${item.resolutionNote}',
              style: theme.textTheme.bodySmall?.copyWith(color: fg),
            ),
          ],
          if (item.syncState == SosSyncState.queuedOffline) ...[
            const SizedBox(height: AppTokens.s8),
            Wrap(
              spacing: AppTokens.s8,
              runSpacing: AppTokens.s8,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    if (AppStateService.instance.isOffline) {
                      AppStateService.instance.toggleOffline(false);
                    } else {
                      await SosService.instance.flushQueue();
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(
                    context.tr(
                      AppStateService.instance.isOffline
                          ? 'Go Online & Retry'
                          : 'Retry Now',
                    ),
                  ),
                ),
              ],
            ),
          ] else if (item.syncState.isServerConfirmed &&
              (item.serverStatus == SosServerStatus.open ||
                  item.serverStatus == SosServerStatus.acknowledged)) ...[
            const SizedBox(height: AppTokens.s8),
            Wrap(
              spacing: AppTokens.s8,
              runSpacing: AppTokens.s8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface),
                  onPressed: () => SosService.instance.refreshActiveStatuses(),
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: Text(context.tr('Refresh Status')),
                ),
                if (item.serverId != null)
                  TextButton.icon(
                    onPressed: () =>
                        SosService.instance.cancelConfirmedSos(item.serverId!),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: Text(context.tr('Cancel SOS')),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final state = AppStateService.instance;
    final sosService = SosService.instance;
    final hasEmergencyContact = state.emergencyContact.trim().isNotEmpty;
    final shareLocationText = state.locationSharing
        ? '${context.tr(LocationService.instance.hasLiveFix ? LocationService.instance.locationName : state.userLocation)} '
            '(${LocationService.formatCoordinates(LocationService.instance.currentLatLng)})'
        : context.tr('Location sharing disabled in privacy settings');

    return AnimatedBuilder(
      animation: Listenable.merge([state, sosService]),
      builder: (context, _) {
        final canTrigger = state.hasPermission(AppPermission.triggerSos);
        final trackedRequests = sosService.requests;

        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppTokens.s16,
              0,
              AppTokens.s16,
              AppTokens.s24 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppTokens.s8),
                      decoration: BoxDecoration(
                        color: c.riskHighBg,
                        borderRadius: AppTokens.borderRadiusSm,
                      ),
                      child: Icon(Icons.sos_rounded, color: c.riskHighText, size: 28),
                    ),
                    const SizedBox(width: AppTokens.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.tr('Emergency SOS'), style: theme.textTheme.titleLarge),
                          Text(shareLocationText, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close SOS sheet',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.s12),
                if (trackedRequests.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('Your SOS Status'),
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (sosService.unsentCount > 0)
                        Chip(
                          label: Text(
                            context.tr('${sosService.unsentCount} Pending'),
                            style: theme.textTheme.labelSmall,
                          ),
                        )
                      else if (sosService.isRealtimeConnected)
                        Chip(
                          avatar: Icon(Icons.sensors_rounded, size: 16, color: c.riskLowText),
                          label: Text(
                            context.tr('Live'),
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s8),
                  for (final item in trackedRequests.take(2)) ...[
                    _buildRequestCard(context, item),
                    const SizedBox(height: AppTokens.s8),
                  ],
                  const SizedBox(height: AppTokens.s8),
                ],
                if (!canTrigger)
                  ResqCard(
                    backgroundColor: c.riskHighBg,
                    child: Text(
                      AuthorizationService.denialReason(
                        state.authorizationSubject,
                        AppPermission.triggerSos,
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(color: c.riskHighText),
                    ),
                  )
                else ...[
                  Text(
                    context.tr('Emergency Type'),
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: AppTokens.s8),
                  Wrap(
                    spacing: AppTokens.s8,
                    runSpacing: AppTokens.s8,
                    children: SosEmergencyType.values.map((t) {
                      return ChoiceChip(
                        avatar: Icon(t.icon, size: 16),
                        label: Text(context.tr(t.label)),
                        selected: _selectedType == t,
                        onSelected: (_) => setState(() => _selectedType = t),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppTokens.s12),
                  TextField(
                    controller: _detailsCtrl,
                    maxLines: 2,
                    maxLength: 300,
                    decoration: InputDecoration(
                      labelText: context.tr('Emergency Details (Optional)'),
                      hintText: context.tr('People trapped, water level, injuries...'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: AppTokens.s8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: c.sos,
                      foregroundColor: c.onSos,
                    ),
                    onPressed: _submitting ? null : _submitSos,
                    icon: const Icon(Icons.campaign_rounded),
                    label: Text(
                      context.tr(
                        _submitting
                            ? 'Sending SOS...'
                            : 'Confirm & Broadcast SOS Now',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppTokens.s12),
                Wrap(
                  spacing: AppTokens.s8,
                  runSpacing: AppTokens.s8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        if (!state.locationSharing) {
                          await state.updateGeneralSettings(locationSharing: true);
                        }
                        await LocationService.instance.initOnAppStart(
                          promptSettingsIfDisabled: true,
                          forcePrompt: true,
                        );
                        if (!mounted) return;
                        setState(() => _locationShared = true);
                      },
                      icon: Icon(_locationShared ? Icons.check_rounded : Icons.my_location_rounded, size: 18),
                      label: Text(context.tr(_locationShared ? 'GPS Ready' : 'Share Live GPS')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final contact = state.emergencyContact.trim();
                        if (contact.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                context.tr('Add an emergency contact in Profile to message or dial directly.'),
                              ),
                            ),
                          );
                          return;
                        }
                        final smsBody = Uri.encodeComponent(
                          'SOS from ResQ (${state.userName}): Need urgent help at '
                          '${LocationService.formatCoordinates(LocationService.instance.currentLatLng)}',
                        );
                        final smsUri = Uri.parse('sms:$contact?body=$smsBody');
                        var opened = false;
                        try {
                          opened = await launchUrl(smsUri, mode: LaunchMode.externalApplication);
                        } catch (_) {}
                        if (!mounted) return;
                        setState(() => _contactsAlerted = opened || contact.isNotEmpty);
                      },
                      icon: Icon(_contactsAlerted ? Icons.check_rounded : Icons.group_rounded, size: 18),
                      label: Text(
                        context.tr(
                          hasEmergencyContact
                              ? (_contactsAlerted ? 'SMS Composer Ready' : 'Alert Emergency Contact')
                              : 'Set Family Contact',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.s16),
                Text(context.tr('Direct Kerala Helplines (Tap to Call)'), style: theme.textTheme.titleSmall),
                const SizedBox(height: AppTokens.s8),
                ...MockData.hotlines.map((hotline) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppTokens.s8),
                    child: ResqCard(
                      onTap: () => _callHotline(context, hotline),
                      child: Row(
                        children: [
                          ResqSquircleIcon(
                            icon: hotline.icon,
                            size: 42,
                            iconSize: 20,
                            backgroundColor: theme.brightness == Brightness.dark ? c.riskHighBg : c.sos,
                            foregroundColor: theme.brightness == Brightness.dark ? c.riskHighText : c.onSos,
                          ),
                          const SizedBox(width: AppTokens.s12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(context.tr(hotline.title), style: theme.textTheme.titleSmall),
                                Text(context.tr(hotline.subtitle), style: theme.textTheme.bodySmall),
                              ],
                            ),
                          ),
                          Chip(
                            backgroundColor: cs.primaryContainer,
                            label: Text(
                              hotline.number,
                              style: theme.textTheme.labelLarge?.copyWith(color: cs.onPrimaryContainer),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }
}
