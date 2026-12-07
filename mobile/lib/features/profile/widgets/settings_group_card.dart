import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/resq_card.dart';

class SettingsItem {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool hasSwitch;
  final bool switchValue;
  final ValueChanged<bool>? onChanged;

  const SettingsItem({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.hasSwitch = false,
    this.switchValue = false,
    this.onChanged,
  });
}

class SettingsGroupCard extends StatelessWidget {
  final List<SettingsItem> items;

  const SettingsGroupCard({
    super.key,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return ResqCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: List.generate(items.length, (index) {
          final item = items[index];
          return Column(
            children: [
              ListTile(
                minTileHeight: AppTokens.minTouchTarget,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.s16,
                  vertical: AppTokens.s4,
                ),
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: cs.surfaceContainerHigh,
                  child: Icon(item.icon, color: cs.primary, size: 20),
                ),
                title: Text(item.title, style: theme.textTheme.titleSmall),
                subtitle: item.subtitle != null
                    ? Text(item.subtitle!, style: theme.textTheme.bodySmall)
                    : null,
                trailing: item.hasSwitch
                    ? Semantics(
                        label: item.title,
                        child: Switch(value: item.switchValue, onChanged: item.onChanged),
                      )
                    : Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
                onTap: item.hasSwitch
                    ? () => item.onChanged?.call(!item.switchValue)
                    : item.onTap,
              ),
              if (index < items.length - 1) const Divider(indent: 64),
            ],
          );
        }),
      ),
    );
  }
}
