import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/offline_map_tile_provider.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';
import 'widgets/shelter_card.dart';

class ShelterDetailsScreen extends StatelessWidget {
  final ShelterInfo shelter;
  final VoidCallback? onOpenMap;

  const ShelterDetailsScreen({
    super.key,
    required this.shelter,
    this.onOpenMap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final loc = AppLocalizations.of(context);
    final (risk, statusLabel) = ShelterCard.statusInfo(shelter.availability);
    final (barColor, _, _, _, _) = RiskLevelBadge.resolve(context, risk);
    final percentInt = (shelter.ratio * 100).round();

    final facilities = [
      (Icons.restaurant_rounded, loc.translate('food')),
      (Icons.water_drop_rounded, loc.translate('water')),
      (Icons.medical_services_rounded, loc.translate('medical')),
      (Icons.wc_rounded, loc.translate('restrooms')),
      (Icons.power_rounded, loc.translate('power')),
      (Icons.wifi_rounded, loc.translate('wifi')),
    ];

    return Scaffold(
      appBar: UniversalHeader(
        title: loc.translate('shelter_details'),
        showBackButton: true,
        actions: [
          HeaderActionButton(
            tooltip: 'Share shelter details',
            icon: Icons.share_rounded,
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '${loc.translate('shelter_details_copied')}"${shelter.name}"${loc.translate('copied_to_clipboard')}',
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
                  label: 'Photo of ${shelter.name} relief camp',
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
                    VerifiedBadge(status: shelter.verification),
                    const OfflineSavedBadge(label: 'Cached offline'),
                  ],
                ),
                const SizedBox(height: AppTokens.s12),
                Text(shelter.name, style: theme.textTheme.headlineMedium),
                const SizedBox(height: AppTokens.s8),
                Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 18, color: cs.primary),
                    const SizedBox(width: AppTokens.s4),
                    Expanded(
                      child: Text(
                        '${shelter.address} • ${shelter.distanceText} ${loc.translate('away')}',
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
                      AppStateService.instance.startNavigationTo(shelter);
                      Navigator.pop(context);
                      onOpenMap?.call();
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
                        ratio: shelter.ratio,
                        color: barColor,
                        leftLabel: '$percentInt% occupied',
                        rightLabel: '${shelter.currentOccupancy} / ${shelter.maxCapacity} ${loc.translate('beds')}',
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
                const SizedBox(height: AppTokens.s16),
                ResqCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(loc.translate('contact_info'), style: theme.textTheme.titleLarge),
                      const SizedBox(height: AppTokens.s12),
                      Row(
                        children: [
                          Icon(Icons.phone_outlined, size: 20, color: cs.primary),
                          const SizedBox(width: AppTokens.s12),
                          Expanded(child: Text(shelter.phone, style: theme.textTheme.bodyLarge)),
                        ],
                      ),
                      const SizedBox(height: AppTokens.s12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.access_time_rounded, size: 20, color: cs.primary),
                          const SizedBox(width: AppTokens.s12),
                          Expanded(child: Text(shelter.intakeNote, style: theme.textTheme.bodyMedium)),
                        ],
                      ),
                    ],
                  ),
                ),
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
                              'Access Advisory',
                              style: theme.textTheme.titleSmall?.copyWith(color: c.riskMediumText),
                            ),
                            const SizedBox(height: AppTokens.s4),
                            Text(
                              shelter.criticalNote,
                              style: theme.textTheme.bodyMedium?.copyWith(color: c.riskMediumText),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTokens.s16),
                ResqCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SizedBox(
                        height: 180,
                        child: FlutterMap(
                          options: MapOptions(
                            initialCenter: shelter.location,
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
                                  point: shelter.location,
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
                              AppStateService.instance.startNavigationTo(shelter);
                              Navigator.pop(context);
                              onOpenMap?.call();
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
  }
}
