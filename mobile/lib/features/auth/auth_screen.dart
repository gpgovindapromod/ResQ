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
import '../../shared/widgets/sos_sheet.dart';
import '../../shared/widgets/universal_header.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _loginFormKey = GlobalKey<FormState>();
  final _signupFormKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _contactController = TextEditingController();
  final _areaController = TextEditingController(text: 'Thevally, Kollam');
  final _passwordController = TextEditingController();
  final _resetController = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _contactController.dispose();
    _areaController.dispose();
    _passwordController.dispose();
    _resetController.dispose();
    super.dispose();
  }

  String? _validateRequired(String? value) {
    final loc = AppLocalizations.of(context);
    if (value == null || value.trim().isEmpty) {
      return loc.tr('This field is required');
    }
    final disallowed = RegExp(r"['\x22;=]|(--)", caseSensitive: false);
    if (disallowed.hasMatch(value)) {
      return loc.tr('Invalid characters detected');
    }
    return null;
  }

  String? _validateEmailOrPhone(String? value) {
    final base = _validateRequired(value);
    if (base != null) return base;
    if (value!.trim().length < 5) return AppLocalizations.of(context).tr('Enter a valid email or 10-digit phone');
    return null;
  }

  String? _validatePassword(String? value) {
    final base = _validateRequired(value);
    if (base != null) return base;
    if (value!.trim().length < 6) return AppLocalizations.of(context).tr('Password must be at least 6 characters');
    return null;
  }

  Future<void> _submitAuth(GlobalKey<FormState> key) async {
    if (!(key.currentState?.validate() ?? false)) return;
    if (_isSignUp) {
      AppStateService.instance.updateProfile(
        name: _nameController.text,
        location: _areaController.text,
      );
    }
    await AuthService.setOnboardingDone(true);
    await AuthService.setLoggedIn(true);
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRouter.shell);
  }

  Future<void> _continueAsGuest() async {
    await AppStateService.instance.setRole(UserRole.citizen);
    await AuthService.setOnboardingDone(true);
    await AuthService.setLoggedIn(true);
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRouter.shell);
  }

  void _showRolePickerSheet() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppTokens.s16, 0, AppTokens.s16, AppTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ctx.tr('Select Your Role'), style: theme.textTheme.titleLarge),
              const SizedBox(height: AppTokens.s4),
              Text(ctx.tr('Tailors your dashboard and relief tools.'), style: theme.textTheme.bodySmall),
              const SizedBox(height: AppTokens.s12),
              ...UserRole.values.map((role) {
                final selected = AppStateService.instance.role == role;
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.s8),
                  child: ListTile(
                    minTileHeight: AppTokens.minTouchTarget,
                    shape: AppTokens.shapeSm,
                    tileColor: selected ? cs.primaryContainer : cs.surfaceContainerLow,
                    leading: Icon(role.icon, color: selected ? cs.onPrimaryContainer : cs.primary),
                    title: Text(ctx.tr(role.label), style: theme.textTheme.titleSmall),
                    subtitle: Text(ctx.tr(role.summary), style: theme.textTheme.bodySmall),
                    trailing: selected ? Icon(Icons.check_circle_rounded, color: cs.primary) : null,
                    onTap: () {
                      AppStateService.instance.setRole(role);
                      Navigator.pop(ctx);
                    },
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showForgotPasswordDialog() {
    final loc = AppLocalizations.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc.translate('reset_password')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(loc.translate('enter_your_registered_email_or')),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: _resetController,
              decoration: const InputDecoration(
                labelText: 'Email or Phone',
                prefixIcon: Icon(Icons.mail_outline_rounded),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(loc.translate('cancel')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(loc.translate('password_reset_instructions_se'))),
              );
            },
            child: Text(loc.translate('send_link')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final loc = AppLocalizations.of(context);

    return Scaffold(
      appBar: UniversalHeader(
        title: loc.translate('resq'),
        showBackButton: false,
        actions: [
          HeaderActionButton(
            tooltip: 'Emergency SOS',
            icon: Icons.emergency_rounded,
            backgroundColor: c.sos,
            iconColor: c.onSos,
            onPressed: () => showSosBottomSheet(context),
          ),
          HeaderActionButton(
            tooltip: 'Select language',
            icon: Icons.translate_rounded,
            onPressed: () => showLanguagePickerDialog(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s12, AppTokens.s16, AppTokens.s24),
            child: ResponsiveContent(
              maxWidth: 440,
              child: AnimatedBuilder(
                animation: AppStateService.instance,
                builder: (context, _) {
                  final role = AppStateService.instance.role;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Deep Backwater Teal Wave Hero matching Splash & Onboarding
                      ResqCard(
                        padding: EdgeInsets.zero,
                        backgroundColor: c.headerBg,
                        elevation: 2,
                        borderSide: BorderSide.none,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _AuthWavePainter(
                                  waveColor: c.onHeader.withValues(alpha: 0.08),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(AppTokens.s16),
                              child: Row(
                                children: [
                                  Semantics(
                                    label: 'ResQ Kerala logo',
                                    child: Material(
                                      color: cs.surface,
                                      elevation: 3,
                                      shadowColor: cs.shadow,
                                      shape: const RoundedRectangleBorder(
                                        borderRadius: AppTokens.borderRadiusSm,
                                      ),
                                      child: SizedBox(
                                        width: 52,
                                        height: 52,
                                        child: Center(
                                          child: Icon(
                                            Icons.health_and_safety_rounded,
                                            color: cs.primary,
                                            size: 28,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppTokens.s12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          loc.tr(_isSignUp ? 'Create your ResQ account' : 'Welcome back'),
                                          style: theme.textTheme.titleLarge?.copyWith(
                                            color: c.onHeader,
                                          ),
                                        ),
                                        const SizedBox(height: AppTokens.s4),
                                        Text(
                                          loc.translate('predict_respond_recover'),
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: c.onHeaderMuted,
                                          ),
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
                      const SizedBox(height: AppTokens.s16),
                      // Mode Switcher (Login / Sign Up)
                      SegmentedButton<bool>(
                        segments: [
                          ButtonSegment<bool>(
                            value: false,
                            icon: const Icon(Icons.login_rounded, size: 18),
                            label: Text(loc.translate('login')),
                          ),
                          ButtonSegment<bool>(
                            value: true,
                            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                            label: Text(loc.translate('sign_up')),
                          ),
                        ],
                        selected: {_isSignUp},
                        onSelectionChanged: (selection) {
                          setState(() => _isSignUp = selection.first);
                        },
                      ),
                      const SizedBox(height: AppTokens.s16),
                      // Main Auth Form Card
                      ResqCard(
                        padding: const EdgeInsets.all(AppTokens.s16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Aligned Role Selector Row
                            Material(
                              color: cs.surfaceContainerHigh,
                              borderRadius: AppTokens.borderRadiusSm,
                              child: InkWell(
                                onTap: _showRolePickerSheet,
                                borderRadius: AppTokens.borderRadiusSm,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(minHeight: AppTokens.minTouchTarget),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppTokens.s12,
                                      vertical: AppTokens.s8,
                                    ),
                                    child: Row(
                                      children: [
                                        ResqSquircleIcon(icon: role.icon, size: 38, iconSize: 20),
                                        const SizedBox(width: AppTokens.s12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(loc.tr('Account role'), style: theme.textTheme.labelSmall),
                                              Text(loc.tr(role.label), style: theme.textTheme.titleSmall),
                                            ],
                                          ),
                                        ),
                                        if (MediaQuery.textScalerOf(context).scale(14) <= 18) ...[
                                          Text(
                                            loc.tr('Change'),
                                            style: theme.textTheme.labelLarge?.copyWith(color: cs.primary),
                                          ),
                                          const SizedBox(width: AppTokens.s8),
                                        ],
                                        const ResqTrailingArrow(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppTokens.s16),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 220),
                              child: _isSignUp
                                  ? _buildSignUpForm(theme, loc)
                                  : _buildLoginForm(theme, loc),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppTokens.s12),
                      OutlinedButton.icon(
                        onPressed: _continueAsGuest,
                        icon: const Icon(Icons.flash_on_rounded, size: 18),
                        label: Text(loc.tr('Continue as Emergency Guest')),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginForm(ThemeData theme, AppLocalizations loc) {
    return Form(
      key: _loginFormKey,
      child: Column(
        key: const ValueKey('login_form'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _contactController,
            validator: _validateEmailOrPhone,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: loc.translate('email_or_phone'),
              hintText: 'e.g. govind@gmaiil.com or 9496070442',
              prefixIcon: const Icon(Icons.alternate_email_rounded),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            validator: _validatePassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submitAuth(_loginFormKey),
            decoration: InputDecoration(
              labelText: loc.translate('password'),
              hintText: 'Enter your password',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.s8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _showForgotPasswordDialog,
              child: Text(loc.translate('forgot_password')),
            ),
          ),
          const SizedBox(height: AppTokens.s12),
          FilledButton.icon(
            onPressed: () => _submitAuth(_loginFormKey),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(loc.translate('sign_in')),
          ),
        ],
      ),
    );
  }

  Widget _buildSignUpForm(ThemeData theme, AppLocalizations loc) {
    return Form(
      key: _signupFormKey,
      child: Column(
        key: const ValueKey('signup_form'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _nameController,
            validator: _validateRequired,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: loc.translate('full_name'),
              hintText: 'e.g. Govind A Promod',
              prefixIcon: const Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          TextFormField(
            controller: _contactController,
            validator: _validateEmailOrPhone,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: loc.translate('email_or_phone'),
              hintText: 'e.g. 9847012345',
              prefixIcon: const Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          TextFormField(
            controller: _areaController,
            validator: _validateRequired,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: loc.tr('Area / Panchayat (Kerala)'),
              hintText: 'e.g. Thevally, Kollam',
              prefixIcon: const Icon(Icons.location_on_outlined),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            validator: _validatePassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submitAuth(_signupFormKey),
            decoration: InputDecoration(
              labelText: loc.translate('password'),
              hintText: 'Minimum 6 characters',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.s24),
          FilledButton.icon(
            onPressed: () => _submitAuth(_signupFormKey),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(loc.translate('sign_up')),
          ),
        ],
      ),
    );
  }
}

class _AuthWavePainter extends CustomPainter {
  final Color waveColor;

  _AuthWavePainter({required this.waveColor});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 6) {
      final y = size.height * 0.58 + math.sin((x / size.width) * math.pi * 2) * 6;
      path.lineTo(x, y);
    }
    path.lineTo(size.width, size.height);
    path.close();
    canvas.drawPath(path, Paint()..color = waveColor);
  }

  @override
  bool shouldRepaint(covariant _AuthWavePainter oldDelegate) => oldDelegate.waveColor != waveColor;
}
