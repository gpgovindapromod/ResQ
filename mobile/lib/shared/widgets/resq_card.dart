import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

/// Elevated crisp card used consistently across ResQ screens with soft shadow and hairline border.
class ResqCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final BorderSide? borderSide;
  final double elevation;

  const ResqCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppTokens.s16),
    this.onTap,
    this.backgroundColor,
    this.borderSide,
    this.elevation = 1.5,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = context.resqColors;
    return Material(
      color: backgroundColor ?? cs.surfaceContainerLow,
      surfaceTintColor: c.transparent,
      shadowColor: cs.shadow,
      elevation: elevation,
      shape: RoundedRectangleBorder(
        borderRadius: AppTokens.borderRadiusMd,
        side: borderSide ?? BorderSide(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              borderRadius: AppTokens.borderRadiusMd,
              child: Padding(padding: padding, child: child),
            )
          : Padding(padding: padding, child: child),
    );
  }
}

/// Section header with >=48dp accessible action button and text-scale safety.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleLarge,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            child: Text(actionLabel!),
          ),
      ],
    );
  }
}

/// Reusable linear progress bar for shelter capacity and donation campaigns.
class CapacityBar extends StatelessWidget {
  final double ratio;
  final Color color;
  final String leftLabel;
  final String rightLabel;

  const CapacityBar({
    super.key,
    required this.ratio,
    required this.color,
    required this.leftLabel,
    required this.rightLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: AppTokens.s8,
            runSpacing: AppTokens.s4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(leftLabel, style: theme.textTheme.bodySmall),
              Text(rightLabel, style: theme.textTheme.titleSmall),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.s8),
        ClipRRect(
          borderRadius: AppTokens.borderRadiusPill,
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: cs.surfaceContainerHigh,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

/// Responsive centered container clamping content width on tablets while filling phones.
class ResponsiveContent extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveContent({
    super.key,
    required this.child,
    this.maxWidth = AppTokens.maxContentWidth,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Accessible >=48dp M3 search input matching ResQ theme tokens.
class ResqSearchField extends StatelessWidget {
  final String hintText;
  final ValueChanged<String> onChanged;

  const ResqSearchField({
    super.key,
    required this.hintText,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TextField(
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: const Icon(Icons.search_rounded),
        filled: true,
        fillColor: cs.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: AppTokens.borderRadiusMd,
          borderSide: BorderSide(color: cs.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppTokens.borderRadiusMd,
          borderSide: BorderSide(color: cs.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppTokens.borderRadiusMd,
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
      ),
    );
  }
}

/// Uniform squircle icon badge used consistently across cards, settings, guides, and quick actions.
class ResqSquircleIcon extends StatelessWidget {
  final IconData icon;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double size;
  final double iconSize;
  final BorderSide? borderSide;

  const ResqSquircleIcon({
    super.key,
    required this.icon,
    this.backgroundColor,
    this.foregroundColor,
    this.size = 42,
    this.iconSize = 20,
    this.borderSide,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? cs.primaryContainer,
        borderRadius: AppTokens.borderRadiusSm,
        border: borderSide != null ? Border.fromBorderSide(borderSide!) : null,
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: iconSize,
        color: foregroundColor ?? cs.onPrimaryContainer,
      ),
    );
  }
}

/// Uniform soft-tinted circular trailing arrow indicator for actionable cards and rows.
class ResqTrailingArrow extends StatelessWidget {
  final Color? accent;

  const ResqTrailingArrow({super.key, this.accent});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = accent ?? cs.primary;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(Icons.arrow_forward_rounded, size: 18, color: color),
    );
  }
}
