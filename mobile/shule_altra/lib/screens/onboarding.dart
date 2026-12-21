/// Editorial Obsidian + GradientASCII Animated Onboarding for Shule Altra.
///
/// Highlights:
///  * Live `ShuleGradientAscii` horizon inside each rounded showcase stage,
///    paired with floating dark-glass animated UI previews & swipe parallax.
///  * Slide 1: Animated Command Deck attendance ring + pulsing sync sparkline.
///  * Slide 2: Layered official PDF Report Card with glowing print-scan sweep.
///  * Slide 3: Cycling 6-Role Command Matrix + miniature 5-tab AI dock preview.
///  * Zero demo shortcuts, zero purple/violet hues, reduced-motion & test safe.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/locale_controller.dart';
import '../app/theme_controller.dart';
import '../design/glass.dart';
import '../design/gradient_ascii.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';

enum _SlideScene { command, documents, roles }

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.scene,
    required this.metrics,
  });

  final String eyebrow;
  final String title;
  final String body;
  final _SlideScene scene;
  final List<String> metrics;
}

List<_OnboardingSlide> _slidesOf(bool sw) => <_OnboardingSlide>[
  _OnboardingSlide(
    eyebrow: sw ? 'DAFTARI KUU LA SHULE' : 'SCHOOL COMMAND DESK',
    title: sw
        ? 'Shule yako,\niko wazi.'
        : 'Your school,\nin clear view.',
    body: sw
        ? 'Fuatilia mahudhurio ya kila siku, ukusanyaji wa ada, na ufaulu wa NECTA CSEE kutoka Kidato cha 1 hadi 4 kutoka sehemu moja inayoaminika.'
        : 'Follow daily attendance, fee collections, and NECTA CSEE performance across Form 1 to Form 4 from one reliable workspace.',
    scene: _SlideScene.command,
    metrics: sw
        ? ['Wanafunzi 150', '96.7% wapo', 'Kidato 1–4']
        : ['150 learners', '96.7% present', 'Form 1–4'],
  ),
  _OnboardingSlide(
    eyebrow: sw ? 'HATI RASMI NA PDF' : 'OFFICIAL DOCUMENTS & PDFS',
    title: sw
        ? 'Kuchapisha PDF\nkwa mguso mmoja.'
        : 'Instant PDF print\nin one tap.',
    body: sw
        ? 'Tengeneza ripoti rasmi za Shule Altra, taarifa za ada za TZS, vitambulisho, na ratiba tayari kwa kuchapisha au kushiriki kwenye Android.'
        : 'Generate official Shule Altra report cards, TZS fee statements, ID cards, and timetables ready for Android printing or sharing.',
    scene: _SlideScene.documents,
    metrics: sw
        ? ['Ripoti za maendeleo', 'Taarifa za ada', 'Vitambulisho']
        : ['Report cards', 'Fee statements', 'Student IDs'],
  ),
  _OnboardingSlide(
    eyebrow: sw ? 'SEHEMU KWA KILA WADHIFA' : 'ROLE-BASED WORKSPACES',
    title: sw
        ? 'Imeundwa kwa kila\nkazi shuleni.'
        : 'Tailored to every\nschool role.',
    body: sw
        ? 'Kila mfanyakazi anapata zana zilizojengwa kwa meza yake — kutoka Mkuu wa Shule na Mkusanyaji Ada hadi Mlinzi wa Bweni, Mwalimu, Usafiri, na Kanzo.'
        : 'Every staff member gets tools built for their daily desk — from Head Master and Bursar to Hostel Warden, Teacher, Transport, and Canteen.',
    scene: _SlideScene.roles,
    metrics: sw
        ? ['Wadhifa 6', 'AI salama', 'ClickPesa']
        : ['6 staff roles', 'Hardened AI', 'ClickPesa'],
  ),
];

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    required this.onSignIn,
    required this.onQuickDemo,
    this.themeController,
  });

  final VoidCallback onSignIn;
  final VoidCallback onQuickDemo;
  final ThemeController? themeController;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with SingleTickerProviderStateMixin {
  final PageController _controller = PageController();
  late final AnimationController _ambient;
  double _pageOffset = 0.0;
  int _page = 0;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    _ambient = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    );
    if (!_isWidgetTest) {
      _ambient.repeat();
    } else {
      _ambient.value = 0.35;
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final next = _controller.page ?? _page.toDouble();
    if ((next - _pageOffset).abs() > 0.001) {
      setState(() => _pageOffset = next);
    }
  }

  @override
  void dispose() {
    _ambient.dispose();
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page <
        _slidesOf(ShuleLocaleScope.isSwahiliOf(context)).length - 1) {
      HapticFeedback.selectionClick();
      final prefs = MotionPrefs.of(context);
      if (prefs.reduced) {
        _controller.jumpToPage(_page + 1);
      } else {
        _controller.animateToPage(
          _page + 1,
          duration: prefs.base,
          curve: Curves2.enter,
        );
      }
    } else {
      HapticFeedback.lightImpact();
      widget.onSignIn();
    }
  }

  void _cycleTheme() {
    final ctrl = widget.themeController;
    if (ctrl == null) return;
    HapticFeedback.selectionClick();
    final next = switch (ctrl.mode) {
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
      ThemeMode.system => ThemeMode.light,
    };
    ctrl.setMode(next);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final prefs = MotionPrefs.of(context);
    final themeCtrl = widget.themeController;
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final slides = _slidesOf(sw);
    final isLast = _page == slides.length - 1;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: ShuleBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top brand bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.lg,
                      Space.md,
                      Space.lg,
                      Space.xs,
                    ),
                    child: Row(
                      children: [
                        const Hero(
                          tag: 'shule-brand-shield',
                          child: ShuleLogoMark(size: 40),
                        ),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Shule Altra',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.4,
                                      height: 1.1,
                                    ),
                              ),
                              Text(
                                'SCHOOL MANAGEMENT',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: tokens.blueInk,
                                      fontSize: 10,
                                      letterSpacing: 1.1,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        if (themeCtrl != null)
                          ListenableBuilder(
                            listenable: themeCtrl,
                            builder: (context, _) {
                              final icon = switch (themeCtrl.mode) {
                                ThemeMode.system =>
                                  Icons.brightness_auto_rounded,
                                ThemeMode.light => Icons.light_mode_rounded,
                                ThemeMode.dark => Icons.dark_mode_rounded,
                              };
                              return IconButton(
                                tooltip: sw
                                    ? 'Badilisha mwonekano'
                                    : 'Switch appearance',
                                onPressed: _cycleTheme,
                                icon: Icon(
                                  icon,
                                  color: tokens.inkMuted,
                                  size: 22,
                                ),
                              );
                            },
                          ),
                        if (!isLast)
                          TextButton(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              widget.onSignIn();
                            },
                            child: Text(sw ? 'Ruka' : 'Skip'),
                          ),
                      ],
                    ),
                  ),

                  // Swipeable Obsidian + GradientASCII Live Showcase Stage
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: slides.length,
                      onPageChanged: (index) {
                        if (index != _page) {
                          HapticFeedback.selectionClick();
                          setState(() => _page = index);
                        }
                      },
                      itemBuilder: (context, index) {
                        final item = slides[index];
                        final delta = prefs.reduced
                            ? 0.0
                            : (index - _pageOffset).clamp(-1.0, 1.0);
                        return SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(
                            Space.lg,
                            Space.sm,
                            Space.lg,
                            Space.md,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _AnimatedShowcaseStage(
                                scene: item.scene,
                                parallaxDelta: delta,
                                metrics: item.metrics,
                                ambient: _ambient,
                                reducedMotion: prefs.reduced,
                              ),
                              const SizedBox(height: Space.xl),
                              KeyedSubtree(
                                key: ValueKey<int>(
                                  _page == index ? index : -index - 1,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Rise(
                                      delay: Duration.zero,
                                      offsetY: 8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: Space.md,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.blueWash,
                                          borderRadius:
                                              BorderRadius.circular(Corners.chip),
                                          border:
                                              Border.all(color: tokens.border),
                                        ),
                                        child: Text(
                                          item.eyebrow,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: tokens.blueInk,
                                                letterSpacing: 1.0,
                                              ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: Space.md),
                                    Rise(
                                      delay: prefs.delay(1),
                                      offsetY: 12,
                                      child: Text(
                                        item.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .displayLarge
                                            ?.copyWith(
                                              fontSize: 32,
                                              height: 1.08,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(height: Space.md),
                                    Rise(
                                      delay: prefs.delay(2),
                                      offsetY: 12,
                                      child: Text(
                                        item.body,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyLarge
                                            ?.copyWith(
                                              color: tokens.inkMuted,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),

                  // Morphing pill progress + primary CTA
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.lg,
                      Space.xs,
                      Space.lg,
                      Space.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            for (var i = 0; i < slides.length; i++) ...[
                              AnimatedContainer(
                                duration: prefs.fast,
                                curve: Curves2.enter,
                                height: 7,
                                width: i == _page ? 34 : 8,
                                decoration: BoxDecoration(
                                  color: i == _page
                                      ? tokens.primary
                                      : tokens.glassBorder,
                                  borderRadius:
                                      BorderRadius.circular(Corners.pill),
                                ),
                              ),
                              if (i < slides.length - 1)
                                const SizedBox(width: Space.sm),
                            ],
                            const Spacer(),
                            Text(
                              '0${_page + 1} / 0${slides.length}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(
                                    color: tokens.inkMuted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.lg),
                        GradientButton(
                          label: isLast
                              ? (sw
                                  ? 'Ingia kwenye Shule Altra'
                                  : 'Sign in to Shule Altra')
                              : (sw ? 'Endelea' : 'Next'),
                          icon: isLast
                              ? Icons.login_rounded
                              : Icons.arrow_forward_rounded,
                          onPressed: _next,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Immersive Obsidian + GradientASCII animated stage with 3 bespoke interactive
/// UI scenes and smooth swipe parallax.
class _AnimatedShowcaseStage extends StatelessWidget {
  const _AnimatedShowcaseStage({
    required this.scene,
    required this.parallaxDelta,
    required this.metrics,
    required this.ambient,
    required this.reducedMotion,
  });

  final _SlideScene scene;
  final double parallaxDelta;
  final List<String> metrics;
  final Animation<double> ambient;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    const obsidian = Color(0xFF090C15);
    final fgShift = parallaxDelta * 34;

    return Container(
      height: 292,
      decoration: BoxDecoration(
        color: obsidian,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF1E3A8A).withValues(alpha: 0.55),
          width: 1.2,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2E0F172A),
            blurRadius: 24,
            offset: Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Animated GradientASCII horizon backdrop (interactive on touch!)
          const Positioned.fill(
            child: ShuleGradientAscii(
              colors: [
                Color(0xFF1E3FD8),
                Color(0xFF38BDF8),
                Color(0xFFA5D8FF),
                Color(0xFFF6F8FF),
              ],
              characters: ' =+xX0S8#@',
              cellSize: 16,
              density: 0.72,
              grain: 0.08,
            ),
          ),
          // Foreground animated mockup with swipe parallax
          Positioned.fill(
            bottom: 48,
            child: Transform.translate(
              offset: Offset(fgShift, 0),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                child: AnimatedBuilder(
                  animation: ambient,
                  builder: (context, _) {
                    final t = reducedMotion ? 0.35 : ambient.value;
                    final preview = switch (scene) {
                      _SlideScene.command => _CommandHudPreview(t: t),
                      _SlideScene.documents => _PdfScanPreview(t: t),
                      _SlideScene.roles => _RoleMatrixPreview(t: t),
                    };
                    return Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(width: 316, child: preview),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          // Crisp floating bottom metric pills
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < metrics.length; i++) ...[
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC0F172A),
                        borderRadius: BorderRadius.circular(Corners.pill),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Text(
                        metrics[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          color: Color(0xFFF1F5F9),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (i < metrics.length - 1) const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Slide 1: Animated Live Command Deck HUD with sweeping attendance arc & bars.
class _CommandHudPreview extends StatelessWidget {
  const _CommandHudPreview({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    final floatY = math.sin(t * math.pi * 2) * 3.5;
    final pulse = 0.55 + 0.45 * math.sin(t * math.pi * 4);
    final sweep = 0.84 + 0.127 * (0.5 + 0.5 * math.sin(t * math.pi * 2 - 1.2));

    return Transform.translate(
      offset: Offset(0, floatY),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xD90B1120),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4ADE80)
                          .withValues(alpha: pulse.clamp(0.4, 1.0)),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'LIVE COMMAND DECK',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        color: Color(0xFF93C5FD),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                  const Text(
                    'TERM II',
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      color: Color(0xFF94A3B8),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 74,
                    height: 74,
                    child: CustomPaint(
                      painter: _RingGaugePainter(progress: sweep),
                      child: const Center(
                        child: Text(
                          '96.7%',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Daily Attendance',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          '145 / 150 learners checked in',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            color: Color(0xFF94A3B8),
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 28,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (var i = 0; i < 6; i++) ...[
                                Expanded(
                                  child: FractionallySizedBox(
                                    heightFactor: (0.45 +
                                            0.45 *
                                                (0.5 +
                                                    0.5 *
                                                        math.sin(t * math.pi * 2 +
                                                            i * 0.75)))
                                        .clamp(0.25, 1.0),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: i == 5
                                            ? const Color(0xFF38BDF8)
                                            : const Color(0xFF2563EB)
                                                .withValues(alpha: 0.75),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                ),
                                if (i < 5) const SizedBox(width: 4),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  _RingGaugePainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 5;
    final track = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    final arc = Paint()
      ..shader = const SweepGradient(
        colors: [Color(0xFF1D4ED8), Color(0xFF38BDF8), Color(0xFFA5D8FF)],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6;
    canvas.drawCircle(center, radius, track);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.1, 1.0),
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Slide 2: Layered official PDF Report Card with animated scan sweep beam.
class _PdfScanPreview extends StatelessWidget {
  const _PdfScanPreview({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    final floatY = math.cos(t * math.pi * 2) * 3.0;
    final scanPos = 0.5 + 0.5 * math.sin(t * math.pi * 2);

    return Transform.translate(
      offset: Offset(0, floatY),
      child: Center(
        child: SizedBox(
          width: 286,
          height: 186,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Back stacked fee statement sheet
              Positioned(
                right: 6,
                top: 10,
                child: Transform.rotate(
                  angle: 0.055,
                  child: Container(
                    width: 228,
                    height: 158,
                    decoration: BoxDecoration(
                      color: const Color(0xFF172554).withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF60A5FA).withValues(alpha: 0.25),
                      ),
                    ),
                  ),
                ),
              ),
              // Primary official report card sheet
              Container(
                width: 252,
                height: 170,
                decoration: BoxDecoration(
                  color: const Color(0xEB0B1120),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.picture_as_pdf_rounded,
                                color: Color(0xFF38BDF8),
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              const Expanded(
                                child: Text(
                                  'NECTA REPORT CARD',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'PlusJakartaSans',
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0x2E4ADE80),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(0x804ADE80),
                                  ),
                                ),
                                child: const Text(
                                  'DIV I',
                                  style: TextStyle(
                                    fontFamily: 'PlusJakartaSans',
                                    color: Color(0xFF4ADE80),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (final row in const [
                            ('Mathematics', 0.92),
                            ('Physics', 0.86),
                            ('Kiswahili', 0.94),
                          ]) ...[
                            Row(
                              children: [
                                SizedBox(
                                  width: 72,
                                  child: Text(
                                    row.$1,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      color: Color(0xFFCBD5E1),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Container(
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E293B),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                    child: FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: row.$2,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF38BDF8),
                                          borderRadius:
                                              BorderRadius.circular(3),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                          const SizedBox(height: 4),
                          const Row(
                            children: [
                              Icon(
                                Icons.print_rounded,
                                size: 13,
                                color: Color(0xFF93C5FD),
                              ),
                              SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  'Vector PDF · Print & Share Ready',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'PlusJakartaSans',
                                    color: Color(0xFF93C5FD),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Animated print-scan beam gliding vertically
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 12 + scanPos * 136,
                      child: Container(
                        height: 2.5,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF38BDF8).withValues(alpha: 0.0),
                              const Color(0xFFA5D8FF),
                              const Color(0xFF38BDF8).withValues(alpha: 0.0),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF38BDF8)
                                  .withValues(alpha: 0.65),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Slide 3: Cycling 6-Role Command Matrix + live mini 5-tab AI dock preview.
class _RoleMatrixPreview extends StatelessWidget {
  const _RoleMatrixPreview({required this.t});
  final double t;

  static const _roles = [
    (Icons.admin_panel_settings_rounded, 'Admin'),
    (Icons.account_balance_wallet_rounded, 'Bursar'),
    (Icons.menu_book_rounded, 'Teacher'),
    (Icons.bed_rounded, 'Hostel'),
    (Icons.directions_bus_rounded, 'Transport'),
    (Icons.restaurant_rounded, 'Canteen'),
  ];

  @override
  Widget build(BuildContext context) {
    final activeIdx = (t * _roles.length).floor() % _roles.length;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < _roles.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 92,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: i == activeIdx
                          ? const Color(0xFF1D4ED8)
                          : const Color(0xD90B1120),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: i == activeIdx
                            ? const Color(0xFF93C5FD)
                            : Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _roles[i].$1,
                          size: 18,
                          color: i == activeIdx
                              ? Colors.white
                              : const Color(0xFF93C5FD),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _roles[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            color: i == activeIdx
                                ? Colors.white
                                : const Color(0xFFCBD5E1),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // Mini 5-tab pill dock preview highlighting center AI
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xE60B1120),
                borderRadius: BorderRadius.circular(Corners.pill),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.home_rounded, size: 15, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 14),
                  const Icon(Icons.groups_rounded, size: 15, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(Corners.pill),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'AI',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.calendar_today_rounded, size: 14, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 14),
                  const Icon(Icons.tune_rounded, size: 15, color: Color(0xFF94A3B8)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
