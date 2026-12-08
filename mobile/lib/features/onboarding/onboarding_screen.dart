import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/routes/app_router.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/language_dialog.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/universal_header.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;
  UserRole _selectedRole = AppStateService.instance.role;

  static const _slides = [
    (
      badge: 'LIVE FORECASTS',
      icon: Icons.flood_rounded,
      title: 'Kerala Flood Risk & Live Alerts',
      subtitle:
          'Check AI-assisted flood risk zones, KSDMA advisories, and blocked roads across your district — even offline.',
      highlights: [
        (icon: Icons.waves_rounded, text: 'Ashtamudi & basin-level flood outlook'),
        (icon: Icons.campaign_outlined, text: 'Verified KSDMA advisories & road blocks'),
        (icon: Icons.cloud_off_rounded, text: 'Cached regional risk updates offline'),
      ],
    ),
    (
      badge: 'RAPID RESPONSE',
      icon: Icons.night_shelter_rounded,
      title: 'Shelters, Reporting & 2-Tap SOS',
      subtitle:
          'Locate open relief camps with live bed availability, queue incidents offline, and trigger 112 SOS in two taps.',
      highlights: [
        (icon: Icons.directions_rounded, text: 'Road-following directions to open camps'),
        (icon: Icons.add_a_photo_outlined, text: 'GPS-tagged incident queue even without network'),
        (icon: Icons.emergency_rounded, text: '1-tap SOS dock with 112, 1077 & 108 helplines'),
      ],
    ),
    (
      badge: 'PERSONALIZED HUB',
      icon: Icons.groups_rounded,
      title: 'Choose Your Role in ResQ',
      subtitle:
          'Tailor your home dashboard and tools for Citizens, Volunteers, NGOs, Authorities, or Donors.',
      highlights: <(IconData, String)>[],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishOnboarding() async {
    await AppStateService.instance.setRole(_selectedRole);
    await AuthService.setOnboardingDone(true);
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRouter.auth);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final isLast = _pageIndex == _slides.length - 1;

    return Scaffold(
      appBar: UniversalHeader(
        title: 'ResQ Kerala',
        showBackButton: false,
        actions: [
          HeaderActionButton(
            tooltip: 'Select language',
            icon: Icons.translate_rounded,
            onPressed: () => showLanguagePickerDialog(context),
          ),
          if (!isLast)
            Center(
              child: TextButton(
                onPressed: () => _pageController.animateToPage(
                  _slides.length - 1,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                ),
                style: TextButton.styleFrom(
                  foregroundColor: c.onHeader,
                  minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 88),
                  child: Text(
                    context.tr('Skip'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContent(
          child: Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _pageIndex = i),
                  itemBuilder: (context, index) {
                    final slide = _slides[index];
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppTokens.s16,
                        AppTokens.s12,
                        AppTokens.s16,
                        AppTokens.s24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Deep Backwater Teal Hero Banner matching Splash & Hub cards
                          ResqCard(
                            padding: EdgeInsets.zero,
                            backgroundColor: c.headerBg,
                            elevation: 3,
                            borderSide: BorderSide.none,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _OnboardingWavePainter(
                                      waveColor: c.onHeader.withValues(alpha: 0.08),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(AppTokens.s24),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: AppTokens.s8,
                                        runSpacing: AppTokens.s8,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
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
                                              context.tr(slide.badge),
                                              style: theme.textTheme.labelSmall?.copyWith(
                                                color: c.onHeader,
                                                letterSpacing: 0.8,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            context.tr('Step ${index + 1} of ${_slides.length}'),
                                            style: theme.textTheme.labelSmall?.copyWith(
                                              color: c.onHeaderMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppTokens.s16),
                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        children: [
                                          Material(
                                            color: cs.surface,
                                            elevation: 3,
                                            shadowColor: cs.shadow,
                                            shape: const RoundedRectangleBorder(
                                              borderRadius: AppTokens.borderRadiusMd,
                                            ),
                                            child: SizedBox(
                                              width: 60,
                                              height: 60,
                                              child: Center(
                                                child: Icon(
                                                  slide.icon,
                                                  size: 32,
                                                  color: cs.primary,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: AppTokens.s16),
                                          Expanded(
                                            child: Text(
                                              context.tr(slide.title),
                                              style: theme.textTheme.headlineSmall?.copyWith(
                                                color: c.onHeader,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppTokens.s12),
                                      Text(
                                        context.tr(slide.subtitle),
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          color: c.onHeaderMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppTokens.s16),
                          if (index < _slides.length - 1)
                            ResqCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.tr('WHAT YOU CAN DO'),
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: AppTokens.s12),
                                  ...slide.highlights.map(
                                    (h) => Padding(
                                      padding: const EdgeInsets.only(bottom: AppTokens.s12),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: cs.primaryContainer,
                                              borderRadius: AppTokens.borderRadiusSm,
                                            ),
                                            alignment: Alignment.center,
                                            child: Icon(
                                              (h as ({IconData icon, String text})).icon,
                                              size: 20,
                                              color: cs.onPrimaryContainer,
                                            ),
                                          ),
                                          const SizedBox(width: AppTokens.s12),
                                          Expanded(
                                            child: Text(context.tr(h.text), style: theme.textTheme.bodyLarge),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (index == _slides.length - 1)
                            ...UserRole.values.map((role) {
                              final selected = _selectedRole == role;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: AppTokens.s12),
                                child: Semantics(
                                  selected: selected,
                                  button: true,
                                  label: '${role.label}: ${role.summary}',
                                  child: ResqCard(
                                    onTap: () => setState(() => _selectedRole = role),
                                    elevation: selected ? 2.5 : 1.0,
                                    backgroundColor: selected ? cs.primaryContainer : cs.surfaceContainerLow,
                                    borderSide: BorderSide(
                                      color: selected ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6),
                                      width: selected ? 2 : 1,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: selected ? cs.primary : cs.primaryContainer,
                                            borderRadius: AppTokens.borderRadiusSm,
                                          ),
                                          alignment: Alignment.center,
                                          child: Icon(
                                            role.icon,
                                            size: 22,
                                            color: selected ? cs.onPrimary : cs.onPrimaryContainer,
                                          ),
                                        ),
                                        const SizedBox(width: AppTokens.s12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                context.tr(role.label),
                                                style: theme.textTheme.titleMedium?.copyWith(
                                                  color: selected ? cs.onPrimaryContainer : cs.onSurface,
                                                ),
                                              ),
                                              const SizedBox(height: AppTokens.s4),
                                              Text(
                                                context.tr(role.summary),
                                                style: theme.textTheme.bodySmall?.copyWith(
                                                  color: selected
                                                      ? cs.onPrimaryContainer
                                                      : cs.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          selected
                                              ? Icons.radio_button_checked_rounded
                                              : Icons.radio_button_unchecked_rounded,
                                          color: selected ? cs.primary : cs.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s8, AppTokens.s16, AppTokens.s16),
                child: ResqCard(
                  elevation: 2,
                  padding: const EdgeInsets.all(AppTokens.s16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(_slides.length, (i) {
                          final active = i == _pageIndex;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.symmetric(horizontal: AppTokens.s4),
                            width: active ? 24 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: active ? cs.primary : cs.outline,
                              borderRadius: AppTokens.borderRadiusPill,
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: AppTokens.s12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: isLast
                              ? _finishOnboarding
                              : () => _pageController.nextPage(
                                    duration: const Duration(milliseconds: 260),
                                    curve: Curves.easeOutCubic,
                                  ),
                          child: Text(context.tr(isLast ? 'Continue as ${_selectedRole.label}' : 'Next')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingWavePainter extends CustomPainter {
  final Color waveColor;

  const _OnboardingWavePainter({required this.waveColor});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    final baseY = size.height * 0.68;
    path.moveTo(0, baseY);
    for (double x = 0; x <= size.width; x += 8) {
      final y = baseY + math.sin((x / size.width) * math.pi * 2) * 9;
      path.lineTo(x, y);
    }
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    canvas.drawPath(path, Paint()..color = waveColor);
  }

  @override
  bool shouldRepaint(covariant _OnboardingWavePainter oldDelegate) => oldDelegate.waveColor != waveColor;
}
