import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/services/language_service.dart';
import '../../core/theme/app_theme.dart';

/// Shared language selector dialog (replaces duplicated dialogs in header and profile).
Future<void> showLanguagePickerDialog(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final loc = AppLocalizations.of(context);

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(loc.translate('select_language')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: LanguageService.supportedLanguages.map((lang) {
          final isSelected = LanguageService.instance.currentLanguageCode == lang['code'];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.s4),
            child: ListTile(
              minTileHeight: AppTokens.minTouchTarget,
              shape: AppTokens.shapeSm,
              tileColor: isSelected ? cs.primaryContainer : null,
              title: Text(
                lang['native']!,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: isSelected ? cs.onPrimaryContainer : cs.onSurface,
                ),
              ),
              subtitle: Text(lang['name']!, style: theme.textTheme.bodySmall),
              trailing: isSelected ? Icon(Icons.check_circle_rounded, color: cs.primary) : null,
              onTap: () {
                LanguageService.instance.setLanguage(lang['code']!);
                Navigator.pop(ctx);
              },
            ),
          );
        }).toList(),
      ),
    ),
  );
}
