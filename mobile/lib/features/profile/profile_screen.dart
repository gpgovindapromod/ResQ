import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/routes/app_router.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/language_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/theme_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/language_dialog.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/universal_header.dart';
import 'widgets/profile_header.dart';
import 'widgets/settings_group_card.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback? onOpenMap;

  const ProfileScreen({super.key, this.onOpenMap});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  void _showRoleSwitcher() {
    showResqRolePickerSheet(context, title: 'Switch Active Role');
  }

  void _showInfoModal(String title, String description) {
    final theme = Theme.of(context);
    showResqModalSheet<void>(
      context: context,
      builder: (ctx) => Column(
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
                    await AuthService.logout();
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
          animation: Listenable.merge([state, SupabaseAuthService.instance]),
          builder: (context, _) {
            final supa = SupabaseAuthService.instance;
            final cloudSubtitle = supa.hasSession
                ? 'Signed in • ${supa.cachedProfile?.email.isNotEmpty == true ? supa.cachedProfile!.email : supa.session!.email}'
                : (supa.isConfigured
                    ? 'Guest / Local session'
                    : 'Local profile • Sign in to sync account');

            return ResponsiveContent(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s16, AppTokens.s16, 100),
                children: [
                  ProfileHeader(state: state),
                  const SizedBox(height: AppTokens.s24),
                  Text(context.tr('ACCOUNT & PERSONAL DETAILS'), style: theme.textTheme.labelMedium),
                  const SizedBox(height: AppTokens.s8),
                  SettingsGroupCard(
                    items: [
                      SettingsItem(
                        icon: Icons.badge_outlined,
                        title: 'Personal Information',
                        subtitle: '${state.userName} • ${state.userPhone} • ${state.userLocation}',
                        onTap: () => ProfileHeader.showEditProfileModal(context, state),
                      ),
                      SettingsItem(
                        icon: state.role.icon,
                        title: 'Active Role',
                        subtitle: state.verificationStatus == 'pending' && state.requestedRole != null
                            ? '${state.role.label} • ${state.requestedRole!.label} verification pending'
                            : (state.roleDetail.isNotEmpty
                                ? '${state.role.label} • ${state.roleDetail}'
                                : '${state.role.label} • Tap to switch flow'),
                        onTap: _showRoleSwitcher,
                      ),
                      SettingsItem(
                        icon: Icons.group_add_outlined,
                        title: 'Emergency Contacts',
                        subtitle: state.emergencyContact.isNotEmpty
                            ? 'Primary SOS: ${state.emergencyContact}'
                            : 'Tap to add emergency contact',
                        onTap: () => _showInfoModal(
                          'Emergency Contacts',
                          '1. Personal Emergency Contact (${state.emergencyContact.isNotEmpty ? state.emergencyContact : 'Not set — tap Edit Profile'})\n2. Registered Mobile (${state.userPhone})\n3. Kollam Disaster Control (1077 / +91 474 2794002)',
                        ),
                      ),
                      SettingsItem(
                        icon: Icons.medical_information_outlined,
                        title: 'Medical & Accessibility Info',
                        subtitle: 'Blood Group ${state.bloodGroup} • Ground floor preference',
                        onTap: () => _showInfoModal(
                          'Medical & Accessibility Profile',
                          'Blood Group: ${state.bloodGroup}\nAllergies: None Recorded\nMobility: Prefers ground-floor accessible camp',
                        ),
                      ),
                      SettingsItem(
                        icon: Icons.cloud_done_outlined,
                        title: 'Account Sync',
                        subtitle: cloudSubtitle,
                        onTap: () async {
                          if (supa.hasSession && supa.isConfigured && !state.isOffline) {
                            final refreshed = await supa.fetchProfile();
                            if (refreshed != null) {
                              await state.applyCloudProfile(refreshed);
                            }
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  refreshed != null
                                      ? loc.tr('Profile synced successfully')
                                      : loc.tr('Could not sync profile right now'),
                                ),
                              ),
                            );
                          } else {
                            _showInfoModal(
                              'Account Sync',
                              supa.isConfigured
                                  ? 'Currently running in guest/offline mode. Sign in from the login screen to sync your profile across devices.'
                                  : 'Cloud sync is currently unavailable. Try again later or sign in when online.',
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s24),
                  Text(loc.tr('NOTIFICATIONS & PRIVACY'), style: theme.textTheme.labelMedium),
                  const SizedBox(height: AppTokens.s8),
                  SettingsGroupCard(
                    items: [
                      SettingsItem(
                        icon: Icons.notifications_active_outlined,
                        title: 'Emergency Disaster Alerts',
                        subtitle: state.emergencyAlerts
                            ? 'Critical KSDMA alerts enabled'
                            : 'Alerts muted locally',
                        hasSwitch: true,
                        switchValue: state.emergencyAlerts,
                        onChanged: (val) => state.updateGeneralSettings(emergencyAlerts: val),
                      ),
                      SettingsItem(
                        icon: Icons.crisis_alert_outlined,
                        title: 'Nearby Incident Alerts',
                        subtitle: state.nearbyAlerts
                            ? 'Flood & roadblock alerts within district'
                            : 'Nearby alerts disabled',
                        hasSwitch: true,
                        switchValue: state.nearbyAlerts,
                        onChanged: (val) => state.updateGeneralSettings(nearbyAlerts: val),
                      ),
                      SettingsItem(
                        icon: Icons.night_shelter_outlined,
                        title: 'Shelter Capacity Updates',
                        subtitle: state.shelterUpdates
                            ? 'Notify when nearby camps open or fill'
                            : 'Camp notifications paused',
                        hasSwitch: true,
                        switchValue: state.shelterUpdates,
                        onChanged: (val) => state.updateGeneralSettings(shelterUpdates: val),
                      ),
                      SettingsItem(
                        icon: Icons.share_location_outlined,
                        title: loc.translate('location_sharing'),
                        subtitle: state.locationSharing
                            ? 'Include live GPS on SOS & incident reports'
                            : 'Manual location entry only',
                        hasSwitch: true,
                        switchValue: state.locationSharing,
                        onChanged: (val) => state.updateGeneralSettings(locationSharing: val),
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
                        onTap: () async {
                          await showLanguagePickerDialog(context);
                          await state.updateGeneralSettings(
                            preferredLanguage: LanguageService.instance.currentLanguageCode,
                          );
                        },
                      ),
                      SettingsItem(
                        icon: ThemeService.instance.isDarkMode
                            ? Icons.dark_mode_rounded
                            : Icons.light_mode_outlined,
                        title: loc.translate('dark_mode'),
                        subtitle: ThemeService.instance.isDarkMode
                            ? 'Dark theme active'
                            : 'Light theme active',
                        hasSwitch: true,
                        switchValue: ThemeService.instance.isDarkMode,
                        onChanged: (val) {
                          ThemeService.instance.toggleTheme(val);
                          state.updateGeneralSettings(darkMode: val);
                        },
                      ),
                      SettingsItem(
                        icon: Icons.sync_outlined,
                        title: 'Auto Offline Data Sync',
                        subtitle: state.offlineDataSync
                            ? 'Sync queued incidents when back online'
                            : 'Manual sync only',
                        hasSwitch: true,
                        switchValue: state.offlineDataSync,
                        onChanged: (val) => state.updateGeneralSettings(offlineDataSync: val),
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
                  ResqCard(
                    padding: EdgeInsets.zero,
                    child: ExpansionTile(
                      leading: const Icon(Icons.tune_rounded),
                      title: Text(
                        context.tr('Developer & Simulation Controls'),
                        style: theme.textTheme.titleSmall,
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(
                        AppTokens.s16,
                        0,
                        AppTokens.s16,
                        AppTokens.s16,
                      ),
                      children: [
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(context.tr('Simulate Offline Mode')),
                          subtitle: Text(
                            state.isOffline
                                ? context.tr('Offline banner active • Reports saved locally')
                                : context.tr('Online • Real-time sync enabled'),
                          ),
                          value: state.isOffline,
                          onChanged: state.toggleOffline,
                        ),
                        const SizedBox(height: AppTokens.s12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            context.tr('Flood Risk Preview (Home Hero)'),
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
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
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            context.tr('UI State Preview (All Screens)'),
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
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
