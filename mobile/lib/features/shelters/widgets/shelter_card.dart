import 'package:flutter/material.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/app_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/resq_card.dart';
import '../../../shared/widgets/status_badges.dart';

/// Unified ShelterCard used across Home, Shelters, and Map previews.
class ShelterCard extends StatelessWidget {
  final ShelterInfo shelter;
  final VoidCallback onViewDetails;
  final VoidCallback onDirections;

  const ShelterCard({
    super.key,
    required this.shelter,
    required this.onViewDetails,
    required this.onDirections,
  });

  static (RiskLevel risk, String label) statusInfo(ShelterAvailability availability) {
    return switch (availability) {
      ShelterAvailability.open => (RiskLevel.low, 'OPEN'),
      ShelterAvailability.fillingFast => (RiskLevel.medium, 'FILLING FAST'),
      ShelterAvailability.full => (RiskLevel.high, 'FULL'),
      ShelterAvailability.closed => (RiskLevel.high, 'CLOSED'),
      ShelterAvailability.standby => (RiskLevel.medium, 'STANDBY'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);
    final (risk, statusLabel) = statusInfo(shelter.availability);
    final (barColor, _, _, _, _) = RiskLevelBadge.resolve(context, risk);

    return ResqCard(
      onTap: onViewDetails,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppTokens.s8,
            runSpacing: AppTokens.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RiskLevelBadge(level: risk, labelOverride: statusLabel, compact: true),
              VerifiedBadge(status: shelter.verification),
            ],
          ),
          const SizedBox(height: AppTokens.s12),
          Text(shelter.name, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppTokens.s4),
          Row(
            children: [
              Icon(Icons.location_on_outlined, size: 16, color: cs.primary),
              const SizedBox(width: AppTokens.s4),
              Expanded(
                child: Text(
                  '${shelter.distanceText} ${loc.translate('away')} • ${shelter.address}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.s12),
          CapacityBar(
            ratio: shelter.ratio,
            color: barColor,
            leftLabel: loc.translate('capacity'),
            rightLabel: '${shelter.currentOccupancy} / ${shelter.maxCapacity}',
          ),
          const SizedBox(height: AppTokens.s12),
          Wrap(
            spacing: AppTokens.s8,
            runSpacing: AppTokens.s8,
            children: shelter.amenities.map((a) {
              return Chip(
                label: Text(context.tr(a)),
                backgroundColor: cs.surfaceContainerHigh,
                visualDensity: VisualDensity.compact,
              );
            }).toList(),
          ),
          const SizedBox(height: AppTokens.s12),
          Wrap(
            spacing: AppTokens.s8,
            runSpacing: AppTokens.s8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: onViewDetails,
                child: Text(loc.translate('view_details')),
              ),
              FilledButton.tonalIcon(
                onPressed: onDirections,
                icon: const Icon(Icons.directions_rounded, size: 18),
                label: Text(loc.translate('directions')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
