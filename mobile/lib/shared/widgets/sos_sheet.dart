import 'package:flutter/material.dart';
import '../../core/data/mock_data.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/location_service.dart';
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
  bool _sosDispatched = false;
  bool _locationShared = false;
  bool _contactsAlerted = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final state = AppStateService.instance;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppTokens.s16, 0, AppTokens.s16, AppTokens.s24),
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
                      Text(
                        '${context.tr(LocationService.instance.hasLiveFix ? LocationService.instance.locationName : state.userLocation)} '
                        '(${LocationService.formatCoordinates(LocationService.instance.currentLatLng)})',
                        style: theme.textTheme.bodySmall,
                      ),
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
            const SizedBox(height: AppTokens.s16),
            if (_sosDispatched)
              ResqCard(
                backgroundColor: c.riskLowBg,
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: c.riskLowText),
                    const SizedBox(width: AppTokens.s12),
                    Expanded(
                      child: Text(
                        context.tr(state.isOffline
                            ? 'SOS queued offline & SMS beacon prepared for 112 and 3 emergency contacts.'
                            : 'SOS signal transmitted to KSDMA Control (112) & 3 emergency contacts.'),
                        style: theme.textTheme.titleSmall?.copyWith(color: c.riskLowText),
                      ),
                    ),
                  ],
                ),
              )
            else
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: c.sos,
                  foregroundColor: c.onSos,
                ),
                onPressed: () => setState(() => _sosDispatched = true),
                icon: const Icon(Icons.campaign_rounded),
                label: Text(context.tr('Confirm & Broadcast SOS Now')),
              ),
            const SizedBox(height: AppTokens.s12),
            Wrap(
              spacing: AppTokens.s8,
              runSpacing: AppTokens.s8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => setState(() => _locationShared = true),
                  icon: Icon(_locationShared ? Icons.check_rounded : Icons.my_location_rounded, size: 18),
                  label: Text(context.tr(_locationShared ? 'GPS Shared' : 'Share Live GPS')),
                ),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _contactsAlerted = true),
                  icon: Icon(_contactsAlerted ? Icons.check_rounded : Icons.group_rounded, size: 18),
                  label: Text(context.tr(_contactsAlerted ? '3 Contacts Alerted' : 'Alert Family (3)')),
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
                  onTap: () {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(context.tr('Dialing ${hotline.title} (${hotline.number})...')),
                      ),
                    );
                  },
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
  }
}
