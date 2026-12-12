import 'dart:ui';
import 'package:flutter/material.dart';
import '../../app/theme.dart';
import 'pk_animations.dart';

/// Returns the bottom padding required so scrollable content is never hidden
/// behind the floating navigation bar (works with gesture and 3-button nav).
double pkNavBarBottomClearance(BuildContext context) {
  return pkBottomClearance(context, appNavVisible: true);
}

double pkBottomClearance(BuildContext context, {bool appNavVisible = false}) =>
    MediaQuery.viewPaddingOf(context).bottom +
    (appNavVisible ? 64 + PkSpacing.sm : 0);

class PkNavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const PkNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

/// Floating pill-shaped semi-transparent bottom navigation bar with soft blur
/// and smooth animated active indicator.
class PkFloatingNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<PkNavItem> items;

  const PkFloatingNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final animDuration = PkMotion.resolve(context, PkMotion.normal);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        PkSpacing.md,
        0,
        PkSpacing.md,
        bottomInset + PkSpacing.sm,
      ),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            height: 64,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(PkRadius.pill),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.32),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(PkRadius.pill),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: c.navSurface,
                    borderRadius: BorderRadius.circular(PkRadius.pill),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.10),
                      width: 1,
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final tabWidth = constraints.maxWidth / items.length;
                      return Stack(
                        children: [
                          // Sliding active pill indicator
                          AnimatedPositioned(
                            duration: animDuration,
                            curve: PkMotion.curve,
                            left: currentIndex * tabWidth,
                            top: 0,
                            bottom: 0,
                            width: tabWidth,
                            child: Container(
                              decoration: BoxDecoration(
                                color: c.accentMuted,
                                borderRadius: BorderRadius.circular(
                                  PkRadius.pill,
                                ),
                              ),
                            ),
                          ),
                          // Tab buttons
                          Row(
                            children: List.generate(items.length, (index) {
                              final item = items[index];
                              final selected = index == currentIndex;
                              final fg = selected ? c.accent : c.textSecondary;

                              return Expanded(
                                child: Semantics(
                                  selected: selected,
                                  button: true,
                                  label: item.label,
                                  child: InkWell(
                                    onTap: () => onTap(index),
                                    borderRadius: BorderRadius.circular(
                                      PkRadius.pill,
                                    ),
                                    child: Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          AnimatedSwitcher(
                                            duration: animDuration,
                                            child: Icon(
                                              selected
                                                  ? item.activeIcon
                                                  : item.icon,
                                              key: ValueKey(selected),
                                              size: 22,
                                              color: fg,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.pkText.labelSmall
                                                ?.copyWith(
                                                  color: fg,
                                                  fontWeight: selected
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
