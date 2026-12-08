import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';

/// Subtle pulsing placeholder block for skeleton loading states (respects reduced motion).
class SkeletonBox extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;

  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = AppTokens.radiusSm,
  });

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.all(Radius.circular(widget.radius)),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final color = Color.lerp(
          cs.surfaceContainerHigh,
          cs.surfaceContainerLow,
          _controller.value,
        );
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.all(Radius.circular(widget.radius)),
          ),
        );
      },
    );
  }
}

/// Reusable skeleton card matching ResqCard proportions.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppTokens.s16),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: AppTokens.borderRadiusMd,
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonBox(width: 96, height: 22, radius: AppTokens.radiusPill),
              Spacer(),
              SkeletonBox(width: 60, height: 16),
            ],
          ),
          SizedBox(height: AppTokens.s12),
          SkeletonBox(width: 200, height: 18),
          SizedBox(height: AppTokens.s8),
          SkeletonBox(height: 14),
          SizedBox(height: AppTokens.s8),
          SkeletonBox(width: 160, height: 14),
        ],
      ),
    );
  }
}

/// Calm, clear empty state for filtered lists or no active items.
class EmptyStateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.s24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(AppTokens.s16),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 36, color: cs.onPrimaryContainer),
              ),
              const SizedBox(height: AppTokens.s16),
              Text(context.tr(title), textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
              const SizedBox(height: AppTokens.s8),
              Text(context.tr(message), textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppTokens.s16),
                OutlinedButton(onPressed: onAction, child: Text(context.tr(actionLabel!))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Actionable error state with retry callback.
class ErrorStateView extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onRetry;

  const ErrorStateView({
    super.key,
    this.title = 'Unable to load right now',
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.s24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(AppTokens.s16),
                decoration: BoxDecoration(color: cs.errorContainer, shape: BoxShape.circle),
                child: Icon(Icons.error_outline_rounded, size: 32, color: cs.onErrorContainer),
              ),
              const SizedBox(height: AppTokens.s12),
              Text(context.tr(title), textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
              const SizedBox(height: AppTokens.s8),
              Text(context.tr(message), textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
              const SizedBox(height: AppTokens.s16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(context.tr('Try Again')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wraps any screen body so the mock state toggle (Normal / Loading / Empty / Error) works uniformly.
class MockStateSwitcher extends StatelessWidget {
  final MockViewState viewState;
  final Widget child;
  final String emptyTitle;
  final String emptyMessage;
  final IconData emptyIcon;
  final VoidCallback onResetState;

  const MockStateSwitcher({
    super.key,
    required this.viewState,
    required this.child,
    required this.onResetState,
    this.emptyTitle = 'Nothing to show here',
    this.emptyMessage = 'No records match your current view.',
    this.emptyIcon = Icons.inbox_rounded,
  });

  @override
  Widget build(BuildContext context) {
    switch (viewState) {
      case MockViewState.loading:
        return ListView.separated(
          padding: const EdgeInsets.all(AppTokens.s16),
          itemCount: 4,
          separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
          itemBuilder: (_, _) => const SkeletonCard(),
        );
      case MockViewState.empty:
        return EmptyStateView(
          icon: emptyIcon,
          title: emptyTitle,
          message: emptyMessage,
          actionLabel: 'Restore Mock Data',
          onAction: onResetState,
        );
      case MockViewState.error:
        return ErrorStateView(
          title: 'Simulated Network Error',
          message: 'Could not reach KSDMA relief feed. Cached offline data remains available.',
          onRetry: onResetState,
        );
      case MockViewState.normal:
        return child;
    }
  }
}
