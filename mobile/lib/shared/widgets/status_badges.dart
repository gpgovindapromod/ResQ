import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';

/// Displays risk severity with green/amber/red color + icon + text label (never color alone).
class RiskLevelBadge extends StatelessWidget {
  final RiskLevel level;
  final String? labelOverride;
  final bool compact;

  const RiskLevelBadge({
    super.key,
    required this.level,
    this.labelOverride,
    this.compact = false,
  });

  static (Color fg, Color bg, Color text, IconData icon, String defaultLabel) resolve(
    BuildContext context,
    RiskLevel level,
  ) {
    final c = context.resqColors;
    switch (level) {
      case RiskLevel.low:
        return (c.riskLow, c.riskLowBg, c.riskLowText, Icons.check_circle_rounded, context.tr('LOW RISK'));
      case RiskLevel.medium:
        return (c.riskMedium, c.riskMediumBg, c.riskMediumText, Icons.warning_amber_rounded, context.tr('MEDIUM RISK'));
      case RiskLevel.high:
        return (c.riskHigh, c.riskHighBg, c.riskHighText, Icons.error_rounded, context.tr('HIGH RISK'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (fg, bg, text, icon, defaultLabel) = resolve(context, level);
    final label = labelOverride != null ? context.tr(labelOverride!) : defaultLabel;

    return Semantics(
      label: label,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? AppTokens.s8 : AppTokens.s12,
          vertical: compact ? AppTokens.s4 : AppTokens.s8,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: AppTokens.borderRadiusPill,
          border: Border.all(color: fg.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 14 : 16, color: text),
            const SizedBox(width: AppTokens.s4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (compact ? theme.textTheme.labelSmall : theme.textTheme.labelMedium)?.copyWith(
                  color: text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows Verified / Community / Unverified trust badge with icon + label.
class VerifiedBadge extends StatelessWidget {
  final VerificationStatus status;
  final String? customLabel;

  const VerifiedBadge({
    super.key,
    required this.status,
    this.customLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.resqColors;

    final (Color bg, Color fg, IconData icon, String defaultLabel) = switch (status) {
      VerificationStatus.verified => (c.infoBg, c.infoText, Icons.verified_rounded, 'Verified'),
      VerificationStatus.community => (c.riskMediumBg, c.riskMediumText, Icons.groups_rounded, 'Community'),
      VerificationStatus.unverified => (
          theme.colorScheme.surfaceContainerHigh,
          theme.colorScheme.onSurfaceVariant,
          Icons.help_outline_rounded,
          'Unverified'
        ),
      VerificationStatus.rejected => (
          c.riskHighBg,
          c.riskHighText,
          Icons.cancel_rounded,
          'Rejected'
        ),
    };

    final label = context.tr(customLabel ?? defaultLabel);

    return Semantics(
      label: 'Verification status: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: AppTokens.s4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: AppTokens.borderRadiusPill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: AppTokens.s4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Indicator badge for items queued or cached locally while offline.
class OfflineSavedBadge extends StatelessWidget {
  final String label;

  const OfflineSavedBadge({super.key, this.label = 'Saved offline'});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.resqColors;
    final translatedLabel = context.tr(label);
    return Semantics(
      label: translatedLabel,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: AppTokens.s4),
        decoration: BoxDecoration(
          color: c.riskMediumBg,
          borderRadius: AppTokens.borderRadiusPill,
          border: Border.all(color: c.riskMedium.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 14, color: c.riskMediumText),
            const SizedBox(width: AppTokens.s4),
            Flexible(
              child: Text(
                translatedLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(color: c.riskMediumText, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Global online/offline status banner with optional queued count and sync action.
class ConnectivityBanner extends StatelessWidget {
  final bool isOffline;
  final int queuedCount;
  final VoidCallback? onSyncOrGoOnline;

  const ConnectivityBanner({
    super.key,
    required this.isOffline,
    this.queuedCount = 0,
    this.onSyncOrGoOnline,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.resqColors;
    if (!isOffline && queuedCount == 0) return const SizedBox.shrink();

    final bg = isOffline ? c.riskMediumBg : c.infoBg;
    final fg = isOffline ? c.riskMediumText : c.infoText;
    final icon = isOffline ? Icons.wifi_off_rounded : Icons.sync_rounded;
    final rawMessage = isOffline
        ? (queuedCount > 0
            ? 'Offline mode • $queuedCount report(s) saved offline'
            : 'Offline mode • Cached maps & shelters active')
        : '$queuedCount offline report(s) ready to sync';
    final message = context.tr(rawMessage);

    return Semantics(
      liveRegion: true,
      label: message,
      child: Material(
        color: bg,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.s16, vertical: AppTokens.s4),
            child: Row(
              children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: AppTokens.s8),
                Expanded(
                  child: Wrap(
                    spacing: AppTokens.s8,
                    runSpacing: AppTokens.s4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        message,
                        style: theme.textTheme.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w700),
                      ),
                      if (onSyncOrGoOnline != null)
                        TextButton(
                          onPressed: onSyncOrGoOnline,
                          style: TextButton.styleFrom(
                            foregroundColor: fg,
                            minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
                          ),
                          child: Text(context.tr(isOffline ? 'Go Online' : 'Sync')),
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
