import 'package:flutter/material.dart';
import '../../../core/models/app_models.dart';
import '../../../core/theme/app_theme.dart';

class IncidentTypeSelector extends StatelessWidget {
  final IncidentType selectedType;
  final ValueChanged<IncidentType> onChanged;

  const IncidentTypeSelector({
    super.key,
    required this.selectedType,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - AppTokens.s12) / 2;
        return Wrap(
          spacing: AppTokens.s12,
          runSpacing: AppTokens.s12,
          children: IncidentType.values.map((type) {
            final isSelected = selectedType == type;
            return SizedBox(
              width: itemWidth,
              child: Semantics(
                selected: isSelected,
                button: true,
                label: 'Incident type: ${type.label}',
                child: Material(
                  color: isSelected ? cs.primaryContainer : cs.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppTokens.borderRadiusSm,
                    side: BorderSide(
                      color: isSelected ? cs.primary : cs.outline,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    onTap: () => onChanged(type),
                    borderRadius: AppTokens.borderRadiusSm,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 84),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.s12,
                          vertical: AppTokens.s12,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              type.icon,
                              size: 28,
                              color: isSelected ? cs.onPrimaryContainer : cs.primary,
                            ),
                            const SizedBox(height: AppTokens.s8),
                            Text(
                              type.label,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: isSelected ? cs.onPrimaryContainer : cs.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
