/// Creative Cobalt/Azure translucent vector art, flowing card ribbons,
/// vector academic emblems, and the Lumen-inspired 3D Hero Card.
///
/// Every pigment stays strictly inside Shule Altra's Cobalt/Azure brand band
/// (195°–235° HSL, zero purple/violet) so WCAG contrast & palette parity tests
/// remain 100% green in both Light and Dark themes.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion.dart';
import 'tokens.dart';

enum CardArtMotif { ribbon, orbits, bars, books, sparkles }

/// Wraps a card surface with a soft translucent Cobalt/Azure sculptural vector
/// motif tucked cleanly into the trailing corner — adding depth without ever
/// competing with foreground numerals or text.
class ShuleArtSurface extends StatelessWidget {
  const ShuleArtSurface({
    super.key,
    required this.child,
    this.motif = CardArtMotif.ribbon,
    this.tintOpacity,
    this.radius = Corners.glass,
  });

  final Widget child;
  final CardArtMotif motif;
  final double? tintOpacity;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final baseAlpha = tintOpacity ?? (isDark ? 0.14 : 0.11);

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _CardArtPainter(
                  motif: motif,
                  primary: tokens.primary,
                  accent: tokens.glowDeep,
                  alpha: baseAlpha,
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _CardArtPainter extends CustomPainter {
  const _CardArtPainter({
    required this.motif,
    required this.primary,
    required this.accent,
    required this.alpha,
  });

  final CardArtMotif motif;
  final Color primary;
  final Color accent;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    switch (motif) {
      case CardArtMotif.ribbon:
        // Sculpted translucent S-ribbon tucked cleanly on the right side
        final stroke = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (math.min(w, h) * 0.24).clamp(16.0, 34.0)
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              accent.withValues(alpha: alpha * 1.15),
              primary.withValues(alpha: alpha * 0.45),
            ],
          ).createShader(Offset.zero & size);
        final path = Path()
          ..moveTo(w * 0.72, -h * 0.08)
          ..cubicTo(w * 1.02, h * 0.18, w * 0.54, h * 0.48, w * 0.88, h * 0.78)
          ..quadraticBezierTo(w * 1.04, h * 0.94, w * 0.78, h * 1.12);
        canvas.drawPath(path, stroke);

        final rim = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = accent.withValues(alpha: alpha * 1.25);
        canvas.drawPath(path, rim);

      case CardArtMotif.orbits:
        // Concentric translucent cobalt rings in top-right corner
        final center = Offset(w * 0.92, h * 0.14);
        final maxR = math.min(w, h) * 0.72;
        for (var i = 1; i <= 3; i++) {
          final r = maxR * (i / 3);
          canvas.drawCircle(
            center,
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = i == 2 ? 12 : 2
              ..color = primary.withValues(alpha: alpha * (1.2 - i * 0.25)),
          );
        }

      case CardArtMotif.bars:
        // Soft rising academic pillar bars in bottom-right corner
        final barPaint = Paint()..color = primary.withValues(alpha: alpha * 0.9);
        final heights = [0.28, 0.44, 0.62, 0.82];
        final bw = (w * 0.06).clamp(8.0, 14.0);
        final gap = bw * 0.55;
        final startX = w - (heights.length * (bw + gap)) - 10;
        for (var i = 0; i < heights.length; i++) {
          final bh = h * heights[i] * 0.65;
          final rect = RRect.fromRectAndRadius(
            Rect.fromLTWH(startX + i * (bw + gap), h - bh + 4, bw, bh),
            Radius.circular(bw * 0.5),
          );
          canvas.drawRRect(rect, barPaint);
        }

      case CardArtMotif.books:
        // Layered translucent tilted book spines / pages on trailing edge
        canvas.save();
        canvas.translate(w * 0.86, h * 0.56);
        canvas.rotate(-0.22);
        for (var i = 0; i < 3; i++) {
          final rect = RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(i * 10.0 - 10, i * 6.0 - 6),
              width: 44,
              height: 58,
            ),
            const Radius.circular(10),
          );
          canvas.drawRRect(
            rect,
            Paint()..color = (i.isEven ? primary : accent).withValues(alpha: alpha * (1.0 - i * 0.18)),
          );
        }
        canvas.restore();

      case CardArtMotif.sparkles:
        // Soft geometric 4-point cobalt stars & arc
        final starPaint = Paint()..color = accent.withValues(alpha: alpha * 1.35);
        _drawFourPointStar(canvas, Offset(w * 0.86, h * 0.26), 14, starPaint);
        _drawFourPointStar(canvas, Offset(w * 0.76, h * 0.62), 8, starPaint);
        final arc = Path()
          ..moveTo(w * 0.65, h * 1.05)
          ..quadraticBezierTo(w * 0.82, h * 0.45, w * 1.06, h * 0.55);
        canvas.drawPath(
          arc,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10
            ..strokeCap = StrokeCap.round
            ..color = primary.withValues(alpha: alpha * 0.75),
        );
    }
  }

  void _drawFourPointStar(Canvas canvas, Offset c, double r, Paint paint) {
    final inner = r * 0.28;
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + inner * 0.4, c.dy - inner * 0.4, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + inner * 0.4, c.dy + inner * 0.4, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - inner * 0.4, c.dy + inner * 0.4, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - inner * 0.4, c.dy - inner * 0.4, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, paint);
  }

  @override
  bool shouldRepaint(_CardArtPainter old) =>
      old.motif != motif ||
      old.primary != primary ||
      old.accent != accent ||
      old.alpha != alpha;
}

/// Crisp multi-layered Cobalt & Silver vector academic trophy for Matokeo headers.
class ShuleVectorTrophy extends StatelessWidget {
  const ShuleVectorTrophy({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _TrophyVectorPainter(
          primary: tokens.primary,
          deep: tokens.blueHeroStart,
          azure: tokens.glowDeep,
        ),
      ),
    );
  }
}

class _TrophyVectorPainter extends CustomPainter {
  const _TrophyVectorPainter({
    required this.primary,
    required this.deep,
    required this.azure,
  });

  final Color primary;
  final Color deep;
  final Color azure;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft glowing halo
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.48),
      w * 0.44,
      Paint()..color = azure.withValues(alpha: 0.18),
    );

    // Trophy handles
    final handlePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.065).clamp(2.2, 4.0)
      ..color = azure;
    canvas.drawArc(
      Rect.fromLTWH(w * 0.14, h * 0.24, w * 0.22, h * 0.24),
      math.pi * 0.55,
      math.pi * 0.95,
      false,
      handlePaint,
    );
    canvas.drawArc(
      Rect.fromLTWH(w * 0.64, h * 0.24, w * 0.22, h * 0.24),
      -math.pi * 0.5,
      math.pi * 0.95,
      false,
      handlePaint,
    );

    // Cup body
    final cup = Path()
      ..moveTo(w * 0.27, h * 0.18)
      ..lineTo(w * 0.73, h * 0.18)
      ..lineTo(w * 0.68, h * 0.48)
      ..cubicTo(w * 0.65, h * 0.62, w * 0.35, h * 0.62, w * 0.32, h * 0.48)
      ..close();
    canvas.drawPath(
      cup,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [azure, primary, deep],
        ).createShader(Offset.zero & size),
    );

    // Stem + pedestal
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.44, h * 0.58, w * 0.12, h * 0.18),
        const Radius.circular(4),
      ),
      Paint()..color = primary,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.30, h * 0.74, w * 0.40, h * 0.10),
        const Radius.circular(6),
      ),
      Paint()..color = deep,
    );

    // Crisp white star inside cup
    final c = Offset(w * 0.50, h * 0.36);
    final r = w * 0.11;
    final star = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r * 0.3, c.dy - r * 0.3)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx + r * 0.3, c.dy + r * 0.3)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r * 0.3, c.dy + r * 0.3)
      ..lineTo(c.dx - r, c.dy)
      ..lineTo(c.dx - r * 0.3, c.dy - r * 0.3)
      ..close();
    canvas.drawPath(star, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_TrophyVectorPainter old) =>
      old.primary != primary || old.deep != deep || old.azure != azure;
}

/// Lumen-inspired Rich Cobalt Featured Hero Banner with floating transparent
/// 3D Graduation Cap & Hardcover Books artwork (`assets/images/hero_cap_books.png`).
class ShuleLumenHeroCard extends StatelessWidget {
  const ShuleLumenHeroCard({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
    this.imageAsset = 'assets/images/hero_cap_books.png',
    this.secondaryLabel,
    this.onSecondaryAction,
  });

  final String eyebrow;
  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;
  final String imageAsset;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final width = MediaQuery.sizeOf(context).width;
    final showArt = width >= 355 && textScale <= 1.25;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 340 || !showArt;
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Corners.hero),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tokens.blueHeroStart,
                tokens.primary,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: tokens.primary.withValues(alpha: 0.24),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Corners.hero),
            child: Stack(
              children: [
                // Subtle luminous cobalt wave & orbit accent behind text/art
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _HeroWavePainter(
                        azure: tokens.glowDeep,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: compact ? 10 : 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(Corners.pill),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.24),
                                ),
                              ),
                              child: Text(
                                eyebrow,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            const SizedBox(height: Space.sm),
                            Text(
                              title,
                              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                    color: Colors.white,
                                    height: 1.12,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: Space.xs),
                            Text(
                              body,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.88),
                                    height: 1.4,
                                  ),
                            ),
                            const SizedBox(height: Space.md),
                            Wrap(
                              spacing: Space.xs,
                              runSpacing: Space.xs,
                              children: [
                                PressScale(
                                  onTap: onAction,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 11,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(Corners.pill),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            actionLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'PlusJakartaSans',
                                              color: tokens.blueHeroStart,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 16,
                                          color: tokens.blueHeroStart,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (secondaryLabel != null && onSecondaryAction != null)
                                  PressScale(
                                    onTap: onSecondaryAction,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(Corners.pill),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.28),
                                        ),
                                      ),
                                      child: Text(
                                        secondaryLabel!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'PlusJakartaSans',
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(width: Space.sm),
                        SizedBox(
                          width: 118,
                          height: 132,
                          child: ExcludeSemantics(
                            child: Image.asset(
                              imageAsset,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const ShuleVectorTrophy(size: 72),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HeroWavePainter extends CustomPainter {
  const _HeroWavePainter({required this.azure});

  final Color azure;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final sweep = Path()
      ..moveTo(w * 0.42, h * 1.05)
      ..cubicTo(w * 0.56, h * 0.52, w * 0.80, h * 0.72, w * 1.05, h * 0.18)
      ..lineTo(w * 1.05, h * 1.05)
      ..close();
    canvas.drawPath(
      sweep,
      Paint()..color = azure.withValues(alpha: 0.22),
    );

    canvas.drawCircle(
      Offset(w * 0.88, h * 0.22),
      h * 0.42,
      Paint()..color = Colors.white.withValues(alpha: 0.08),
    );
  }

  @override
  bool shouldRepaint(_HeroWavePainter old) => old.azure != azure;
}
