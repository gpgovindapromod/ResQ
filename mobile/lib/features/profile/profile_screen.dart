import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/routes/app_router.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/language_service.dart';
import '../../core/services/theme_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/language_dialog.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/universal_header.dart';
import 'profile_controller.dart';
import 'widgets/profile_header.dart';
import 'widgets/settings_group_card.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback? onOpenMap;

  const ProfileScreen({super.key, this.onOpenMap});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ProfileController _controller = ProfileController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _showRoleSwitcher() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final state = AppStateService.instance;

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
              Text('Switch Active Role', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppTokens.s12),
              ...UserRole.values.map((role) {
                final selected = state.role == role;
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.s8),
                  child: ListTile(
                    minTileHeight: AppTokens.minTouchTarget,
                    shape: AppTokens.shapeSm,
                    tileColor: selected ? cs.primaryContainer : cs.surfaceContainerLow,
                    leading: Icon(role.icon, color: selected ? cs.onPrimaryContainer : cs.primary),
                    title: Text(role.label, style: theme.textTheme.titleSmall),
                    subtitle: Text(role.summary, style: theme.textTheme.bodySmall),
                    trailing: selected ? Icon(Icons.check_circle_rounded, color: cs.primary) : null,
                    onTap: () {
                      state.setRole(role);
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

  void _showInfoModal(String title, String description) {
    final theme = Theme.of(context);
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
              Row(
                children: [
                  Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(),
              const SizedBox(height: AppTokens.s8),
              Text(description, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogoutButton(BuildContext context, AppLocalizations loc) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: cs.error,
          side: BorderSide(color: cs.error),
        ),
        onPressed: () {
          showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(loc.translate('confirm_logout')),
              content: Text(loc.translate('are_you_sure_you_want_to_log_o')),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(loc.translate('cancel')),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.error,
                    foregroundColor: cs.onError,
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await AuthService.setLoggedIn(false);
                    if (context.mounted) {
                      Navigator.of(context, rootNavigator: true)
                          .pushNamedAndRemoveUntil(AppRouter.auth, (route) => false);
                    }
                  },
                  child: Text(loc.translate('logout')),
                ),
              ],
            ),
          );
        },
        icon: const Icon(Icons.logout_rounded),
        label: Text(loc.translate('logout')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = AppLocalizations.of(context);
    final state = AppStateService.instance;
    final currentLangName = LanguageService.supportedLanguages.firstWhere(
      (l) => l['code'] == LanguageService.instance.currentLanguageCode,
      orElse: () => LanguageService.supportedLanguages.first,
    )['native'];

    return Scaffold(
      appBar: UniversalHeader(title: loc.translate('profile'), showBackButton: false),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: Listenable.merge([state, _controller]),
          builder: (context, _) {
            return ResponsiveContent(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s16, AppTokens.s16, 100),
                children: [
                  ProfileHeader(state: state),
                  const SizedBox(height: AppTokens.s24),
                  Text(context.tr('ROLE & SIMULATION CONTROLS'), style: theme.textTheme.labelMedium),
                  const SizedBox(height: AppTokens.s8),
                  SettingsGroupCard(
                    items: [
                      SettingsItem(
                        icon: state.role.icon,
                        title: 'Active Role',
                        subtitle: '${state.role.label} • Tap to switch flow',
                        onTap: _showRoleSwitcher,
                      ),
                      SettingsItem(
                        icon: Icons.wifi_off_rounded,
                        title: 'Simulate Offline Mode',
                        subtitle: state.isOffline
                            ? 'Offline banner active • Reports saved locally'
                            : 'Online • Real-time sync enabled',
                        hasSwitch: true,
                        switchValue: state.isOffline,
                        onChanged: state.toggleOffline,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s12),
                  ResqCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr('Flood Risk Preview (Home Hero)'), style: theme.textTheme.titleSmall),
                        const SizedBox(height: AppTokens.s8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SegmentedButton<RiskLevel>(
                            segments: [
                              ButtonSegment(value: RiskLevel.low, label: Text(context.tr('Low'))),
                              ButtonSegment(value: RiskLevel.medium, label: Text(context.tr('Medium'))),
                              ButtonSegment(value: RiskLevel.high, label: Text(context.tr('High'))),
                            ],
                            selected: {state.riskLevel},
                            onSelectionChanged: (v) => state.setRiskLevel(v.first),
                          ),
                        ),
                        const SizedBox(height: AppTokens.s16),
                        Text(context.tr('UI State Preview (All Screens)'), style: theme.textTheme.titleSmall),
                        const SizedBox(height: AppTokens.s8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SegmentedButton<MockViewState>(
                            segments: [
                              ButtonSegment(value: MockViewState.normal, label: Text(context.tr('Normal'))),
                              ButtonSegment(value: MockViewState.loading, label: Text(context.tr('Skeleton'))),
                              ButtonSegment(value: MockViewState.empty, label: Text(context.tr('Empty'))),
                              ButtonSegment(value: MockViewState.error, label: Text(context.tr('Error'))),
                            ],
                            selected: {state.viewState},
                            onSelectionChanged: (v) => state.setViewState(v.first),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTokens.s24),
                  Text(loc.translate('emergency_safety'), style: theme.textTheme.labelMedium),
                  const SizedBox(height: AppTokens.s8),
                  SettingsGroupCard(
                    items: [
                      SettingsItem(
                        icon: Icons.group_add_outlined,
                        title: 'Emergency Contacts',
                        subtitle: '3 Kerala contacts saved',
                        onTap: () => _showInfoModal(
                          'Emergency Contacts',
                          '1. Kollam Disaster Control (1077 / +91 474 2794002)\n2. Primary Family Contact (+91 98470 12345)\n3. Local Volunteer Coordinator (+91 94471 67890)',
                        ),
                      ),
                      SettingsItem(
                        icon: Icons.share_location_outlined,
                        title: loc.translate('location_sharing'),
                        hasSwitch: true,
                        switchValue: _controller.locationSharing,
                        onChanged: _controller.toggleLocationSharing,
                      ),
                      SettingsItem(
                        icon: Icons.medical_information_outlined,
                        title: 'Medical & Accessibility Info',
                        subtitle: 'Blood Group O+ • Ground floor preference',
                        onTap: () => _showInfoModal(
                          'Medical & Accessibility Profile',
                          'Blood Group: O+\nAllergies: None Recorded\nMobility: Prefers ground-floor accessible camp',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s24),
                  Text(loc.translate('app_offline_access'), style: theme.textTheme.labelMedium),
                  const SizedBox(height: AppTokens.s8),
                  SettingsGroupCard(
                    items: [
                      SettingsItem(
                        icon: Icons.translate_rounded,
                        title: loc.translate('language'),
                        subtitle: currentLangName,
                        onTap: () => showLanguagePickerDialog(context),
                      ),
                      SettingsItem(
                        icon: ThemeService.instance.isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_outlined,
                        title: loc.translate('dark_mode'),
                        subtitle: ThemeService.instance.isDarkMode ? 'Dark theme active' : 'Light theme active',
                        hasSwitch: true,
                        switchValue: ThemeService.instance.isDarkMode,
                        onChanged: (val) => ThemeService.instance.toggleTheme(val),
                      ),
                      SettingsItem(
                        icon: Icons.download_done_outlined,
                        title: 'Cached Offline Packs',
                        subtitle: 'Kollam shelters, 1077 hotlines & safety manuals (12 MB)',
                        onTap: () => _showInfoModal(
                          'Offline Relief Cache',
                          'Cached locally:\n- Kollam & Alappuzha Shelter Directory\n- KSDMA Flood & First-Aid Manual\n- Emergency Helpline Numbers (112, 1077, 108, 101)',
                        ),
                      ),
                      SettingsItem(
                        icon: Icons.map_outlined,
                        title: 'Offline Map Region',
                        subtitle: 'Kollam District',
                        onTap: widget.onOpenMap,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s24),
                  _buildLogoutButton(context, loc),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
