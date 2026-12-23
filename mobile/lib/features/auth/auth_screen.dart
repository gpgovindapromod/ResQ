import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/routes/app_router.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/supabase_auth_service.dart';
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
  static const List<String> _bloodGroups = [
    'O+',
    'O-',
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'Unknown',
  ];

  static const List<String> _volunteerSkillOptions = [
    'Boat / Logistics',
    'First Aid',
    'Search & Rescue',
    'Camp Management',
  ];

  static const List<String> _donorFocusOptions = [
    'Food & Clean Water',
    'Medical Kits',
    'Shelter Supplies',
    'Relief Funds',
  ];

  final _loginFormKey = GlobalKey<FormState>();
  final _signupFormKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _contactController = TextEditingController();
  final _areaController = TextEditingController(text: 'Thevally, Kollam');
  final _emergencyContactController = TextEditingController();
  final _orgDeptController = TextEditingController();
  final _assistanceNoteController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _resetController = TextEditingController();

  String _bloodGroup = 'O+';
  String _donorFocus = 'Food & Clean Water';
  final Set<String> _selectedVolunteerSkills = {'Boat / Logistics', 'First Aid'};
  bool _volunteerReady = true;
  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _authError;
  String? _pendingVerificationEmail;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _contactController.dispose();
    _areaController.dispose();
    _emergencyContactController.dispose();
    _orgDeptController.dispose();
    _assistanceNoteController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _resetController.dispose();
    super.dispose();
  }

  String _resolvedRoleDetail(UserRole role) {
    return switch (role) {
      UserRole.volunteer => _selectedVolunteerSkills.join(', '),
      UserRole.ngoRelief || UserRole.authority => _orgDeptController.text.trim(),
      UserRole.donor => _donorFocus,
      UserRole.citizen => _assistanceNoteController.text.trim(),
    };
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
    if (value!.trim().length < 5) {
      return AppLocalizations.of(context).tr('Enter a valid email or 10-digit phone');
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final base = _validateRequired(value);
    if (base != null) return base;
    final trimmed = value!.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
      return AppLocalizations.of(context).tr('Enter a valid email address for OTP');
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final base = _validateRequired(value);
    if (base != null) return base;
    final digits = value!.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 10) {
      return AppLocalizations.of(context).tr('Enter a valid 10-digit mobile number');
    }
    return null;
  }

  String? _validateOptionalPhone(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final disallowed = RegExp(r"['\x22;=]|(--)", caseSensitive: false);
    if (disallowed.hasMatch(trimmed)) {
      return AppLocalizations.of(context).tr('Invalid characters detected');
    }
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 10) {
      return AppLocalizations.of(context).tr('Enter a valid 10-digit contact number');
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final base = _validateRequired(value);
    if (base != null) return base;
    if (value!.trim().length < 6) {
      return AppLocalizations.of(context).tr('Password must be at least 6 characters');
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    final base = _validateRequired(value);
    if (base != null) return base;
    if (value! != _passwordController.text) {
      return AppLocalizations.of(context).tr('Passwords do not match');
    }
    return null;
  }

  Future<void> _showEmailOtpSheet(String email, {String? password}) async {
    final verified = await showResqModalSheet<bool>(
      context: context,
      includeKeyboardInsets: true,
      builder: (ctx) => _EmailOtpSheetBody(email: email, password: password),
    );
    if (verified == true && mounted) {
      final profile = SupabaseAuthService.instance.cachedProfile;
      if (profile != null) {
        await AppStateService.instance.applyCloudProfile(profile);
      }
      await AuthService.setOnboardingDone(true);
      await AuthService.setLoggedIn(true, isGuest: false);
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, AppRouter.shell);
    }
  }

  Future<void> _submitAuth(GlobalKey<FormState> key) async {
    if (_isSubmitting || !(key.currentState?.validate() ?? false)) return;

    final loc = AppLocalizations.of(context);
    final state = AppStateService.instance;
    final useCloudAuth =
        AppConfig.current.hasConfiguredSupabase && !state.isOffline;

    if (!useCloudAuth) {
      setState(() {
        _authError = loc.tr(
          state.isOffline
              ? 'Internet connection is required to sign in or register. Use Continue as Emergency Guest for offline access.'
              : 'Cloud authentication is not configured. Use Continue as Emergency Guest.',
        );
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _authError = null;
      _pendingVerificationEmail = null;
    });
    try {
      final roleDetail = _isSignUp ? _resolvedRoleDetail(state.role) : '';
      final outcome = _isSignUp
          ? await SupabaseAuthService.instance.signUp(
              fullName: _nameController.text,
              email: _emailController.text,
              phone: _phoneController.text,
              area: _areaController.text,
              emergencyContact: _emergencyContactController.text,
              bloodGroup: _bloodGroup,
              role: state.role,
              roleDetail: roleDetail,
              password: _passwordController.text,
            )
          : await SupabaseAuthService.instance.signIn(
              contact: _contactController.text,
              password: _passwordController.text,
            );

      if (!mounted) return;
      if (outcome.requiresEmailConfirmation) {
        final targetEmail =
            outcome.pendingEmail ?? _emailController.text.trim().toLowerCase();
        if (state.role == UserRole.volunteer) {
          state.updateProfile(
            name: _nameController.text,
            location: _areaController.text,
            email: targetEmail,
            phone: _phoneController.text,
            emergencyContact: _emergencyContactController.text,
            bloodGroup: _bloodGroup,
            roleDetail: roleDetail,
            volunteerAvailableOverride: _volunteerReady,
            volunteerSkillsOverride: _selectedVolunteerSkills,
          );
        }
        setState(() {
          _isSubmitting = false;
          _pendingVerificationEmail = targetEmail;
          _contactController.text = targetEmail;
          _isSignUp = false;
        });
        await _showEmailOtpSheet(
          targetEmail,
          password: _passwordController.text,
        );
        return;
      }

      if (outcome.profile != null) {
        await state.applyCloudProfile(outcome.profile!);
        if (outcome.profile!.verificationStatus == 'pending' && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                loc.tr(
                  'Your Volunteer/NGO/Authority application is pending verification. Signed in with Citizen access until approved.',
                ),
              ),
            ),
          );
        }
      } else if (_isSignUp) {
        state.updateProfile(
          name: _nameController.text,
          location: _areaController.text,
          email: _emailController.text,
          phone: _phoneController.text,
          emergencyContact: _emergencyContactController.text,
          bloodGroup: _bloodGroup,
          roleDetail: roleDetail,
          volunteerAvailableOverride:
              state.role == UserRole.volunteer ? _volunteerReady : null,
          volunteerSkillsOverride:
              state.role == UserRole.volunteer ? _selectedVolunteerSkills : null,
        );
      }
    } on SupabaseAuthException catch (e) {
      if (!mounted) return;
      final unconfirmed = e.message.toLowerCase().contains('confirm') &&
          _contactController.text.contains('@');
      setState(() {
        _isSubmitting = false;
        _authError = e.message;
        _pendingVerificationEmail =
            unconfirmed ? _contactController.text.trim().toLowerCase() : null;
      });
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _authError = loc.tr('Unable to connect to cloud login. Try Emergency Guest offline.');
      });
      return;
    }
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    await AuthService.setOnboardingDone(true);
    await AuthService.setLoggedIn(true, isGuest: false);
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRouter.shell);
  }

  Future<void> _continueAsGuest() async {
    if (_isSubmitting) return;
    await SupabaseAuthService.instance.clearTokens();
    await AuthService.setOnboardingDone(true);
    await AuthService.setLoggedIn(true, isGuest: true);
    await AppStateService.instance.setRole(UserRole.citizen);
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRouter.shell);
  }

  void _showRolePickerSheet() {
    showResqRolePickerSheet(
      context,
      title: 'Select Your Role',
      subtitle: 'Tailors your dashboard and relief tools.',
      roles: const [UserRole.citizen, UserRole.volunteer, UserRole.donor],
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
            onPressed: () async {
              final target = _resetController.text.trim();
              Navigator.pop(ctx);
              if (AppConfig.current.hasConfiguredSupabase &&
                  !AppStateService.instance.isOffline &&
                  target.isNotEmpty) {
                try {
                  await SupabaseAuthService.instance.sendPasswordReset(target);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(loc.translate('password_reset_instructions_se'))),
                  );
                } on SupabaseAuthException catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.message)),
                  );
                }
                return;
              }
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
                        onSelectionChanged: _isSubmitting
                            ? null
                            : (selection) {
                                setState(() {
                                  _isSignUp = selection.first;
                                  _authError = null;
                                });
                              },
                      ),
                      const SizedBox(height: AppTokens.s16),
                      // Main Auth Form Card
                      ResqCard(
                        padding: const EdgeInsets.all(AppTokens.s16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_isSignUp) ...[
                              // Aligned Role Selector Row (adapts registration fields & workspace UI)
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
                              const SizedBox(height: AppTokens.s8),
                              ResqCard(
                                backgroundColor: cs.primaryContainer,
                                padding: const EdgeInsets.all(AppTokens.s12),
                                child: Row(
                                  children: [
                                    Icon(role.icon, size: 18, color: cs.onPrimaryContainer),
                                    const SizedBox(width: AppTokens.s8),
                                    Expanded(
                                      child: Text(
                                        loc.tr('${role.label} workspace: ${role.summary}'),
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: cs.onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppTokens.s16),
                            ],
                            if (_authError != null) ...[
                              ResqCard(
                                backgroundColor: cs.errorContainer,
                                padding: const EdgeInsets.all(AppTokens.s12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _authError!,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: cs.onErrorContainer,
                                      ),
                                    ),
                                    if (_pendingVerificationEmail != null) ...[
                                      const SizedBox(height: AppTokens.s8),
                                      FilledButton.tonalIcon(
                                        onPressed: () => _showEmailOtpSheet(
                                          _pendingVerificationEmail!,
                                          password: _passwordController.text,
                                        ),
                                        icon: const Icon(Icons.mark_email_read_outlined, size: 18),
                                        label: Text(loc.tr('Enter Email OTP')),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppTokens.s12),
                            ],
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
                        onPressed: _isSubmitting ? null : _continueAsGuest,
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
              labelText: loc.tr('Registered Email Address'),
              hintText: 'e.g. govindapromod@gmail.com',
              helperText: loc.tr('Your saved role & profile load automatically on sign in'),
              helperMaxLines: 2,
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
            onPressed: _isSubmitting ? null : () => _submitAuth(_loginFormKey),
            icon: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.arrow_forward_rounded, size: 18),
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
            controller: _emailController,
            validator: _validateEmail,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: loc.tr('Email Address'),
              hintText: 'e.g. govind@gmail.com',
              helperText: loc.tr('Verification code will be sent to this email'),
              helperMaxLines: 2,
              prefixIcon: const Icon(Icons.alternate_email_rounded),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          TextFormField(
            controller: _phoneController,
            validator: _validatePhone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: loc.tr('Mobile Number'),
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
            controller: _emergencyContactController,
            validator: _validateOptionalPhone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: loc.tr('Emergency Contact (Optional)'),
              hintText: 'Family or neighbor 10-digit number',
              prefixIcon: const Icon(Icons.contact_phone_outlined),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          DropdownButtonFormField<String>(
            initialValue: _bloodGroup,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: loc.tr('Blood Group'),
              prefixIcon: const Icon(Icons.bloodtype_outlined),
            ),
            items: _bloodGroups
                .map(
                  (bg) => DropdownMenuItem<String>(
                    value: bg,
                    child: Text(bg),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _bloodGroup = val);
            },
          ),
          const SizedBox(height: AppTokens.s16),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            validator: _validatePassword,
            textInputAction: TextInputAction.next,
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
          const SizedBox(height: AppTokens.s16),
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _obscurePassword,
            validator: _validateConfirmPassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submitAuth(_signupFormKey),
            decoration: InputDecoration(
              labelText: loc.tr('Confirm Password'),
              hintText: 'Re-enter your password',
              prefixIcon: const Icon(Icons.verified_user_outlined),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          _buildRoleSpecificSignupFields(
            theme,
            loc,
            AppStateService.instance.role,
          ),
          const SizedBox(height: AppTokens.s24),
          FilledButton.icon(
            onPressed: _isSubmitting ? null : () => _submitAuth(_signupFormKey),
            icon: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded, size: 18),
            label: Text(loc.translate('sign_up')),
          ),
        ],
      ),
    );
  }

  Widget _buildRoleSpecificSignupFields(
    ThemeData theme,
    AppLocalizations loc,
    UserRole role,
  ) {
    final cs = theme.colorScheme;
    switch (role) {
      case UserRole.volunteer:
        return ResqCard(
          backgroundColor: cs.surfaceContainerHigh,
          padding: const EdgeInsets.all(AppTokens.s12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                loc.tr('Volunteer Onboarding Details'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: AppTokens.s8),
              Wrap(
                spacing: AppTokens.s8,
                runSpacing: AppTokens.s8,
                children: _volunteerSkillOptions.map((skill) {
                  final selected = _selectedVolunteerSkills.contains(skill);
                  return FilterChip(
                    label: Text(loc.tr(skill)),
                    selected: selected,
                    onSelected: (val) {
                      setState(() {
                        if (val) {
                          _selectedVolunteerSkills.add(skill);
                        } else if (_selectedVolunteerSkills.length > 1) {
                          _selectedVolunteerSkills.remove(skill);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: AppTokens.s8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(loc.tr('Available for immediate dispatch')),
                value: _volunteerReady,
                onChanged: (v) => setState(() => _volunteerReady = v),
              ),
            ],
          ),
        );
      case UserRole.ngoRelief:
        return TextFormField(
          controller: _orgDeptController,
          validator: _validateRequired,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: loc.tr('NGO / Relief Unit Name'),
            hintText: 'e.g. Kollam Flood Relief Trust',
            prefixIcon: const Icon(Icons.handshake_outlined),
          ),
        );
      case UserRole.authority:
        return TextFormField(
          controller: _orgDeptController,
          validator: _validateRequired,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: loc.tr('Authority Department / Jurisdiction'),
            hintText: 'e.g. KSDMA / Kollam Revenue',
            prefixIcon: const Icon(Icons.admin_panel_settings_outlined),
          ),
        );
      case UserRole.donor:
        return DropdownButtonFormField<String>(
          initialValue: _donorFocus,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: loc.tr('Relief Contribution Focus'),
            prefixIcon: const Icon(Icons.favorite_outline_rounded),
          ),
          items: _donorFocusOptions
              .map((focus) => DropdownMenuItem(value: focus, child: Text(loc.tr(focus))))
              .toList(),
          onChanged: (v) {
            if (v != null) setState(() => _donorFocus = v);
          },
        );
      case UserRole.citizen:
        return TextFormField(
          controller: _assistanceNoteController,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: loc.tr('Special Assistance Note (Optional)'),
            hintText: 'e.g. Elderly parent, infant, wheelchair',
            prefixIcon: const Icon(Icons.accessible_forward_outlined),
          ),
        );
    }
  }
}

class _EmailOtpSheetBody extends StatefulWidget {
  final String email;
  final String? password;

  const _EmailOtpSheetBody({required this.email, this.password});

  @override
  State<_EmailOtpSheetBody> createState() => _EmailOtpSheetBodyState();
}

class _EmailOtpSheetBodyState extends State<_EmailOtpSheetBody> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  Timer? _cooldownTimer;
  int _resendCooldown = 30;
  bool _verifying = false;
  bool _resending = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldown = 30);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _verifyOtp() async {
    if (_verifying || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _verifying = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await SupabaseAuthService.instance.verifyEmailOtp(
        email: widget.email,
        token: _otpController.text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on SupabaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _statusMessage = e.message;
        _isError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _statusMessage = 'Could not verify code right now. Please try again.';
        _isError = true;
      });
    }
  }

  Future<void> _resendOtp() async {
    if (_resending || _resendCooldown > 0) return;
    setState(() {
      _resending = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await SupabaseAuthService.instance.resendSignupOtp(widget.email);
      if (!mounted) return;
      setState(() {
        _resending = false;
        _statusMessage = 'New verification OTP sent to ${widget.email}';
        _isError = false;
      });
      _startCooldown();
    } on SupabaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _resending = false;
        _statusMessage = e.message;
        _isError = true;
      });
    }
  }

  Future<void> _confirmViaEmailLink() async {
    final pwd = widget.password;
    if (_verifying || pwd == null || pwd.isEmpty) return;
    setState(() {
      _verifying = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await SupabaseAuthService.instance.signIn(
        contact: widget.email,
        password: pwd,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on SupabaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _statusMessage = e.message;
        _isError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _statusMessage = 'Click the confirmation link in your email first, then tap here.';
        _isError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.mark_email_unread_outlined),
              const SizedBox(width: AppTokens.s8),
              Expanded(
                child: Text(
                  loc.tr('Verify Email OTP'),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close_rounded),
                onPressed: _verifying ? null : () => Navigator.pop(context, false),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.s8),
          Text(
            '${loc.tr('Enter the verification OTP sent to')} ${widget.email}',
            style: theme.textTheme.bodyMedium,
          ),
          if (widget.password != null && widget.password!.isNotEmpty) ...[
            const SizedBox(height: AppTokens.s4),
            Text(
              loc.tr('If your email contains a confirmation link instead of a code, tap it in your inbox first and then tap Sign In below.'),
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: AppTokens.s16),
          TextFormField(
            controller: _otpController,
            keyboardType: TextInputType.number,
            maxLength: 8,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _verifyOtp(),
            validator: (val) {
              final clean = val?.trim() ?? '';
              if (!RegExp(r'^\d{6,8}$').hasMatch(clean)) {
                return loc.tr('Enter the 6 to 8 digit numeric OTP');
              }
              return null;
            },
            decoration: InputDecoration(
              labelText: loc.tr('Email Verification OTP'),
              hintText: '6-8 digit code',
              prefixIcon: const Icon(Icons.pin_outlined),
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: AppTokens.s8),
            ResqCard(
              backgroundColor: _isError ? cs.errorContainer : cs.primaryContainer,
              padding: const EdgeInsets.all(AppTokens.s12),
              child: Text(
                _statusMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: _isError ? cs.onErrorContainer : cs.onPrimaryContainer,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppTokens.s16),
          FilledButton.icon(
            onPressed: _verifying ? null : _verifyOtp,
            icon: _verifying
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.verified_outlined, size: 18),
            label: Text(loc.tr('Verify & Continue')),
          ),
          if (widget.password != null && widget.password!.isNotEmpty) ...[
            const SizedBox(height: AppTokens.s8),
            OutlinedButton.icon(
              onPressed: _verifying ? null : _confirmViaEmailLink,
              icon: const Icon(Icons.link_rounded, size: 18),
              label: Text(loc.tr('Confirmed via Email Link? Sign In')),
            ),
          ],
          const SizedBox(height: AppTokens.s8),
          TextButton.icon(
            onPressed: (_resending || _resendCooldown > 0) ? null : _resendOtp,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(
              _resendCooldown > 0
                  ? '${loc.tr('Resend OTP')} (${_resendCooldown}s)'
                  : loc.tr('Resend OTP'),
            ),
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
