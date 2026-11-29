/// Floating frosted blue glass dock + detached glowing blue action orb.
///
/// Follows the signature geometry shared across the reference apps:
///  * floating stadium capsule (`radius: 999`, side margins, never edge-stuck)
///    using bounded [ShuleGlassBlur] (one of the few surfaces allowed real blur);
///  * all four destinations keep both icon and crisp label visible so every tab
///    is one tap away without guessing;
///  * detached glowing blue circular action orb on the right opening a frosted
///    Quick School Actions sheet relevant to Shule Altra.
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
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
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
  final VoidCallback? onQuickAction;
  final String quickActionTooltip;

  static const double _orbSize = 54;
  static const double _gap = 8;
  static const double _dockHeight = 64;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final prefs = MotionPrefs.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final capsuleRadius = BorderRadius.circular(Corners.dock + 6);
    final navShadow = BoxShadow(
      color: isDark ? const Color(0x38020617) : const Color(0x140F172A),
      blurRadius: 18,
      offset: const Offset(0, 6),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            tokens.canvas.withValues(alpha: 0.0),
            tokens.canvas.withValues(alpha: 0.88),
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 2),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = math.min(540.0, constraints.maxWidth);
              final edge = maxWidth >= 360 ? 14.0 : 8.0;
              final width = math.max(0.0, maxWidth - edge * 2);
              final showOrbInline = onQuickAction != null && width >= 300;
              final safeIndex = items.isEmpty
                  ? 0
                  : selectedIndex.clamp(0, items.length - 1);

              final dockPill = SizedBox(
                height: _dockHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: capsuleRadius,
                    boxShadow: [navShadow],
                  ),
                  child: ClipRRect(
                    borderRadius: capsuleRadius,
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tokens.surface.withValues(
                            alpha: isDark ? 0.88 : 0.92,
                          ),
                          borderRadius: capsuleRadius,
                          border: Border.all(
                            color: tokens.border,
                            width: 1,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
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
                                          borderRadius: BorderRadius.circular(
                                            Corners.button + 2,
                                          ),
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
              );

              final orb = onQuickAction == null
                  ? null
                  : _BlueQuickOrb(
                      size: _orbSize,
                      tooltip: quickActionTooltip,
                      shadow: navShadow,
                      onTap: onQuickAction!,
                    );

              return Center(
                heightFactor: 1,
                child: SizedBox(
                  width: width,
                  child: showOrbInline && orb != null
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: dockPill),
                            const SizedBox(width: _gap),
                            orb,
                          ],
                        )
                      : dockPill,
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
    final fg = active ? tokens.onPrimary : tokens.inkMuted;

    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      child: PressableScale(
        onTap: onTap,
        scale: 0.94,
        haptic: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.max,
            children: [
              AnimatedScale(
                scale: active && !prefs.reduced ? 1.06 : 1.0,
                duration: prefs.fast,
                curve: Curves2.standard,
                child: Icon(
                  active ? item.activeIcon : item.icon,
                  size: 20,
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
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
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

/// Flat rounded-square primary quick-actions trigger (zero orb glow or sparkles).
class _BlueQuickOrb extends StatelessWidget {
  const _BlueQuickOrb({
    required this.size,
    required this.tooltip,
    required this.shadow,
    required this.onTap,
  });

  final double size;
  final String tooltip;
  final BoxShadow shadow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: PressableScale(
          key: const Key('shule-quick-orb'),
          onTap: onTap,
          scale: 0.95,
          haptic: true,
          child: SizedBox.square(
            dimension: size,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.primary,
                borderRadius: BorderRadius.circular(Corners.dock + 4),
                border: Border.all(color: tokens.primary, width: 1),
                boxShadow: [shadow],
              ),
              child: Center(
                child: Icon(
                  Icons.grid_view_rounded,
                  size: 22,
                  color: tokens.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted glass Quick School Actions sheet launched from the blue orb.
Future<void> showShuleQuickSheet(
  BuildContext context, {
  required String sourceLabel,
  required bool isDark,
  required VoidCallback onOpenRegister,
  required VoidCallback onOpenDay,
  required VoidCallback onOpenMore,
  required VoidCallback onToggleTheme,
  VoidCallback? onOpenSavedTimetable,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final tokens = ShuleTokens.of(sheetContext);
      void run(VoidCallback action) {
        Navigator.of(sheetContext).pop();
        action();
      }

      return Padding(
        padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md),
        child: ShuleGlassBlur(
          radius: Corners.panel,
          sigma: 24,
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.lg),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: tokens.border,
                      borderRadius: BorderRadius.circular(Corners.pill),
                    ),
                  ),
                ),
                const SizedBox(height: Space.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Quick school actions',
                            style: Theme.of(sheetContext).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 4),
                          StatusPill(
                            label: sourceLabel,
                            icon: Icons.school_outlined,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: Icon(Icons.close_rounded, color: tokens.inkMuted),
                    ),
                  ],
                ),
                const SizedBox(height: Space.lg),
                _QuickSheetTile(
                  icon: Icons.people_outline_rounded,
                  title: 'Learner register',
                  subtitle: 'Search, filter and inspect learners page by page',
                  onTap: () => run(onOpenRegister),
                ),
                const SizedBox(height: Space.sm),
                _QuickSheetTile(
                  icon: Icons.event_note_outlined,
                  title: 'School day & practice',
                  subtitle: 'Practice roll call and view the sample timetable',
                  onTap: () => run(onOpenDay),
                ),
                if (onOpenSavedTimetable != null) ...[
                  const SizedBox(height: Space.sm),
                  _QuickSheetTile(
                    icon: Icons.calendar_month_outlined,
                    title: 'Saved school timetable',
                    subtitle: 'Read-only class schedule from your school',
                    onTap: () => run(onOpenSavedTimetable),
                  ),
                ],
                const SizedBox(height: Space.sm),
                _QuickSheetTile(
                  icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                  title: isDark ? 'Switch to Day theme' : 'Switch to Night theme',
                  subtitle: 'Blue glass theme adapts cleanly day and night',
                  onTap: () => run(onToggleTheme),
                ),
                const SizedBox(height: Space.sm),
                _QuickSheetTile(
                  icon: Icons.tune_outlined,
                  title: 'Connection & limits',
                  subtitle: 'Inspect session source, Firebase config or sign out',
                  onTap: () => run(onOpenMore),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _QuickSheetTile extends StatelessWidget {
  const _QuickSheetTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return ShuleInnerTile(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
      child: Row(
        children: [
          ShuleGlyph(icon: icon, size: 40),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: tokens.inkMuted),
        ],
      ),
    );
  }
}
