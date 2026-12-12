import 'package:flutter/material.dart';
import '../../app/theme.dart';
import 'pk_animations.dart';
import 'pk_button.dart';
import 'pk_card.dart';

/// Smooth 60fps shimmer placeholder box that respects reduce-motion.
class PkShimmerBox extends StatefulWidget {
  final double? width;
  final double height;
  final double borderRadius;

  const PkShimmerBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = PkRadius.card,
  });

  @override
  State<PkShimmerBox> createState() => _PkShimmerBoxState();
}

class _PkShimmerBoxState extends State<PkShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    if (PkMotion.reduceMotion(context)) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final shift = (_controller.value * 2) - 1;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment(-1.2 + shift, 0),
              end: Alignment(1.2 + shift, 0),
              colors: [c.surface, c.surfaceRaised, c.surface],
            ),
          ),
        );
      },
    );
  }
}

/// Skeleton list loader for feeds, posts, and comments.
class PkListSkeleton extends StatelessWidget {
  final int itemCount;
  final double itemHeight;

  const PkListSkeleton({super.key, this.itemCount = 4, this.itemHeight = 84});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        itemCount,
        (i) => Padding(
          padding: const EdgeInsets.only(bottom: PkSpacing.sm),
          child: PkShimmerBox(height: itemHeight),
        ),
      ),
    );
  }
}

/// Skeleton grid loader for template cards.
class PkGridSkeleton extends StatelessWidget {
  final int itemCount;

  const PkGridSkeleton({super.key, this.itemCount = 4});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: PkSpacing.sm,
        mainAxisSpacing: PkSpacing.sm,
        childAspectRatio: 0.78,
      ),
      itemCount: itemCount,
      itemBuilder: (_, _) => const PkShimmerBox(height: 180),
    );
  }
}

/// Consistent empty state card/view with optional primary action.
class PkEmptyView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const PkEmptyView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: PkCard(
          padding: const EdgeInsets.all(PkSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  borderRadius: BorderRadius.circular(PkRadius.card),
                ),
                child: Icon(icon, color: c.textSecondary, size: 24),
              ),
              const SizedBox(height: PkSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: context.pkText.titleMedium,
              ),
              const SizedBox(height: PkSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: context.pkText.bodyMedium?.copyWith(
                  color: c.textSecondary,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: PkSpacing.md),
                PkPrimaryButton(
                  label: actionLabel!,
                  onPressed: onAction,
                  expand: false,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Consistent error & offline state view with a retry button.
class PkErrorView extends StatelessWidget {
  final String title;
  final String message;
  final bool isOffline;
  final VoidCallback onRetry;

  const PkErrorView({
    super.key,
    this.title = 'Something went wrong',
    required this.message,
    this.isOffline = false,
    required this.onRetry,
  });

  factory PkErrorView.fromError(
    Object error, {
    Key? key,
    required VoidCallback onRetry,
  }) {
    final raw = error.toString().toLowerCase();
    final offline =
        raw.contains('socketexception') ||
        raw.contains('connection') ||
        raw.contains('network') ||
        raw.contains('failed host lookup');

    return PkErrorView(
      key: key,
      isOffline: offline,
      title: offline ? 'You appear to be offline' : 'Could not load data',
      message: offline
          ? 'Check your internet connection and try again.'
          : 'We hit a snag talking to PostKit. Please try again.',
      onRetry: onRetry,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: PkCard(
          padding: const EdgeInsets.all(PkSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: c.danger.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(PkRadius.card),
                ),
                child: Icon(
                  isOffline
                      ? Icons.wifi_off_rounded
                      : Icons.error_outline_rounded,
                  color: c.danger,
                  size: 24,
                ),
              ),
              const SizedBox(height: PkSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: context.pkText.titleMedium,
              ),
              const SizedBox(height: PkSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: context.pkText.bodyMedium?.copyWith(
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: PkSpacing.md),
              PkPrimaryButton(
                label: 'Try again',
                onPressed: onRetry,
                expand: false,
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
