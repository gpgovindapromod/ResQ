import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/app_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/status_badges.dart';

/// Focal hero flood-risk card with soft backwater wave graphic, risk badge, area, and offline age.
class HeroRiskCard extends StatelessWidget {
  final FloodRiskInfo risk;
  final bool isOffline;
  final VoidCallback? onTap;

  const HeroRiskCard({
    super.key,
    required this.risk,
    required this.isOffline,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final (fg, bg, textColor, icon, defaultLabel) = RiskLevelBadge.resolve(context, risk.level);

    final String headline = switch (risk.level) {
      RiskLevel.low => 'Low Risk',
      RiskLevel.medium => 'Medium Risk',
      RiskLevel.high => 'High Risk',
    };

    final double waveHeightRatio = switch (risk.level) {
      RiskLevel.low => 0.28,
      RiskLevel.medium => 0.54,
      RiskLevel.high => 0.78,
    };

    final String timeNote = isOffline
        ? 'Offline • Data from ${risk.updatedAt.replaceFirst("Updated ", "")}'
        : risk.updatedAt;

    return Semantics(
      container: true,
      liveRegion: true,
      label: '$headline in ${risk.areaName}. $timeNote. ${risk.disclaimer}',
      child: Material(
        color: cs.surfaceContainerLow,
        surfaceTintColor: c.transparent,
        shadowColor: cs.shadow,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: AppTokens.borderRadiusMd,
          side: BorderSide(color: fg.withValues(alpha: 0.28)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppTokens.borderRadiusMd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Soft backwater wave graphic showing level calmly without gradients or clutter
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 76),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _BackwaterWavePainter(
                          waveColor: fg.withValues(alpha: 0.16),
                          secondaryWaveColor: bg.withValues(alpha: 0.85),
                          levelRatio: waveHeightRatio,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.s16,
                        vertical: AppTokens.s12,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: AppTokens.s8,
                          runSpacing: AppTokens.s8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            RiskLevelBadge(level: risk.level, labelOverride: defaultLabel),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppTokens.s8,
                                vertical: AppTokens.s4,
                              ),
                              decoration: BoxDecoration(
                                color: isOffline ? c.riskMediumBg : cs.surface,
                                borderRadius: AppTokens.borderRadiusPill,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isOffline ? Icons.cloud_off_rounded : Icons.schedule_rounded,
                                    size: 14,
                                    color: isOffline ? c.riskMediumText : cs.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: AppTokens.s4),
                                  Flexible(
                                    child: Text(
                                      context.tr(timeNote),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: isOffline ? c.riskMediumText : cs.onSurfaceVariant,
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
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppTokens.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: AppTokens.borderRadiusSm,
                            border: Border.all(color: fg.withValues(alpha: 0.22)),
                          ),
                          alignment: Alignment.center,
                          child: Icon(icon, color: textColor, size: 24),
                        ),
                        const SizedBox(width: AppTokens.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr(headline),
                                style: theme.textTheme.headlineMedium?.copyWith(color: textColor),
                              ),
                              Text(
                                context.tr(risk.areaName),
                                style: theme.textTheme.titleSmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.s12),
                    Text(context.tr(risk.description), style: theme.textTheme.bodyMedium),
                    const SizedBox(height: AppTokens.s12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.s12,
                        vertical: AppTokens.s8,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: AppTokens.borderRadiusSm,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.auto_awesome_outlined, size: 16, color: cs.onSurfaceVariant),
                          const SizedBox(width: AppTokens.s8),
                          Expanded(
                            child: Text(context.tr(risk.disclaimer), style: theme.textTheme.bodySmall),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BackwaterWavePainter extends CustomPainter {
  final Color waveColor;
  final Color secondaryWaveColor;
  final double levelRatio;

  _BackwaterWavePainter({
    required this.waveColor,
    required this.secondaryWaveColor,
    required this.levelRatio,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final baseY = size.height * (1.0 - levelRatio.clamp(0.15, 0.88));

    final backPath = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 4) {
      final y = baseY - 5 + math.sin((x / size.width) * math.pi * 2.2) * 5;
      backPath.lineTo(x, y);
    }
    backPath.lineTo(size.width, size.height);
    backPath.close();
    canvas.drawPath(backPath, Paint()..color = secondaryWaveColor);

    final frontPath = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 4) {
      final y = baseY + 4 + math.cos((x / size.width) * math.pi * 2.5) * 4;
      frontPath.lineTo(x, y);
    }
    frontPath.lineTo(size.width, size.height);
    frontPath.close();
    canvas.drawPath(frontPath, Paint()..color = waveColor);
  }

  @override
  bool shouldRepaint(covariant _BackwaterWavePainter oldDelegate) {
    return oldDelegate.levelRatio != levelRatio ||
        oldDelegate.waveColor != waveColor ||
        oldDelegate.secondaryWaveColor != secondaryWaveColor;
  }
}
