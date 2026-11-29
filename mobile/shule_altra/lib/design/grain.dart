/// Deterministic tactile sandstone micro-grain texture overlay.
///
/// Renders a featherweight, zero-allocation micro-speckle texture across the
/// canvas so surfaces carry subtle paper/sand depth without GPU shader cost,
/// decorative blur blobs, or scroll jank.
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Paints a deterministic fine sand grain across the available canvas bounds.
class ShuleSandGrainOverlay extends StatelessWidget {
  const ShuleSandGrainOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _SandGrainPainter(
            brightness: tokens.brightness,
            darkSpeckle: tokens.ink.withValues(alpha: isDark ? 0.042 : 0.03),
            lightSpeckle: tokens.surface.withValues(alpha: isDark ? 0.03 : 0.04),
            warmAzureSpeckle: tokens.glowDeep.withValues(alpha: isDark ? 0.032 : 0.022),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _SandGrainPainter extends CustomPainter {
  _SandGrainPainter({
    required this.brightness,
    required this.darkSpeckle,
    required this.lightSpeckle,
    required this.warmAzureSpeckle,
  });

  final Brightness brightness;
  final Color darkSpeckle;
  final Color lightSpeckle;
  final Color warmAzureSpeckle;

  static const int _gridColumns = 24;
  static const int _gridRows = 28;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final darkPaint = Paint()..color = darkSpeckle;
    final lightPaint = Paint()..color = lightSpeckle;
    final accentPaint = Paint()..color = warmAzureSpeckle;

    final cellW = size.width / _gridColumns;
    final cellH = size.height / _gridRows;

    for (var row = 0; row < _gridRows; row++) {
      for (var col = 0; col < _gridColumns; col++) {
        // Deterministic spatial hash so dots never jitter across frames.
        final seed = ((row * 73856093) ^ (col * 19349663) ^ 0x5A17) & 0x7FFFFFFF;
        final jx = ((seed & 0xFF) / 255.0);
        final jy = (((seed >> 8) & 0xFF) / 255.0);
        final variant = (seed >> 16) % 7;
        final radius = 0.65 + (((seed >> 20) & 0xF) / 15.0) * 0.85;

        final dx = (col + 0.15 + jx * 0.7) * cellW;
        final dy = (row + 0.15 + jy * 0.7) * cellH;

        final paint = switch (variant) {
          0 || 1 => lightPaint,
          2 => accentPaint,
          _ => darkPaint,
        };
        canvas.drawCircle(Offset(dx, dy), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SandGrainPainter oldDelegate) {
    return oldDelegate.brightness != brightness;
  }
}
