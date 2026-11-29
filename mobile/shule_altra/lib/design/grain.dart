/// Pixel-crisp deterministic sandstone & film grain texture overlay.
///
/// Generates a single cached 128x128 RGBA micro-noise tile once via
/// `ui.decodeImageFromPixels` and tiles it smoothly with an `ImageShader`
/// inside a `RepaintBoundary` — giving real matte sandstone / editorial film
/// texture across every screen at zero per-frame allocation cost.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'tokens.dart';

class ShuleSandGrainOverlay extends StatefulWidget {
  const ShuleSandGrainOverlay({
    super.key,
    this.intensity,
  });

  /// Optional opacity override (0.0–0.25). Defaults to a subtle yet clearly
  /// tactile film grain calibrated for Light and Dark themes.
  final double? intensity;

  @override
  State<ShuleSandGrainOverlay> createState() => _ShuleSandGrainOverlayState();
}

class _ShuleSandGrainOverlayState extends State<ShuleSandGrainOverlay> {
  static ui.Image? _cachedLightTile;
  static ui.Image? _cachedDarkTile;
  static Future<ui.Image>? _lightPending;
  static Future<ui.Image>? _darkPending;

  ui.Image? _tile;
  Brightness? _loadedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = ShuleTokens.of(context).brightness;
    if (_loadedFor == brightness && _tile != null) return;
    _loadedFor = brightness;
    _loadTile(brightness);
  }

  void _loadTile(Brightness brightness) {
    final existing =
        brightness == Brightness.dark ? _cachedDarkTile : _cachedLightTile;
    if (existing != null) {
      _tile = existing;
      return;
    }

    final future = brightness == Brightness.dark
        ? (_darkPending ??= _buildNoiseTile(isDark: true))
        : (_lightPending ??= _buildNoiseTile(isDark: false));

    future.then((image) {
      if (brightness == Brightness.dark) {
        _cachedDarkTile = image;
      } else {
        _cachedLightTile = image;
      }
      if (!mounted) return;
      if (_loadedFor == brightness) {
        setState(() => _tile = image);
      }
    });
  }

  static Future<ui.Image> _buildNoiseTile({required bool isDark}) {
    const size = 128;
    final bytes = Uint8List(size * size * 4);
    var seed = isDark ? 0x2F6E2B1 : 0x517CC1B;

    for (var i = 0; i < size * size; i++) {
      // Fast deterministic xorshift32 PRNG for crisp 1px film grain.
      seed ^= (seed << 13) & 0xFFFFFFFF;
      seed ^= (seed >> 17) & 0xFFFFFFFF;
      seed ^= (seed << 5) & 0xFFFFFFFF;
      final v = seed & 0xFF;
      final offset = i * 4;

      if (isDark) {
        // Subtle cool silver/slate mineral grain on deep navy canvas.
        final bright = v > 158;
        final dark = v < 72;
        if (bright) {
          bytes[offset] = 226;
          bytes[offset + 1] = 236;
          bytes[offset + 2] = 255;
          bytes[offset + 3] = ((v - 158) * 1.4).clamp(0, 140).toInt();
        } else if (dark) {
          bytes[offset] = 8;
          bytes[offset + 1] = 13;
          bytes[offset + 2] = 26;
          bytes[offset + 3] = ((72 - v) * 1.6).clamp(0, 130).toInt();
        } else {
          bytes[offset + 3] = 0;
        }
      } else {
        // Tactile warm-sand / slate paper grain on light slate canvas.
        final dark = v < 105;
        final light = v > 210;
        if (dark) {
          bytes[offset] = 30;
          bytes[offset + 1] = 41;
          bytes[offset + 2] = 59;
          bytes[offset + 3] = ((105 - v) * 1.35).clamp(0, 135).toInt();
        } else if (light) {
          bytes[offset] = 255;
          bytes[offset + 1] = 255;
          bytes[offset + 2] = 255;
          bytes[offset + 3] = ((v - 210) * 1.5).clamp(0, 90).toInt();
        } else {
          bytes[offset + 3] = 0;
        }
      }
    }

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      bytes,
      size,
      size,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final opacity = widget.intensity ?? (isDark ? 0.14 : 0.12);

    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _TiledGrainPainter(
            image: _tile,
            opacity: opacity,
            fallbackTint: tokens.ink.withValues(alpha: isDark ? 0.045 : 0.035),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _TiledGrainPainter extends CustomPainter {
  _TiledGrainPainter({
    required this.image,
    required this.opacity,
    required this.fallbackTint,
  });

  final ui.Image? image;
  final double opacity;
  final Color fallbackTint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final tile = image;
    if (tile != null) {
      final paint = Paint()
        ..shader = ui.ImageShader(
          tile,
          TileMode.repeated,
          TileMode.repeated,
          Matrix4.identity().storage,
        )
        ..color = Colors.white.withValues(alpha: opacity.clamp(0.0, 1.0));
      canvas.drawRect(Offset.zero & size, paint);
      return;
    }

    // Immediate deterministic micro-grain fallback during first frame decode.
    final dotPaint = Paint()..color = fallbackTint;
    const cols = 28;
    const rows = 36;
    final cw = size.width / cols;
    final ch = size.height / rows;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final seed = ((r * 73856093) ^ (c * 19349663) ^ 0x5A17) & 0x7FFFFFFF;
        final dx = (c + ((seed & 0xFF) / 255.0)) * cw;
        final dy = (r + (((seed >> 8) & 0xFF) / 255.0)) * ch;
        canvas.drawRect(Rect.fromLTWH(dx, dy, 1.2, 1.2), dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TiledGrainPainter oldDelegate) {
    return oldDelegate.image != image || oldDelegate.opacity != opacity;
  }
}
