/// Native Flutter port of the React Bits `<GradientASCII />` Horizon effect.
///
/// Renders a luminous animated Cobalt-to-Ice-White horizon arch composed of
/// monospaced ASCII glyphs (` =+xX0S8#@`), subtle luminance flicker, fine film
/// grain, and interactive touch-wave glyph scrambling — fading seamlessly into
/// a deep midnight obsidian canvas (`#090C15`).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'motion.dart';

class ShuleGradientAscii extends StatefulWidget {
  const ShuleGradientAscii({
    super.key,
    this.colors = const [
      Color(0xFF1E3FD8),
      Color(0xFF38BDF8),
      Color(0xFFA5D8FF),
      Color(0xFFF6F8FF),
    ],
    this.characters = ' =+xX0S8#@',
    this.cellSize = 18.0,
    this.density = 0.84,
    this.grain = 0.08,
    this.speed = 1.0,
    this.interactive = true,
  });

  final List<Color> colors;
  final String characters;
  final double cellSize;
  final double density;
  final double grain;
  final double speed;
  final bool interactive;

  @override
  State<ShuleGradientAscii> createState() => _ShuleGradientAsciiState();
}

class _TouchWave {
  _TouchWave({required this.origin, required this.bornAt});
  final Offset origin;
  final double bornAt;
}

class _ShuleGradientAsciiState extends State<ShuleGradientAscii>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  double _time = 0.0;
  double _intro = 0.0;
  int _frameCount = 0;
  final List<_TouchWave> _waves = [];
  final Map<int, TextPainter> _glyphCache = {};

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _rebuildGlyphCache();
    if (_isWidgetTest) {
      _intro = 1.0;
      _time = 1.4;
      return;
    }
    _ticker = createTicker(_onTick)..start();
  }

  void _rebuildGlyphCache() {
    for (final tp in _glyphCache.values) {
      tp.dispose();
    }
    _glyphCache.clear();
  }

  void _onTick(Duration elapsed) {
    // Cap redraw cadence around ~30fps so ASCII shimmer & film grain look
    // cinematic while staying cool and battery-friendly on mobile.
    _frameCount++;
    if (_frameCount % 2 != 0) return;

    final secs = elapsed.inMicroseconds / 1000000.0;
    if (!mounted) return;
    final reduced = MotionPrefs.of(context).reduced;
    if (reduced) {
      if (_intro < 1.0) {
        setState(() => _intro = 1.0);
      }
      return;
    }

    setState(() {
      _time = secs * widget.speed;
      _intro = (secs / 1.8).clamp(0.0, 1.0);
      _waves.removeWhere((w) => (_time - w.bornAt) > 1.25);
    });
  }

  void _spawnWave(Offset localPosition) {
    if (!widget.interactive || _isWidgetTest) return;
    setState(() {
      _waves.add(_TouchWave(origin: localPosition, bornAt: _time));
      if (_waves.length > 4) _waves.removeAt(0);
    });
  }

  @override
  void dispose() {
    _ticker?.dispose();
    for (final tp in _glyphCache.values) {
      tp.dispose();
    }
    _glyphCache.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _spawnWave(e.localPosition),
      onPointerMove: (e) {
        if (_waves.isEmpty ||
            (_time - _waves.last.bornAt) > 0.12) {
          _spawnWave(e.localPosition);
        }
      },
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _GradientAsciiPainter(
            colors: widget.colors,
            characters: widget.characters,
            cellSize: widget.cellSize,
            density: widget.density,
            grain: widget.grain,
            time: _time,
            intro: _intro,
            waves: List<_TouchWave>.of(_waves),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _GradientAsciiPainter extends CustomPainter {
  _GradientAsciiPainter({
    required this.colors,
    required this.characters,
    required this.cellSize,
    required this.density,
    required this.grain,
    required this.time,
    required this.intro,
    required this.waves,
  });

  final List<Color> colors;
  final String characters;
  final double cellSize;
  final double density;
  final double grain;
  final double time;
  final double intro;
  final List<_TouchWave> waves;

  static double _hash12(double x, double y) {
    final h = math.sin(x * 127.1 + y * 311.7) * 43758.5453123;
    return h - h.floorToDouble();
  }

  static double _smoothstep(double edge0, double edge1, double x) {
    final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    const obsidian = Color(0xFF090C15);
    canvas.drawRect(Offset.zero & size, Paint()..color = obsidian);

    // 1. Luminous Horizon Gradient Field (bright ice top arching down into cobalt & obsidian).
    final swayX = 0.06 * math.sin(time * 0.45);
    final breatheY = 0.03 * math.cos(time * 0.6);

    final horizonPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment(swayX, -1.05 + breatheY),
        radius: 1.38,
        colors: [
          colors.last.withValues(alpha: 0.96 * intro),
          colors[2].withValues(alpha: 0.88 * intro),
          colors[1].withValues(alpha: 0.72 * intro),
          colors.first.withValues(alpha: 0.56 * intro),
          const Color(0xFF0E1B4D).withValues(alpha: 0.35 * intro),
          obsidian.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.24, 0.46, 0.68, 0.84, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, horizonPaint);

    // Secondary soft sky sheen across the upper curved arch.
    final archPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFF6F8FF).withValues(alpha: 0.38 * intro),
          const Color(0xFF38BDF8).withValues(alpha: 0.24 * intro),
          const Color(0xFF1E3FD8).withValues(alpha: 0.16 * intro),
          obsidian.withValues(alpha: 0.96),
          obsidian,
        ],
        stops: const [0.0, 0.28, 0.55, 0.86, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, archPaint);

    // 2. Monospaced ASCII Character Grid driven by horizon luminance + touch waves.
    final chars = characters.isEmpty ? ' =+xX0S8#@' : characters;
    final charCount = chars.length;
    final cellH = cellSize.clamp(12.0, 28.0);
    final cellW = cellH * 0.66;
    final cols = (size.width / cellW).ceil();
    final rows = ((size.height * 0.92) / cellH).ceil();
    final glyphTick = (time * 6.0).floorToDouble();

    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );

    for (var row = 0; row < rows; row++) {
      final ny = row / math.max(1, rows); // 0 at top -> 1 at bottom
      for (var col = 0; col < cols; col++) {
        final nx = (col / math.max(1, cols)) * 2.0 - 1.0; // -1 .. +1
        final px = col * cellW + cellW * 0.5;
        final py = row * cellH + cellH * 0.5;

        // Curved horizon intensity: brightest near top arch, tapering softly downward.
        final archCurve = 0.14 * nx * nx + 0.025 * math.sin(nx * 2.6 + time * 0.7);
        final fieldY = ny + archCurve;
        final lum = (1.0 - _smoothstep(0.02, 0.88, fieldY)) * intro;
        if (lum < 0.04) continue;

        final pick = _hash12(col.toDouble(), row.toDouble());
        if (pick > density * (0.35 + lum * 0.95)) continue;

        // Subtle neighbor flicker + intro decode shimmer.
        final level = _hash12(col * 1.73 + 4.1, row * 1.37 + 2.3);
        final flickerSeed = _hash12(col * 2.31 + glyphTick, row * 2.17 + glyphTick * 0.7);
        final tone = (math.pow(lum, 0.8) + (flickerSeed - 0.5) * 0.18 + (level - 0.5) * 0.08)
            .clamp(0.0, 1.0);

        // Interactive click/touch wave scramble.
        var scramble = (1.0 - intro) * 0.8;
        for (final wave in waves) {
          final age = time - wave.bornAt;
          final dist = (Offset(px, py) - wave.origin).distance / size.height;
          final ring = math.exp(-math.pow((dist - age * 0.65) / 0.075, 2));
          final env = (1.0 - (age / 1.25)).clamp(0.0, 1.0);
          scramble = math.max(scramble, ring * env);
        }

        var idx = (tone * (charCount - 1)).round().clamp(0, charCount - 1);
        if (scramble > 0.08) {
          final sPick = _hash12(col * 3.7 + glyphTick * 2.3, row * 4.1);
          if (sPick < scramble * 1.1) {
            idx = 1 + ((_hash12(col + glyphTick, row + 7.1) * (charCount - 1)).floor() % (charCount - 1));
          }
        }
        final ch = chars[idx];
        if (ch == ' ') continue;

        final glyphAlpha = (0.12 + lum * 0.78) * (0.55 + 0.45 * level);
        final glyphColor = Color.lerp(
          const Color(0xFF60A5FA),
          const Color(0xFFF8FAFF),
          (lum * 1.15).clamp(0.0, 1.0),
        )!
            .withValues(alpha: glyphAlpha.clamp(0.0, 0.92));

        textPainter.text = TextSpan(
          text: ch,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: cellH * 0.78,
            fontWeight: lum > 0.65 ? FontWeight.w500 : FontWeight.w400,
            color: glyphColor,
            height: 1.0,
            shadows: lum > 0.45
                ? [
                    Shadow(
                      color: const Color(0xFF93C5FD).withValues(alpha: 0.42 * lum),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
        );
        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(px - textPainter.width * 0.5, py - textPainter.height * 0.5),
        );
      }
    }

    // 3. Visible fine film grain over the horizon gradient.
    if (grain > 0.005) {
      final grainTick = (time * 12.0).floorToDouble();
      final grainPaintLight = Paint()
        ..color = Colors.white.withValues(alpha: (grain * 1.45).clamp(0.0, 0.22));
      final grainPaintDark = Paint()
        ..color = obsidian.withValues(alpha: (grain * 1.75).clamp(0.0, 0.28));

      const step = 12.0;
      for (var y = 0.0; y < size.height * 0.9; y += step) {
        for (var x = 0.0; x < size.width; x += step) {
          final r1 = _hash12(x * 0.13 + grainTick, y * 0.17);
          final r2 = _hash12(x * 0.29, y * 0.23 + grainTick);
          final gx = x + r1 * step;
          final gy = y + r2 * step;
          canvas.drawRect(
            Rect.fromLTWH(gx, gy, 1.35, 1.35),
            r1 > 0.5 ? grainPaintLight : grainPaintDark,
          );
        }
      }
    }

    // 4. Clean obsidian bottom fade so typography sits on pure, high-contrast midnight.
    final bottomFade = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          obsidian.withValues(alpha: 0.0),
          obsidian.withValues(alpha: 0.45),
          obsidian.withValues(alpha: 0.94),
          obsidian,
        ],
        stops: const [0.46, 0.68, 0.88, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bottomFade);
  }

  @override
  bool shouldRepaint(covariant _GradientAsciiPainter oldDelegate) {
    return oldDelegate.time != time ||
        oldDelegate.intro != intro ||
        oldDelegate.waves.length != waves.length;
  }
}
