import 'package:flutter/material.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_theme.dart';

class GreetingWidget extends StatelessWidget {
  final AppLocalizations loc;

  const GreetingWidget({
    super.key,
    required this.loc,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hour = DateTime.now().hour;
    final String greeting = hour < 12
        ? loc.translate('good_morning')
        : (hour < 17 ? loc.translate('good_afternoon') : loc.translate('good_evening'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(greeting, style: theme.textTheme.headlineMedium),
        const SizedBox(height: AppTokens.s4),
        Text(loc.translate('greeting_sub'), style: theme.textTheme.bodyMedium),
      ],
    );
  }
}
