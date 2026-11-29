/// Calm hairline ledger primitives for Shule Altra mobile.
///
/// Follows `DESIGN_DIRECTION.md` across every screen:
///  * [ShuleBackdrop] paints a clean, flat slate canvas — zero radial glow blobs.
///  * [ShuleGlassCard] paints a crisp 12px flat surface with a 1px hairline
///    border — zero backdrop-blur, zero gradient fill, zero corner glows.
///  * [ShuleGlassBlur] renders an opaque hairline surface for the bottom dock
///    and modal sheets — zero GPU blur tax, zero colored halo shadows.
///  * [ShuleInnerTile] provides a flat 8px recessed row surface without nested
///    drop shadows.
///  * [StatusPill] renders a consistent 6px bordered semantic ledger badge
///    (icon + text) with WCAG AA contrast.
///  * [ShuleEmptyState] replaces placeholder zeros or bare dashes with an honest
///    one-line explanation and an optional primary action.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'grain.dart';
import 'motion.dart';
import 'tokens.dart';

/// Clean solid ledger canvas layered with a featherweight sandy grain overlay.
class ShuleBackdrop extends StatelessWidget {
  const ShuleBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return ColoredBox(
      color: tokens.canvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ShuleSandGrainOverlay(),
          child,
        ],
      ),
    );
  }
}

/// Tactile press scale (`140ms`, scale to `0.98`) with reduced-motion guard.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.98,
    this.haptic = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _down = false;

  void _set(bool value) {
    if (_down == value) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    final prefs = MotionPrefs.of(context);
    final duration = prefs.fast;
    final target = (!prefs.reduced && _down) ? widget.scale : 1.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) ShuleHaptics.selection();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      child: AnimatedScale(
        scale: target,
        duration: duration,
        curve: Curves2.standard,
        child: widget.child,
      ),
    );
  }
}

/// Best-effort touch feedback that never throws on desktop or web.
abstract final class ShuleHaptics {
  static void selection() => unawaited(_play(HapticFeedback.selectionClick));

  static void light() => unawaited(_play(HapticFeedback.lightImpact));

  static Future<void> _play(Future<void> Function() effect) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    try {
      await effect();
    } on MissingPluginException {
      // No haptic engine on this platform.
    } on PlatformException {
      // Haptics are optional; never block user interaction.
    }
  }
}

/// Crisp 12px flat ledger card with 1px hairline border — zero glows or shadows.
class ShuleGlassCard extends StatelessWidget {
  const ShuleGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.lg),
    this.radius = Corners.card,
    this.onTap,
    this.glowCorner = false,
    this.flat = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;

  /// Kept for source compatibility; decorative corner light leaks are disabled.
  final bool glowCorner;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final shape = BorderRadius.circular(radius);

    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        color: tokens.surface,
        border: Border.all(color: tokens.border, width: 1),
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Material(
          color: Colors.transparent,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );

    if (onTap == null) return surface;
    return Semantics(
      button: true,
      child: PressableScale(
        onTap: onTap,
        scale: 0.985,
        haptic: true,
        child: surface,
      ),
    );
  }
}

/// Clean opaque hairline surface for the bottom navigation dock and sheets.
/// Zero backdrop blur overhead and zero colored glow shadows.
class ShuleGlassBlur extends StatelessWidget {
  const ShuleGlassBlur({
    super.key,
    required this.child,
    this.radius = Corners.panel,
    this.padding = const EdgeInsets.all(6),
    this.sigma = 0,
    this.shadow = false,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double sigma;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final shape = BorderRadius.circular(radius);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        color: tokens.surface,
        border: Border.all(color: tokens.border, width: 1),
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Subtle recessed 8px row surface sitting cleanly inside cards or sheets.
class ShuleInnerTile extends StatelessWidget {
  const ShuleInnerTile({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.md),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final shape = BorderRadius.circular(Corners.field);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.mutedSurface,
        borderRadius: shape,
        border: Border.all(color: tokens.border, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: shape,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                borderRadius: shape,
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
      ),
    );
  }
}

/// Consistent 6px hairline ledger status badge (icon + text, WCAG AA contrast).
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.icon,
    this.background,
    this.foreground,
    this.uppercase = false,
  });

  final String label;
  final IconData? icon;
  final Color? background;
  final Color? foreground;
  final bool uppercase;

  /// Semantic factory matching the web `StatusBadge` palette and icons.
  factory StatusPill.forStatus(BuildContext context, String status) {
    final tokens = ShuleTokens.of(context);
    final key = status.trim().toLowerCase();
    if (const {'verified', 'cleared', 'present', 'active', 'approved', 'paid'}.contains(key)) {
      return StatusPill(
        label: status,
        icon: Icons.check_circle_outline_rounded,
        background: tokens.success.withValues(alpha: 0.12),
        foreground: tokens.success,
      );
    }
    if (const {'pending', 'late', 'outstanding', 'partial', 'awaiting'}.contains(key)) {
      return StatusPill(
        label: status,
        icon: Icons.schedule_rounded,
        background: tokens.warning.withValues(alpha: 0.12),
        foreground: tokens.warning,
      );
    }
    if (const {'disputed', 'absent', 'failed', 'rejected', 'suspended', 'overdue'}.contains(key)) {
      return StatusPill(
        label: status,
        icon: Icons.error_outline_rounded,
        background: tokens.danger.withValues(alpha: 0.12),
        foreground: tokens.danger,
      );
    }
    return StatusPill(
      label: status,
      icon: Icons.info_outline_rounded,
      background: tokens.blueWash,
      foreground: tokens.blueInk,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final bg = background ?? tokens.blueWash;
    final fg = foreground ?? tokens.blueInk;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Corners.chip),
        border: Border.all(color: fg.withValues(alpha: 0.25), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              ExcludeSemantics(child: Icon(icon, size: 13, color: fg)),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                uppercase ? label.toUpperCase() : label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: uppercase ? 10 : 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: uppercase ? 0.5 : 0.0,
                  color: fg,
                  height: 1.15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Honest empty state replacing placeholder zeros or bare dashes.
class ShuleEmptyState extends StatelessWidget {
  const ShuleEmptyState({
    super.key,
    required this.title,
    this.description,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? description;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(color: tokens.ink),
          ),
          if (description != null) ...[
            const SizedBox(height: Space.xs),
            Text(
              description!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tokens.inkMuted),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: Space.md),
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, kMinTapTarget),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Corners.button),
                ),
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// Neutral icon well with crisp 8px radius and hairline border.
class ShuleGlyph extends StatelessWidget {
  const ShuleGlyph({
    super.key,
    required this.icon,
    this.size = 40,
    this.iconSize = 20,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final double size;
  final double iconSize;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? tokens.blueWash,
        borderRadius: BorderRadius.circular(Corners.field),
        border: Border.all(color: tokens.border, width: 1),
      ),
      alignment: Alignment.center,
      child: ExcludeSemantics(
        child: Icon(icon, size: iconSize, color: foreground ?? tokens.blueInk),
      ),
    );
  }
}
