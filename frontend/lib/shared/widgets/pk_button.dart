import 'package:flutter/material.dart';
import '../../app/theme.dart';
import 'pk_animations.dart';

/// Pill-shaped primary CTA button with press scale-down and loading spinner.
class PkPrimaryButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Widget? icon;
  final bool expand;

  const PkPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.expand = true,
  });

  @override
  State<PkPrimaryButton> createState() => _PkPrimaryButtonState();
}

class _PkPrimaryButtonState extends State<PkPrimaryButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;

    final button = Listener(
      onPointerDown: _enabled ? (_) => setState(() => _pressed = true) : null,
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed && _enabled ? 0.97 : 1.0,
        duration: PkMotion.resolve(context, PkMotion.fast),
        curve: PkMotion.curve,
        child: FilledButton(
          onPressed: _enabled ? widget.onPressed : null,
          child: AnimatedSwitcher(
            duration: PkMotion.resolve(context, PkMotion.fast),
            child: widget.loading
                ? SizedBox(
                    key: const ValueKey('spinner'),
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: c.onAccent,
                    ),
                  )
                : Row(
                    key: ValueKey(widget.label),
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.icon != null) ...[
                        widget.icon!,
                        const SizedBox(width: PkSpacing.xs),
                      ],
                      Flexible(
                        child: Text(
                          widget.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );

    if (!widget.expand) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}

/// Pill-shaped secondary outlined button with press scale-down and loading state.
class PkOutlinedButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Widget? icon;
  final bool expand;
  final Color? foregroundColor;

  const PkOutlinedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.expand = true,
    this.foregroundColor,
  });

  @override
  State<PkOutlinedButton> createState() => _PkOutlinedButtonState();
}

class _PkOutlinedButtonState extends State<PkOutlinedButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final fg = widget.foregroundColor ?? c.textPrimary;

    final button = Listener(
      onPointerDown: _enabled ? (_) => setState(() => _pressed = true) : null,
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed && _enabled ? 0.97 : 1.0,
        duration: PkMotion.resolve(context, PkMotion.fast),
        curve: PkMotion.curve,
        child: OutlinedButton(
          onPressed: _enabled ? widget.onPressed : null,
          style: OutlinedButton.styleFrom(foregroundColor: fg),
          child: widget.loading
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.icon != null) ...[
                      widget.icon!,
                      const SizedBox(width: PkSpacing.sm),
                    ],
                    Flexible(
                      child: Text(
                        widget.label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );

    if (!widget.expand) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}
