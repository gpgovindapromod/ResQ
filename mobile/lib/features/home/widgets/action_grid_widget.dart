import 'package:flutter/material.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/resq_card.dart';

/// Wide Risk Map preview card followed by three equal quick-action tiles: Find Shelter, Report Incident, Safety Guide.
class ActionGridWidget extends StatelessWidget {
  final AppLocalizations loc;
  final VoidCallback onOpenMap;
  final VoidCallback onOpenShelters;
  final VoidCallback onOpenReport;
  final VoidCallback onOpenSafety;

  const ActionGridWidget({
    super.key,
    required this.loc,
    required this.onOpenMap,
    required this.onOpenShelters,
    required this.onOpenReport,
    required this.onOpenSafety,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final isDark = theme.brightness == Brightness.dark;

    final tiles = [
      (
        title: loc.translate('find_shelter'),
        icon: Icons.night_shelter_rounded,
        iconBg: isDark ? c.infoBg : c.headerBg,
        iconFg: isDark ? c.infoText : c.onHeader,
        onTap: onOpenShelters,
      ),
      (
        title: loc.translate('report_incident'),
        icon: Icons.cell_tower_rounded,
        iconBg: isDark ? c.riskMediumBg : c.riskMedium,
        iconFg: isDark ? c.riskMediumText : c.onHeader,
        onTap: onOpenReport,
      ),
      (
        title: 'Safety Guide',
        icon: Icons.health_and_safety_rounded,
        iconBg: isDark ? c.riskLowBg : c.riskLow,
        iconFg: isDark ? c.riskLowText : c.onHeader,
        onTap: onOpenSafety,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Wide Risk Map card with static backwater map preview
        Semantics(
          button: true,
          label: '${loc.translate('view_risk_map')}: Flood zones, shelters and blocked roads',
          child: ResqCard(
            onTap: onOpenMap,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 92,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Semantics(
                        image: true,
                        label: 'Kollam risk map preview',
                        child: Image.asset(
                          'assets/images/kollam_map.jpg',
                          fit: BoxFit.cover,
                        ),
                      ),
                      Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: const EdgeInsets.all(AppTokens.s8),
                          child: Chip(
                            avatar: Icon(Icons.layers_rounded, size: 16, color: cs.onPrimaryContainer),
                            label: const Text('Live Layers'),
                            backgroundColor: cs.primaryContainer,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppTokens.s12),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: isDark ? c.infoBg : c.headerBg,
                          borderRadius: AppTokens.borderRadiusSm,
                        ),
                        alignment: Alignment.center,
                        child: Icon(Icons.map_rounded, color: isDark ? c.infoText : c.onHeader, size: 22),
                      ),
                      const SizedBox(width: AppTokens.s12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(loc.translate('view_risk_map'), style: theme.textTheme.titleMedium),
                            Text(
                              'Risk zones, shelters & blocked roads',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(Icons.arrow_forward_rounded, size: 18, color: cs.primary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppTokens.s12),
        // Three equal tiles (switches gracefully to Wrap on narrow 320dp at extreme 2.0x scale)
        LayoutBuilder(
          builder: (context, constraints) {
            final useSingleRow =
                constraints.maxWidth >= 280 && MediaQuery.textScalerOf(context).scale(14) <= 22;
            if (useSingleRow) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _QuickTile(
                        title: tiles[0].title,
                        icon: tiles[0].icon,
                        iconBg: tiles[0].iconBg,
                        iconFg: tiles[0].iconFg,
                        onTap: tiles[0].onTap,
                      ),
                    ),
                    const SizedBox(width: AppTokens.s8),
                    Expanded(
                      child: _QuickTile(
                        title: tiles[1].title,
                        icon: tiles[1].icon,
                        iconBg: tiles[1].iconBg,
                        iconFg: tiles[1].iconFg,
                        onTap: tiles[1].onTap,
                      ),
                    ),
                    const SizedBox(width: AppTokens.s8),
                    Expanded(
                      child: _QuickTile(
                        title: tiles[2].title,
                        icon: tiles[2].icon,
                        iconBg: tiles[2].iconBg,
                        iconFg: tiles[2].iconFg,
                        onTap: tiles[2].onTap,
                      ),
                    ),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: tiles
                  .map((t) => Padding(
                        padding: const EdgeInsets.only(bottom: AppTokens.s8),
                        child: _QuickTile(
                          title: t.title,
                          icon: t.icon,
                          iconBg: t.iconBg,
                          iconFg: t.iconFg,
                          onTap: t.onTap,
                        ),
                      ))
                  .toList(),
            );
          },
        ),
      ],
    );
  }
}

class _QuickTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final VoidCallback onTap;

  const _QuickTile({
    required this.title,
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      button: true,
      label: title,
      child: ResqCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: AppTokens.s12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 84),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: AppTokens.borderRadiusSm,
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: iconFg, size: 21),
              ),
              const SizedBox(height: AppTokens.s8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
