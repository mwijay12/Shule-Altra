/// Unified floating frosted-glass capsule bottom navigation dock for Shule Altra.
///
/// Highlights:
///  * Single unified full-pill frosted capsule (`radius: 34`, `height: 68`) with
///    real `BackdropFilter` frost, specular top border highlight, and soft bottom
///    scrim gradient so scrolling cards glide smoothly underneath.
///  * Fluid sliding Cobalt active pill indicator (`AnimatedPositioned`, 220ms).
///  * Built for 4–5 balanced tabs (with Hardened AI seated dead-center) with
///    zero awkward detached side boxes.
library;

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import 'glass.dart';
import 'motion.dart';
import 'tokens.dart';

class ShuleDockItem {
  const ShuleDockItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.isFeatured = false,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;

  /// Marks the center AI destination for subtle Cobalt highlight emphasis.
  final bool isFeatured;
}

class ShuleGlassDock extends StatelessWidget {
  const ShuleGlassDock({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.onQuickAction,
    this.quickActionTooltip = 'Quick school actions',
  });

  final List<ShuleDockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Kept optional for source compatibility; primary destinations now live
  /// cleanly inside the unified floating capsule.
  final VoidCallback? onQuickAction;
  final String quickActionTooltip;

  static const double _dockHeight = 68;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final prefs = MotionPrefs.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final capsuleRadius = BorderRadius.circular(34);
    final navShadow = BoxShadow(
      color: isDark ? const Color(0x55020617) : const Color(0x1F0F172A),
      blurRadius: 24,
      offset: const Offset(0, 10),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            tokens.canvas.withValues(alpha: 0.0),
            tokens.canvas.withValues(alpha: 0.72),
            tokens.canvas.withValues(alpha: 0.96),
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 2),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = math.min(520.0, constraints.maxWidth);
              final edge = maxWidth >= 360 ? 16.0 : 10.0;
              final width = math.max(0.0, maxWidth - edge * 2);
              final safeIndex =
                  items.isEmpty ? 0 : selectedIndex.clamp(0, items.length - 1);

              return Center(
                heightFactor: 1,
                child: SizedBox(
                  width: width,
                  height: _dockHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: capsuleRadius,
                      boxShadow: [navShadow],
                    ),
                    child: ClipRRect(
                      borderRadius: capsuleRadius,
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: tokens.surface.withValues(
                              alpha: isDark ? 0.84 : 0.90,
                            ),
                            borderRadius: capsuleRadius,
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.12)
                                  : tokens.border,
                              width: 1.1,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(5),
                            child: LayoutBuilder(
                              builder: (context, pillConstraints) {
                                final count = math.max(1, items.length);
                                final slotWidth =
                                    pillConstraints.maxWidth / count;
                                return Stack(
                                  children: [
                                    if (items.isNotEmpty)
                                      AnimatedPositioned(
                                        duration: prefs.fast,
                                        curve: Curves2.standard,
                                        left: slotWidth * safeIndex + 1,
                                        width: math.max(0, slotWidth - 2),
                                        top: 0,
                                        bottom: 0,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: tokens.primary,
                                            borderRadius:
                                                BorderRadius.circular(28),
                                          ),
                                        ),
                                      ),
                                    Row(
                                      children: [
                                        for (var i = 0; i < items.length; i++)
                                          Expanded(
                                            child: _DockTile(
                                              item: items[i],
                                              active: i == safeIndex,
                                              onTap: () => onSelected(i),
                                            ),
                                          ),
                                      ],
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
            },
          ),
        ),
      ),
    );
  }
}

class _DockTile extends StatelessWidget {
  const _DockTile({
    required this.item,
    required this.active,
    required this.onTap,
  });

  final ShuleDockItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final prefs = MotionPrefs.of(context);
    final fg = active
        ? tokens.onPrimary
        : (item.isFeatured ? tokens.primary : tokens.inkMuted);

    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      child: PressableScale(
        onTap: onTap,
        scale: 0.93,
        haptic: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.max,
            children: [
              AnimatedScale(
                scale: active && !prefs.reduced ? 1.08 : 1.0,
                duration: prefs.fast,
                curve: Curves2.standard,
                child: Icon(
                  active ? item.activeIcon : item.icon,
                  size: item.isFeatured ? 22 : 20,
                  color: fg,
                ),
              ),
              const SizedBox(height: 3),
              Flexible(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    color: fg,
                    fontSize: 10.5,
                    fontWeight: active || item.isFeatured
                        ? FontWeight.w800
                        : FontWeight.w600,
                    height: 1.05,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
