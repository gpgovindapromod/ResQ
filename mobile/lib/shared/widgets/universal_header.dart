import 'package:flutter/material.dart';
import '../../core/data/mock_data.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/theme/app_theme.dart';
import 'language_dialog.dart';
import 'resq_card.dart';
import 'status_badges.dart';

/// Distinct brand-teal header with circular translucent action buttons and a curved transition into the body sheet.
class UniversalHeader extends StatelessWidget implements PreferredSizeWidget {
  static const double _toolbarHeight = 64;
  static const double _curveHeight = AppTokens.s16;

  final String? title;
  final Widget? titleWidget;
  final bool showBackButton;
  final List<Widget>? actions;
  final VoidCallback? onOpenAlerts;
  final VoidCallback? onOpenMap;

  const UniversalHeader({
    super.key,
    this.title,
    this.titleWidget,
    this.showBackButton = true,
    this.actions,
    this.onOpenAlerts,
    this.onOpenMap,
  });

  void _showNotificationsModal(BuildContext context) {
    final theme = Theme.of(context);
    final loc = AppLocalizations.of(context);
    final state = AppStateService.instance;
    final visibleAlerts = MockData.alerts.where((alert) {
      if (alert.severity == AlertSeverity.high) return state.emergencyAlerts;
      if (alert.severity == AlertSeverity.medium) return state.nearbyAlerts;
      return state.shelterUpdates || state.emergencyAlerts;
    }).take(3).toList();

    showResqModalSheet<void>(
      context: context,
      builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    loc.translate('emergency_broadcasts'),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: loc.translate('close'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const Divider(),
            const SizedBox(height: AppTokens.s8),
            if (visibleAlerts.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.s12),
                child: Text(
                  loc.tr('Alert notifications are currently muted in Profile preferences.'),
                  style: theme.textTheme.bodyMedium,
                ),
              )
            else
              ...visibleAlerts.map((alert) {
              final riskLevel = switch (alert.severity) {
                AlertSeverity.high => RiskLevel.high,
                AlertSeverity.medium => RiskLevel.medium,
                AlertSeverity.low => RiskLevel.low,
              };
              return Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.s8),
                child: ListTile(
                  minTileHeight: AppTokens.minTouchTarget,
                  shape: AppTokens.shapeSm,
                  tileColor: theme.colorScheme.surfaceContainerLow,
                  title: Text(alert.title, style: theme.textTheme.titleSmall),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: AppTokens.s4),
                      Text('${alert.area} • ${alert.timestamp}', style: theme.textTheme.bodySmall),
                      const SizedBox(height: AppTokens.s4),
                      Wrap(
                        spacing: AppTokens.s8,
                        runSpacing: AppTokens.s4,
                        children: [
                          RiskLevelBadge(level: riskLevel, compact: true),
                          VerifiedBadge(status: alert.verification),
                        ],
                      ),
                    ],
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    onOpenAlerts?.call();
                  },
                ),
              );
            }),
          ],
        ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.resqColors;
    final canPop = Navigator.canPop(context);
    final hasBack = showBackButton && canPop;

    return AnimatedBuilder(
      animation: AppStateService.instance,
      builder: (context, _) {
        final state = AppStateService.instance;
        return AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: _toolbarHeight,
          titleSpacing: hasBack ? AppTokens.s4 : AppTokens.s16,
          backgroundColor: c.headerBg,
          foregroundColor: c.onHeader,
          surfaceTintColor: c.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: IconThemeData(color: c.onHeader),
          actionsIconTheme: IconThemeData(color: c.onHeader),
          leading: hasBack
              ? HeaderActionButton(
                  tooltip: 'Back',
                  icon: Icons.arrow_back_rounded,
                  onPressed: () => Navigator.pop(context),
                )
              : (onOpenMap != null
                  ? HeaderActionButton(
                      tooltip: 'Open map',
                      icon: Icons.location_on_rounded,
                      onPressed: onOpenMap!,
                    )
                  : null),
          title: titleWidget ??
              Text(
                context.tr(title ?? 'ResQ'),
                style: theme.textTheme.titleLarge?.copyWith(color: c.onHeader),
                overflow: TextOverflow.ellipsis,
              ),
          actions: [
            ...(actions ??
                [
                  if (state.isOffline)
                    HeaderActionButton(
                      tooltip: 'Offline mode active (tap to go online)',
                      icon: Icons.cloud_off_rounded,
                      iconColor: theme.colorScheme.onPrimary,
                      onPressed: () => state.toggleOffline(false),
                    ),
                  HeaderActionButton(
                    tooltip: 'Select language',
                    icon: Icons.translate_rounded,
                    onPressed: () => showLanguagePickerDialog(context),
                  ),
                  HeaderActionButton(
                    tooltip: 'Emergency alerts',
                    icon: Icons.notifications_outlined,
                    onPressed: onOpenAlerts ?? () => _showNotificationsModal(context),
                  ),
                ]),
            const SizedBox(width: AppTokens.s8),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(_curveHeight),
            child: Container(
              height: _curveHeight,
              width: double.infinity,
              color: c.headerBg,
              child: Container(
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppTokens.radiusLg),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(_toolbarHeight + _curveHeight);
}

class HeaderActionButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color? iconColor;
  final Color? backgroundColor;

  const HeaderActionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconColor,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.resqColors;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: const EdgeInsets.all(AppTokens.s4),
      icon: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: backgroundColor ?? c.headerActionBg,
          shape: BoxShape.circle,
          border: Border.all(color: c.headerActionBorder),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 20, color: iconColor ?? c.onHeader),
      ),
    );
  }
}
