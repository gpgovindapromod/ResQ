import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/supabase_auth_service.dart';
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

/// Window breakpoint categories supporting small phones, large phones,
/// tablets/foldables, desktop, and web layouts.
enum DeviceSizeClass { compact, medium, expanded }

/// Responsive centered container clamping content width on tablets while filling phones.
class ResponsiveContent extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveContent({
    super.key,
    required this.child,
    this.maxWidth = AppTokens.maxContentWidth,
  });

  static DeviceSizeClass sizeClassForWidth(double width) {
    if (width >= AppTokens.railBreakpoint) return DeviceSizeClass.expanded;
    if (width >= AppTokens.tabletBreakpoint) return DeviceSizeClass.medium;
    return DeviceSizeClass.compact;
  }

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

/// Adaptive layout builder providing screen size class, orientation, and
/// available constraints without relying on fixed device dimensions.
class ResponsiveLayoutBuilder extends StatelessWidget {
  final Widget Function(
    BuildContext context,
    DeviceSizeClass sizeClass,
    BoxConstraints constraints,
  ) builder;

  const ResponsiveLayoutBuilder({super.key, required this.builder});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => builder(
        context,
        ResponsiveContent.sizeClassForWidth(constraints.maxWidth),
        constraints,
      ),
    );
  }
}

/// Accessible >=48dp M3 search input matching ResQ theme tokens.
class ResqSearchField extends StatelessWidget {
  final String hintText;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;

  const ResqSearchField({
    super.key,
    required this.hintText,
    required this.onChanged,
    this.controller,
    this.onSubmitted,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final activeController = controller;
    return TextField(
      controller: activeController,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: activeController == null
            ? null
            : ValueListenableBuilder<TextEditingValue>(
                valueListenable: activeController,
                builder: (context, value, child) {
                  if (value.text.isEmpty) return const SizedBox.shrink();
                  return IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      activeController.clear();
                      onChanged('');
                      onClear?.call();
                    },
                  );
                },
              ),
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

/// Opens a scroll-safe, safe-area-aware Material 3 modal bottom sheet that prevents
/// RenderFlex overflows across compact viewports, large font scales, and soft keyboards.
Future<T?> showResqModalSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext sheetContext) builder,
  bool includeKeyboardInsets = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppTokens.s16,
          0,
          AppTokens.s16,
          includeKeyboardInsets
              ? MediaQuery.viewInsetsOf(ctx).bottom + AppTokens.s24
              : AppTokens.s24,
        ),
        child: builder(ctx),
      ),
    ),
  );
}

/// Shared role selection modal sheet used across Auth and Profile screens.
Future<void> showResqRolePickerSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  List<UserRole>? roles,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final availableRoles = roles ?? UserRole.values;
  return showResqModalSheet<void>(
    context: context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(ctx.tr(title), style: theme.textTheme.titleLarge),
        if (subtitle != null) ...[
          const SizedBox(height: AppTokens.s4),
          Text(ctx.tr(subtitle), style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: AppTokens.s12),
        ...availableRoles.map((role) {
          final state = AppStateService.instance;
          final selected = state.role == role;
          final isPrivileged =
              role == UserRole.volunteer ||
              role == UserRole.ngoRelief ||
              role == UserRole.authority;
          final hasCloudSession = SupabaseAuthService.instance.hasSession;
          final cloudAllowed = !hasCloudSession ||
              SupabaseAuthService.instance.isRolePermittedForCloudUser(role);
          final blockedGuest = AuthService.isGuestSync && role != UserRole.citizen;
          final isPending = hasCloudSession &&
              state.requestedRole == role &&
              state.verificationStatus == 'pending';

          String roleSubtitle = ctx.tr(role.summary);
          if (blockedGuest) {
            roleSubtitle = ctx.tr('Sign in with a verified account to switch roles.');
          } else if (isPending) {
            roleSubtitle = ctx.tr('Verification pending admin approval.');
          } else if (hasCloudSession && isPrivileged && !cloudAllowed) {
            roleSubtitle = ctx.tr('Requires organization/authority verification approval.');
          }

          return Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.s8),
            child: ListTile(
              minTileHeight: AppTokens.minTouchTarget,
              shape: AppTokens.shapeSm,
              tileColor: selected ? cs.primaryContainer : cs.surfaceContainerLow,
              leading: Icon(role.icon, color: selected ? cs.onPrimaryContainer : cs.primary),
              title: Text(ctx.tr(role.label), style: theme.textTheme.titleSmall),
              subtitle: Text(roleSubtitle, style: theme.textTheme.bodySmall),
              trailing: selected
                  ? Icon(Icons.check_circle_rounded, color: cs.primary)
                  : (hasCloudSession && isPrivileged && !cloudAllowed
                      ? Icon(Icons.verified_user_outlined, color: cs.secondary)
                      : null),
              onTap: () async {
                if (blockedGuest) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ctx.tr('Emergency Guest sessions are restricted to Citizen tools. Please sign in to switch roles.'),
                      ),
                    ),
                  );
                  return;
                }
                if (hasCloudSession && isPrivileged && !cloudAllowed) {
                  Navigator.pop(ctx);
                  await _showRoleVerificationDialog(context, role);
                  return;
                }
                await state.setRole(role);
                if (ctx.mounted) Navigator.pop(ctx);
              },
            ),
          );
        }),
      ],
    ),
  );
}

Future<void> _showRoleVerificationDialog(BuildContext context, UserRole targetRole) async {
  final orgCtrl = TextEditingController(text: AppStateService.instance.roleDetail);
  final regCtrl = TextEditingController();
  final notesCtrl = TextEditingController();
  final loc = AppLocalizations.of(context);
  await showDialog<void>(
    context: context,
    builder: (dlgCtx) => AlertDialog(
      title: Text(loc.tr('Request ${targetRole.label} Verification')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              loc.tr(
                'Elevated Authority and NGO roles must be verified before dashboard privileges are unlocked.',
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: orgCtrl,
              decoration: InputDecoration(
                labelText: loc.tr('Organization / Department Name'),
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: regCtrl,
              decoration: InputDecoration(
                labelText: loc.tr('Jurisdiction / Registration ID'),
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: notesCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: loc.tr('Official Contact or Notes'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dlgCtx),
          child: Text(loc.translate('cancel')),
        ),
        FilledButton(
          onPressed: () async {
            final org = orgCtrl.text.trim();
            if (org.isEmpty) return;
            Navigator.pop(dlgCtx);
            final ok = await SupabaseAuthService.instance.submitRoleVerificationRequest(
              requestedRole: targetRole,
              organizationName: org,
              jurisdictionOrRegNo: regCtrl.text,
              supportingNotes: notesCtrl.text,
            );
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  ok
                      ? loc.tr('Verification request submitted for admin approval.')
                      : loc.tr('Could not submit verification request right now.'),
                ),
              ),
            );
          },
          child: Text(loc.tr('Submit Request')),
        ),
      ],
    ),
  );
  orgCtrl.dispose();
  regCtrl.dispose();
  notesCtrl.dispose();
}
