import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/shelter_sync_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/offline_map_tile_provider.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';
import 'widgets/shelter_card.dart';

class ShelterDetailsScreen extends StatefulWidget {
  final ShelterInfo shelter;
  final VoidCallback? onOpenMap;

  const ShelterDetailsScreen({
    super.key,
    required this.shelter,
    this.onOpenMap,
  });

  @override
  State<ShelterDetailsScreen> createState() => _ShelterDetailsScreenState();
}

class _ShelterDetailsScreenState extends State<ShelterDetailsScreen> {
  bool _watching = false;

  @override
  void initState() {
    super.initState();
    final supa = SupabaseAuthService.instance;
    if (supa.isConfigured && supa.hasSession) {
      ShelterSyncService.instance.acquireWatch();
      _watching = true;
    }
  }

  @override
  void dispose() {
    if (_watching) {
      ShelterSyncService.instance.releaseWatch();
    }
    super.dispose();
  }

  ShelterInfo _resolveCurrentShelter(AppStateService state) {
    for (final candidate in state.shelters) {
      if (candidate.id == widget.shelter.id) {
        return candidate;
      }
    }
    return widget.shelter;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final loc = AppLocalizations.of(context);
    final state = AppStateService.instance;

    return AnimatedBuilder(
      animation: Listenable.merge([state, ShelterSyncService.instance]),
      builder: (context, _) {
        final live = _resolveCurrentShelter(state);
        final (risk, statusLabel) = ShelterCard.statusInfo(live.availability);
        final (barColor, _, _, _, _) = RiskLevelBadge.resolve(context, risk);
        final percentInt = (live.ratio * 100).round();

        final facilities = <(IconData, String)>[
          for (final amenity in live.amenities)
            (
              switch (amenity.toLowerCase()) {
                'food' => Icons.restaurant_rounded,
                'water' || 'clean water' => Icons.water_drop_rounded,
                'medical' => Icons.medical_services_rounded,
                'restrooms' => Icons.wc_rounded,
                'power' => Icons.power_rounded,
                'wi-fi' || 'wifi' => Icons.wifi_rounded,
                _ => Icons.check_circle_outline_rounded,
              },
              loc.tr(amenity),
            ),
          if (live.hasMedical &&
              !live.amenities.any((a) => a.toLowerCase() == 'medical'))
            (Icons.medical_services_rounded, loc.translate('medical')),
          if (live.petsAllowed &&
              !live.amenities.any((a) => a.toLowerCase().contains('pet')))
            (Icons.pets_rounded, loc.translate('pets')),
        ];

        final cacheLabel = live.isFromCache || state.isOffline
            ? 'Cached offline'
            : (live.isLiveSynced ? 'Live DB' : 'Cached offline');

        return Scaffold(
          appBar: UniversalHeader(
            title: loc.translate('shelter_details'),
            showBackButton: true,
            actions: [
              HeaderActionButton(
                tooltip: 'Share shelter details',
                icon: Icons.share_rounded,
                onPressed: () async {
                  final shareText =
                      '${live.name}\n'
                      '${live.address}\n'
                      'Occupancy: ${live.currentOccupancy}/${live.maxCapacity} ($percentInt%)\n'
                      'Phone: ${live.phone}\n'
                      'Coordinates: ${live.location.latitude.toStringAsFixed(5)}, ${live.location.longitude.toStringAsFixed(5)}';
                  await Clipboard.setData(ClipboardData(text: shareText));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${loc.translate('shelter_details_copied')}"${live.name}"${loc.translate('copied_to_clipboard')}',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          body: SafeArea(
            child: ResponsiveContent(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s16, AppTokens.s16, 96),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      image: true,
                      label: 'Photo of ${live.name} relief camp',
                      child: ClipRRect(
                        borderRadius: AppTokens.borderRadiusMd,
                        child: Image.asset(
                          'assets/images/shelter.jpg',
                          height: 190,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          cacheWidth: 720,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTokens.s16),
                    Wrap(
                      spacing: AppTokens.s8,
                      runSpacing: AppTokens.s8,
                      children: [
                        RiskLevelBadge(level: risk, labelOverride: statusLabel),
                        VerifiedBadge(status: live.verification),
                        OfflineSavedBadge(label: cacheLabel),
                      ],
                    ),
                    const SizedBox(height: AppTokens.s12),
                    Text(live.name, style: theme.textTheme.headlineMedium),
                    if (live.description.isNotEmpty) ...[
                      const SizedBox(height: AppTokens.s8),
                      Text(live.description, style: theme.textTheme.bodyMedium),
                    ],
                    const SizedBox(height: AppTokens.s8),
                    Row(
                      children: [
                        Icon(Icons.location_on_outlined, size: 18, color: cs.primary),
                        const SizedBox(width: AppTokens.s4),
                        Expanded(
                          child: Text(
                            '${live.address} • ${live.distanceText} ${loc.translate('away')}',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.s16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () {
                          AppStateService.instance.startNavigationTo(live);
                          Navigator.pop(context);
                          widget.onOpenMap?.call();
                        },
                        icon: const Icon(Icons.directions_rounded),
                        label: Text(loc.translate('get_directions')),
                      ),
                    ),
                    const SizedBox(height: AppTokens.s16),
                    ResqCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: AppTokens.s8,
                            runSpacing: AppTokens.s8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(loc.translate('occupancy_status'), style: theme.textTheme.titleLarge),
                              RiskLevelBadge(level: risk, labelOverride: statusLabel, compact: true),
                            ],
                          ),
                          const SizedBox(height: AppTokens.s12),
                          CapacityBar(
                            ratio: live.ratio,
                            color: barColor,
                            leftLabel: '$percentInt% occupied',
                            rightLabel: '${live.currentOccupancy} / ${live.maxCapacity} ${loc.translate('beds')}',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTokens.s16),
                    ResqCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(loc.translate('available_facilities'), style: theme.textTheme.titleLarge),
                          const SizedBox(height: AppTokens.s12),
                          if (facilities.isEmpty)
                            Text(
                              loc.tr('No listed facilities'),
                              style: theme.textTheme.bodyMedium,
                            )
                          else
                            Wrap(
                              spacing: AppTokens.s8,
                              runSpacing: AppTokens.s8,
                              children: facilities.map((item) {
                                return Chip(
                                  avatar: Icon(item.$1, size: 18, color: cs.primary),
                                  label: Text(item.$2),
                                  backgroundColor: cs.surfaceContainerHigh,
                                );
                              }).toList(),
                            ),
                        ],
                      ),
                    ),
                    if (live.resources.isNotEmpty) ...[
                      const SizedBox(height: AppTokens.s16),
                      ResqCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(loc.tr('Available Resources'), style: theme.textTheme.titleLarge),
                            const SizedBox(height: AppTokens.s12),
                            Wrap(
                              spacing: AppTokens.s8,
                              runSpacing: AppTokens.s8,
                              children: live.resources.map((res) {
                                return Chip(
                                  avatar: Icon(Icons.inventory_2_outlined, size: 18, color: cs.primary),
                                  label: Text(loc.tr(res)),
                                  backgroundColor: cs.surfaceContainerHigh,
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppTokens.s16),
                    ResqCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(loc.translate('contact_info'), style: theme.textTheme.titleLarge),
                          const SizedBox(height: AppTokens.s12),
                          if (live.contactName.isNotEmpty) ...[
                            Row(
                              children: [
                                Icon(Icons.person_outline_rounded, size: 20, color: cs.primary),
                                const SizedBox(width: AppTokens.s12),
                                Expanded(child: Text(live.contactName, style: theme.textTheme.bodyMedium)),
                              ],
                            ),
                            const SizedBox(height: AppTokens.s12),
                          ],
                          InkWell(
                            borderRadius: AppTokens.borderRadiusSm,
                            onTap: live.phone.trim().isEmpty
                                ? null
                                : () async {
                                    final cleanNumber =
                                        live.phone.replaceAll(RegExp(r'[^0-9+]'), '');
                                    final uri = Uri(scheme: 'tel', path: cleanNumber);
                                    var launched = false;
                                    try {
                                      launched = await launchUrl(
                                        uri,
                                        mode: LaunchMode.externalApplication,
                                      );
                                    } catch (_) {}
                                    if (!launched) {
                                      await Clipboard.setData(
                                        ClipboardData(text: live.phone),
                                      );
                                    }
                                    if (!context.mounted || launched) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${loc.tr('Phone copied')}: ${live.phone}',
                                        ),
                                      ),
                                    );
                                  },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: AppTokens.s4),
                              child: Row(
                                children: [
                                  Icon(Icons.phone_outlined, size: 20, color: cs.primary),
                                  const SizedBox(width: AppTokens.s12),
                                  Expanded(
                                    child: Text(
                                      live.phone.isEmpty ? loc.tr('Contact not listed') : live.phone,
                                      style: theme.textTheme.bodyLarge,
                                    ),
                                  ),
                                  if (live.phone.isNotEmpty)
                                    Icon(Icons.call_outlined, size: 18, color: cs.primary),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppTokens.s12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.access_time_rounded, size: 20, color: cs.primary),
                              const SizedBox(width: AppTokens.s12),
                              Expanded(child: Text(live.intakeNote, style: theme.textTheme.bodyMedium)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (live.criticalNote.isNotEmpty) ...[
                      const SizedBox(height: AppTokens.s16),
                      ResqCard(
                        backgroundColor: c.riskMediumBg,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded, color: c.riskMediumText),
                            const SizedBox(width: AppTokens.s12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    loc.tr('Access Advisory'),
                                    style: theme.textTheme.titleSmall?.copyWith(color: c.riskMediumText),
                                  ),
                                  const SizedBox(height: AppTokens.s4),
                                  Text(
                                    live.criticalNote,
                                    style: theme.textTheme.bodyMedium?.copyWith(color: c.riskMediumText),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppTokens.s16),
                    ResqCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 180,
                            child: FlutterMap(
                              options: MapOptions(
                                initialCenter: live.location,
                                initialZoom: 14.5,
                                interactionOptions: const InteractionOptions(
                                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                                ),
                              ),
                              children: [
                                buildOfflineMapTileLayer(context),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: live.location,
                                      width: 44,
                                      height: 44,
                                      child: ResqSquircleIcon(
                                        icon: Icons.night_shelter_rounded,
                                        size: 42,
                                        iconSize: 22,
                                        backgroundColor: cs.primary,
                                        foregroundColor: cs.onPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(AppTokens.s16),
                            child: SizedBox(
                              width: double.infinity,
                              child: FilledButton.tonalIcon(
                                onPressed: () {
                                  AppStateService.instance.startNavigationTo(live);
                                  Navigator.pop(context);
                                  widget.onOpenMap?.call();
                                },
                                icon: const Icon(Icons.navigation_rounded),
                                label: Text(loc.translate('navigate_now')),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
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
