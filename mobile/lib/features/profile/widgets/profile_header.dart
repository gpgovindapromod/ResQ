import 'package:flutter/material.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/app_state_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/resq_card.dart';

class ProfileHeader extends StatelessWidget {
  final AppStateService state;

  const ProfileHeader({super.key, required this.state});

  void _showEditProfileModal(BuildContext context) {
    final theme = Theme.of(context);
    final loc = AppLocalizations.of(context);
    final nameCtrl = TextEditingController(text: state.userName);
    final locationCtrl = TextEditingController(text: state.userLocation);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            left: AppTokens.s16,
            right: AppTokens.s16,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + AppTokens.s24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            Text(loc.translate('edit_profile'), style: theme.textTheme.titleLarge),
            const SizedBox(height: AppTokens.s16),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Full Name'),
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: locationCtrl,
              decoration: const InputDecoration(labelText: 'Area / District'),
            ),
            const SizedBox(height: AppTokens.s24),
            FilledButton(
              onPressed: () {
                state.updateProfile(name: nameCtrl.text, location: locationCtrl.text);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(loc.translate('profile_updated'))),
                );
              },
              child: Text(loc.translate('save_changes')),
            ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      locationCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final isDark = theme.brightness == Brightness.dark;
    final loc = AppLocalizations.of(context);

    return ResqCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: 'Profile avatar for ${state.userName}',
            child: ResqSquircleIcon(
              icon: state.role.icon,
              size: 56,
              iconSize: 28,
              backgroundColor: isDark ? cs.primaryContainer : c.headerBg,
              foregroundColor: isDark ? cs.onPrimaryContainer : c.onHeader,
            ),
          ),
          const SizedBox(width: AppTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(state.userName, style: theme.textTheme.titleLarge),
                const SizedBox(height: AppTokens.s4),
                Text(state.userLocation, style: theme.textTheme.bodyMedium),
                const SizedBox(height: AppTokens.s8),
                Wrap(
                  spacing: AppTokens.s8,
                  runSpacing: AppTokens.s4,
                  children: [
                    Chip(
                      avatar: Icon(state.role.icon, size: 16, color: cs.onPrimaryContainer),
                      label: Text(state.role.label),
                      backgroundColor: cs.primaryContainer,
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(loc.translate('active_status')),
                      backgroundColor: context.resqColors.riskLowBg,
                      labelStyle: theme.textTheme.labelSmall?.copyWith(color: context.resqColors.riskLowText),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: loc.translate('edit_profile'),
            icon: Icon(Icons.edit_outlined, color: cs.primary),
            onPressed: () => _showEditProfileModal(context),
          ),
        ],
      ),
    );
  }
}
