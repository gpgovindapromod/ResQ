import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/routes/app_router.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  static const Duration _splashDuration = Duration(seconds: 3);

  Timer? _timer;
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
    LocationService.instance.initOnAppStart(promptSettingsIfDisabled: true);
    _timer = Timer(_splashDuration, _routeNext);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _routeNext() async {
    final loggedIn = await AuthService.isLoggedIn();
    final onboarded = await AuthService.isOnboardingDone();
    if (!mounted) return;
    if (loggedIn) {
      Navigator.pushReplacementNamed(context, AppRouter.shell);
    } else if (onboarded) {
      Navigator.pushReplacementNamed(context, AppRouter.auth);
    } else {
      Navigator.pushReplacementNamed(context, AppRouter.onboarding);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final loc = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: c.headerBg,
      body: Stack(
        children: [
          // Calm layered backwater wave silhouette gliding softly along the bottom
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => CustomPaint(
                painter: _BackwaterBackdropPainter(
                  phase: _controller.value * math.pi * 2,
                  backWaveColor: c.onHeader.withValues(alpha: 0.06),
                  frontWaveColor: c.onHeader.withValues(alpha: 0.11),
                  glowColor: c.onHeader.withValues(alpha: 0.05),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.s24,
                  vertical: AppTokens.s24,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Subtle region eyebrow
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.s12,
                          vertical: AppTokens.s4,
                        ),
                        decoration: BoxDecoration(
                          color: c.headerActionBg,
                          borderRadius: AppTokens.borderRadiusPill,
                          border: Border.all(color: c.headerActionBorder),
                        ),
                        child: Text(
                          context.tr('KERALA FLOOD & RELIEF'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: c.onHeader,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppTokens.s32),
                      // Centerpiece logo emblem with quiet sonar pulse rings
                      SizedBox(
                        width: 148,
                        height: 148,
                        child: AnimatedBuilder(
                          animation: _controller,
                          builder: (context, child) {
                            final t = _controller.value;
                            final outerScale = 0.85 + t * 0.45;
                            final outerOpacity = (1.0 - t).clamp(0.0, 1.0) * 0.35;
                            return Stack(
                              alignment: Alignment.center,
                              children: [
                                Transform.scale(
                                  scale: outerScale,
                                  child: Container(
                                    width: 112,
                                    height: 112,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: c.onHeader.withValues(alpha: outerOpacity),
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 108,
                                  height: 108,
                                  decoration: BoxDecoration(
                                    color: c.headerActionBg,
                                    borderRadius: AppTokens.borderRadiusLg,
                                    border: Border.all(color: c.headerActionBorder),
                                  ),
                                ),
                                child!,
                              ],
                            );
                          },
                          child: Semantics(
                            label: 'ResQ Kerala Disaster Relief Logo',
                            child: Material(
                              color: cs.surface,
                              elevation: 8,
                              shadowColor: cs.shadow,
                              shape: const RoundedRectangleBorder(
                                borderRadius: AppTokens.borderRadiusMd,
                              ),
                              child: SizedBox(
                                width: 84,
                                height: 84,
                                child: Center(
                                  child: Icon(
                                    Icons.health_and_safety_rounded,
                                    size: 46,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppTokens.s24),
                      Text(
                        loc.translate('resq'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: c.onHeader,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: AppTokens.s8),
                      Text(
                        loc.translate('predict_respond_recover'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: c.onHeaderMuted,
                        ),
                      ),
                      const SizedBox(height: AppTokens.s32),
                      // Minimal translucent progress bar at the bottom
                      SizedBox(
                        width: 140,
                        child: ClipRRect(
                          borderRadius: AppTokens.borderRadiusPill,
                          child: LinearProgressIndicator(
                            minHeight: 4,
                            color: c.onHeader,
                            backgroundColor: c.headerActionBg,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppTokens.s12),
                      Text(
                        loc.translate('initializing_core_systems'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: c.onHeaderMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BackwaterBackdropPainter extends CustomPainter {
  final double phase;
  final Color backWaveColor;
  final Color frontWaveColor;
  final Color glowColor;

  const _BackwaterBackdropPainter({
    required this.phase,
    required this.backWaveColor,
    required this.frontWaveColor,
    required this.glowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle top ambient circle glow (zero gradients, crisp flat layer)
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.36),
      size.width * 0.48,
      Paint()..color = glowColor,
    );

    _drawWave(
      canvas: canvas,
      size: size,
      baseRatio: 0.80,
      amplitude: 14,
      phaseOffset: phase,
      color: backWaveColor,
    );
    _drawWave(
      canvas: canvas,
      size: size,
      baseRatio: 0.86,
      amplitude: 11,
      phaseOffset: phase + 1.8,
      color: frontWaveColor,
    );
  }

  void _drawWave({
    required Canvas canvas,
    required Size size,
    required double baseRatio,
    required double amplitude,
    required double phaseOffset,
    required Color color,
  }) {
    final path = Path();
    final baseY = size.height * baseRatio;
    path.moveTo(0, baseY);
    for (double x = 0; x <= size.width; x += 8) {
      final y = baseY + math.sin((x / size.width) * math.pi * 2 + phaseOffset) * amplitude;
      path.lineTo(x, y);
    }
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BackwaterBackdropPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.backWaveColor != backWaveColor ||
      oldDelegate.frontWaveColor != frontWaveColor ||
      oldDelegate.glowColor != glowColor;
}
