import 'package:flutter/material.dart';
import '../../app/theme.dart';

/// Geometric PostKit logo mark + optional wordmark.
class PkLogo extends StatelessWidget {
  final double size;
  final bool showWordmark;

  const PkLogo({super.key, this.size = 48, this.showWordmark = true});

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.accentMuted,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: c.accent.withValues(alpha: 0.35), width: 1.2),
      ),
      child: Icon(
        Icons.auto_awesome_mosaic_rounded,
        color: c.accent,
        size: size * 0.52,
        semanticLabel: 'PostKit logo',
      ),
    );

    if (!showWordmark) return mark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: PkSpacing.sm),
        Text(
          'PostKit',
          style: context.pkText.headlineLarge?.copyWith(letterSpacing: -0.6),
        ),
      ],
    );
  }
}
