import 'package:flutter/material.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/app_models.dart';
import '../../../core/services/app_state_service.dart';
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
    final cs = theme.colorScheme;
    final state = AppStateService.instance;
    final hour = DateTime.now().hour;
    final String greeting = hour < 12
        ? loc.translate('good_morning')
        : (hour < 17 ? loc.translate('good_afternoon') : loc.translate('good_evening'));
    final firstName = state.userName.trim().split(RegExp(r'\s+')).first;
    final displayGreeting =
        firstName.isNotEmpty ? '$greeting, $firstName' : greeting;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.role != UserRole.citizen) ...[
          Chip(
            avatar: Icon(state.role.icon, size: 16, color: cs.onPrimaryContainer),
            label: Text(
              state.roleDetail.isNotEmpty
                  ? '${loc.tr(state.role.label)} • ${state.roleDetail}'
                  : loc.tr(state.role.label),
            ),
            backgroundColor: cs.primaryContainer,
            labelStyle: theme.textTheme.labelMedium?.copyWith(
              color: cs.onPrimaryContainer,
            ),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(height: AppTokens.s4),
        ],
        Text(displayGreeting, style: theme.textTheme.headlineMedium),
        const SizedBox(height: AppTokens.s4),
        Text(
          state.role == UserRole.citizen
              ? loc.translate('greeting_sub')
              : loc.tr(state.role.summary),
          style: theme.textTheme.bodyMedium,
        ),
      ],
    );
  }
}
