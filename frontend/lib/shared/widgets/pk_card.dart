import 'package:flutter/material.dart';
import '../../app/theme.dart';

/// Clean tonal surface card with 8% subtle border and optional tap action.
class PkCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? color;
  final BorderRadius? borderRadius;

  const PkCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.color,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final radius = borderRadius ?? BorderRadius.circular(PkRadius.card);

    final content = padding != null
        ? Padding(padding: padding!, child: child)
        : child;

    return Material(
      color: color ?? c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: c.borderSubtle, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(onTap: onTap, borderRadius: radius, child: content)
          : content,
    );
  }
}
