/// Full website-parity & role-specific module screens for Shule Altra:
///  * AnalyticsScreen (animated radial rings, 7D/30D/90D/TERM bar chart, class & NECTA bars)
///  * HostelHubView (dedicated Boarding Master / Hostel Warden home tab)
///  * TransportHubView (dedicated Fleet / Transport Coordinator home tab)
///  * CommunicationsScreen (guardian & staff broadcast composer)
///  * CanteenScreen (POS cards & baskets — supports embedded tab or pushed route)
///  * InventoryScreen (18 tracked school assets)
///  * ShuleGuideScreen (instant offline Q&A on live 150-student register)
///  * AuditTrailScreen (chronological audit trail)
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../design/card_art.dart';
import '../design/glass.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../format.dart';
import '../services/device_services.dart';
import '../app/locale_controller.dart';
import 'campus_care.dart';

String formatCompactTzs(double amount) {
  if (amount >= 1000000) {
    return 'TZS ${(amount / 1000000).toStringAsFixed(1)}M';
  }
  if (amount >= 1000) {
    return 'TZS ${(amount / 1000).toStringAsFixed(0)}K';
  }
  return formatTzs(amount);
}

/// English/Kiswahili display switch — stored values stay English.
String _sd(BuildContext context, String en, String sw) =>
    ShuleLocaleScope.isSwahiliOf(context) ? sw : en;

/// Maintenance-priority display word for Kiswahili (stored values stay English).
String _prioritySw(String value) =>
    value == 'Urgent' ? 'haraka' : value == 'Normal' ? 'kawaida' : value;

/* -------------------------------------------------------------------------- */
/*  Reusable Animated Analytics Primitives                                    */
/* -------------------------------------------------------------------------- */

/// Smooth animated radial donut ring (`CustomPainter` + `TweenAnimationBuilder`).
class AnimatedRingMeter extends StatelessWidget {
  const AnimatedRingMeter({
    super.key,
    required this.fraction,
    required this.label,
    required this.caption,
    required this.color,
    this.size = 96,
  });

  final double fraction;
  final String label;
  final String caption;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final prefs = MotionPrefs.of(context);
    final target = fraction.clamp(0.0, 1.0);
    final duration = prefs.reduced ? Duration.zero : const Duration(milliseconds: 780);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: duration,
      curve: Curves2.enter,
      builder: (context, value, _) {
        final pct = (value * 100).toStringAsFixed(1);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: size,
              height: size,
              child: CustomPaint(
                painter: _RingPainter(
                  progress: value,
                  color: color,
                  trackColor: tokens.blueWash,
                ),
                child: Center(
                  child: Text(
                    '$pct%',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: tokens.ink,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: Space.sm),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const stroke = 9.5;
    final radius = (size.shortestSide - stroke) / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    if (progress <= 0) return;
    final sweep = math.pi * 2 * progress;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.trackColor != trackColor;
}

/// Smooth animated horizontal progress bar for class balances, divisions & wings.
class AnimatedStatBar extends StatelessWidget {
  const AnimatedStatBar({
    super.key,
    required this.fraction,
    required this.color,
    this.height = 10,
    this.delayMs = 0,
  });

  final double fraction;
  final Color color;
  final double height;
  final int delayMs;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final prefs = MotionPrefs.of(context);
    final target = fraction.clamp(0.0, 1.0);
    final duration = prefs.reduced
        ? Duration.zero
        : Duration(milliseconds: 560 + delayMs.clamp(0, 280));

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: duration,
      curve: Curves2.enter,
      builder: (context, value, _) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(Corners.pill),
          child: Container(
            height: height,
            color: tokens.blueWash,
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: value,
              child: Container(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(Corners.pill),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Interactive animated Fee Collections Trend chart (`7D / 30D / 90D / TERM`).
class AnimatedFeeTrendCard extends StatefulWidget {
  const AnimatedFeeTrendCard({super.key, required this.workspace});

  final SchoolWorkspace workspace;

  @override
  State<AnimatedFeeTrendCard> createState() => _AnimatedFeeTrendCardState();
}

class _AnimatedFeeTrendCardState extends State<AnimatedFeeTrendCard> {
  String _range = '30D';

  static const _ranges = <String>['7D', '30D', '90D', 'TERM'];

  List<({String label, double value})> _seriesFor(String range) {
    final base = widget.workspace.totalCollectedFees / 1000000.0;
    return switch (range) {
      '7D' => [
          (label: 'Mon', value: 1.4),
          (label: 'Tue', value: 2.1),
          (label: 'Wed', value: 1.8),
          (label: 'Thu', value: 2.9),
          (label: 'Fri', value: 3.4),
          (label: 'Sat', value: 1.1),
          (label: 'Sun', value: 0.9),
        ],
      '30D' => [
          (label: 'W1', value: (base * 0.14).clamp(2.5, 18.0)),
          (label: 'W2', value: (base * 0.22).clamp(4.0, 22.0)),
          (label: 'W3', value: (base * 0.19).clamp(3.2, 20.0)),
          (label: 'W4', value: (base * 0.27).clamp(5.0, 26.0)),
          (label: 'Now', value: (base * 0.18).clamp(3.0, 19.0)),
        ],
      '90D' => [
          (label: 'Sep', value: (base * 0.24).clamp(6.0, 24.0)),
          (label: 'Oct', value: (base * 0.36).clamp(9.0, 32.0)),
          (label: 'Nov', value: (base * 0.40).clamp(10.0, 36.0)),
        ],
      _ => [
          (label: 'F1', value: (base * 0.21).clamp(5.0, 25.0)),
          (label: 'F2', value: (base * 0.23).clamp(5.5, 25.0)),
          (label: 'F3', value: (base * 0.28).clamp(7.0, 30.0)),
          (label: 'F4', value: (base * 0.28).clamp(7.0, 30.0)),
        ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final prefs = MotionPrefs.of(context);
    final series = _seriesFor(_range);
    final maxVal = series.fold<double>(0.1, (m, e) => e.value > m ? e.value : m);
    final totalPeriod = series.fold<double>(0, (s, e) => s + e.value);
    final duration = prefs.reduced ? Duration.zero : const Duration(milliseconds: 520);

    return ShuleGlassCard(
      glowCorner: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_sd(context, 'Fee collections trend', 'Mwenendo wa ukusanyaji ada'), style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      _sd(context, 'TZS ${totalPeriod.toStringAsFixed(1)}M in $_range window', 'TZS ${totalPeriod.toStringAsFixed(1)}M katika dirisha la $_range'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: _range,
                background: tokens.blueWash,
                foreground: tokens.blueInk,
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.xs,
            runSpacing: Space.xs,
            children: [
              for (final r in _ranges)
                ChoicePill(
                  label: r,
                  selected: _range == r,
                  onSelected: () => setState(() => _range = r),
                ),
            ],
          ),
          const SizedBox(height: Space.lg),
          SizedBox(
            height: 156,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < series.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey<String>('$_range-$i'),
                        tween: Tween<double>(begin: 0.08, end: (series[i].value / maxVal).clamp(0.12, 1.0)),
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        builder: (context, factor, _) {
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                '${series[i].value.toStringAsFixed(1)}M',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: tokens.blueInk,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                height: 102 * factor,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [tokens.primary, tokens.accent],
                                  ),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(10),
                                    bottom: Radius.circular(4),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                series[i].label,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/*  1. Analytics (`/dashboard/analytics`) — Embedded or Pushed                */
/* -------------------------------------------------------------------------- */

class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({
    super.key,
    required this.workspace,
    this.embedded = false,
  });

  final SchoolWorkspace workspace;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final body = ListenableBuilder(
      listenable: workspace,
      builder: (context, _) {
        final role = workspace.activeStaff.role;
        final total = workspace.learners.length;

        return ListView(
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            embedded ? Space.dockClearance : Space.xl,
          ),
          children: [
            if (embedded) ...[
              BrandBar(
                subtitle: _sd(context, '${workspace.identity.name.toUpperCase()} · ANALYTICS', '${workspace.identity.name.toUpperCase()} · UCHAMBUZI'),
                trailing: StatusPill(
                  label: workspace.activeStaff.label,
                  background: tokens.blueWash,
                  foreground: tokens.blueInk,
                ),
              ),
              const SizedBox(height: Space.lg),
            ],
            if (role == 'TEACHER') ..._buildTeacherAnalytics(context, tokens, total)
            else if (role == 'HOSTEL') ..._buildHostelAnalytics(context, tokens)
            else if (role == 'TRANSPORT') ..._buildTransportAnalytics(context, tokens)
            else if (role == 'CANTEEN') ..._buildFoodAnalytics(context, tokens)
            else ..._buildFinanceAndExecutiveAnalytics(context, tokens, total),
          ],
        );
      },
    );

    if (embedded) return body;
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(_sd(context, '${workspace.activeStaff.label} Analytics', '${workspace.activeStaff.label} Uchambuzi'))),
      body: ShuleBackdrop(child: body),
    );
  }

  List<Widget> _buildTeacherAnalytics(
    BuildContext context,
    ShuleTokens tokens,
    int total,
  ) {
    final form4Learners =
        workspace.learners.where((l) => l.className == 'Form 4').toList();
    final f4Divs = workspace.divisionCountsFor('Form 4');
    final f4Pass = form4Learners.isEmpty
        ? 0.0
        : (form4Learners.length - (f4Divs['0'] ?? 0)) / form4Learners.length;
    final subjects = workspace.subjectPerformanceFor('Form 4');

    return [
      ShuleArtSurface(
        motif: CardArtMotif.ribbon,
        child: ShuleGlassCard(
          glowCorner: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill(label: _sd(context, 'ACADEMIC ANALYTICS · TEACHER SCOPE', 'UCHAMBUZI WA KIELIMU · MWFALIMI'), uppercase: true),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: f4Pass,
                      label: _sd(context, 'Form 4 Pass', 'Kupita Kidato 4'),
                      caption: 'GPA ${workspace.classGpaFor('Form 4').toStringAsFixed(2)}',
                      color: tokens.primary,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: workspace.attendanceRate / 100.0,
                      label: _sd(context, 'Presence', 'Upo'),
                      caption: _sd(context, '${workspace.absentCount} absent today', '${workspace.absentCount} hayupo leo'),
                      color: tokens.success,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: Space.lg),
      SectionHead(title: _sd(context, 'Class NECTA GPA (Form 1–4)', 'GPA ya NECTA ya Darasa (Kidato 1–4)'), trailing: _sd(context, 'Lower is stronger', 'Chini ni bora zaidi')),
      const SizedBox(height: Space.sm),
      ShuleGlassCard(
        child: Column(
          children: [
            for (final cls in const ['Form 4', 'Form 3', 'Form 2', 'Form 1']) ...[
              Builder(builder: (ctx) {
                final gpa = workspace.classGpaFor(cls);
                final strength = ((5.0 - gpa) / 4.0).clamp(0.08, 1.0);
                return Padding(
                  padding: const EdgeInsets.only(bottom: Space.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(cls, style: Theme.of(ctx).textTheme.titleSmall)),
                          Text(
                            'GPA ${gpa.toStringAsFixed(4)}',
                            style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                                  color: tokens.blueInk,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      AnimatedStatBar(fraction: strength, color: tokens.primary),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
      if (subjects.isNotEmpty) ...[
        const SizedBox(height: Space.lg),
        SectionHead(title: _sd(context, 'Form 4 Subject Means', 'Wastani wa Masomo ya Kidato 4'), trailing: _sd(context, '${subjects.length} subjects', '${subjects.length} masomo')),
        const SizedBox(height: Space.sm),
        ShuleGlassCard(
          child: Column(
            children: [
              for (final s in subjects.take(8)) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(s.subject, style: Theme.of(context).textTheme.bodyMedium)),
                          Text(
                            '${s.average.toStringAsFixed(1)}% (${s.grade})',
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: tokens.blueInk,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      AnimatedStatBar(fraction: s.average / 100.0, color: tokens.primary, height: 8),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
      const SizedBox(height: Space.lg),
      SectionHead(title: _sd(context, 'School NECTA Divisions', 'Madara ya NECTA ya Shule'), trailing: _sd(context, '$total learners', '$total wanafunzi')),
      const SizedBox(height: Space.sm),
      _buildNectaDivisionsCard(context, tokens),
    ];
  }

  List<Widget> _buildHostelAnalytics(BuildContext context, ShuleTokens tokens) {
    final boarders = workspace.learners.where((l) => l.type == 'Boarder').toList();
    final present = boarders.where((l) => workspace.attendanceFor(l.id) != 'Absent').length;
    final totalBeds = workspace.hostels.fold<int>(0, (s, h) => s + h.capacity);
    final occ = totalBeds == 0 ? 0.0 : boarders.length / totalBeds;
    final pres = boarders.isEmpty ? 0.0 : present / boarders.length;

    return [
      ShuleArtSurface(
        motif: CardArtMotif.orbits,
        child: ShuleGlassCard(
          glowCorner: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill(label: _sd(context, 'BOARDING ANALYTICS · HOSTEL SCOPE', 'UCHAMBUZI WA BWENI · MONGOJA'), uppercase: true),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: occ,
                      label: _sd(context, 'Bed Occupancy', 'Ujazo wa Vitanda'),
                      caption: _sd(context, '${boarders.length}/$totalBeds beds', '${boarders.length}/$totalBeds vitanda'),
                      color: tokens.primary,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: pres,
                      label: _sd(context, 'Boarder Roll Call', 'Hudhuria ya Wabweni'),
                      caption: _sd(context, '${boarders.length - present} absent', '${boarders.length - present} hayupo'),
                      color: tokens.success,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: Space.lg),
      SectionHead(title: _sd(context, 'Wing Utilization', 'Matumizi ya Mabweni'), trailing: _sd(context, '${workspace.hostels.length} wings', '${workspace.hostels.length} mabweni')),
      const SizedBox(height: Space.sm),
      ShuleGlassCard(
        child: Column(
          children: [
            for (final h in workspace.hostels) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(h.name, style: Theme.of(context).textTheme.titleSmall)),
                        Text(
                          '${workspace.hostelOccupancy(h.name)}/${h.capacity}',
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                color: tokens.blueInk,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    AnimatedStatBar(
                      fraction: h.capacity == 0 ? 0 : workspace.hostelOccupancy(h.name) / h.capacity,
                      color: tokens.primary,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildTransportAnalytics(BuildContext context, ShuleTokens tokens) {
    final riders = workspace.learners.where((l) => l.type != 'Boarder').toList();
    final boarded = riders.where((l) => workspace.busBoardingFor(l.id) == 'Boarded').length;
    final activeRoutes = workspace.routes.where((r) => r.status == 'Active').length;
    final boardedFrac = riders.isEmpty ? 0.0 : boarded / riders.length;
    final routeFrac = workspace.routes.isEmpty ? 0.0 : activeRoutes / workspace.routes.length;

    return [
      ShuleArtSurface(
        motif: CardArtMotif.bars,
        child: ShuleGlassCard(
          glowCorner: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill(label: _sd(context, 'FLEET ANALYTICS · TRANSPORT SCOPE', 'UCHAMBUZI WA USAFIRISHAJI · MENDA'), uppercase: true),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: boardedFrac,
                      label: _sd(context, 'Riders Boarded', 'Wabebwa Waliopanda'),
                      caption: _sd(context, '$boarded of ${riders.length}', '$boarded kati ya ${riders.length}'),
                      color: tokens.primary,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: routeFrac,
                      label: _sd(context, 'Active Corridors', 'Njia Zinazotumika'),
                      caption: _sd(context, '$activeRoutes of ${workspace.routes.length}', '$activeRoutes kati ya ${workspace.routes.length}'),
                      color: tokens.success,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: Space.lg),
      SectionHead(title: _sd(context, 'Corridor Load', 'Mzigo wa Njia'), trailing: _sd(context, '${workspace.routes.length} buses', '${workspace.routes.length} mabasi')),
      const SizedBox(height: Space.sm),
      ShuleGlassCard(
        child: Column(
          children: [
            for (final r in workspace.routes) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(r.name, style: Theme.of(context).textTheme.titleSmall)),
                        Text(
                          _sd(context, '${workspace.routeRiders(r.name)} riders · ${workspace.routeTripStatusFor(r.name)}', '${workspace.routeRiders(r.name)} wabebwa · ${workspace.routeTripStatusFor(r.name)}'),
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: tokens.blueInk,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    AnimatedStatBar(
                      fraction: (workspace.routeRiders(r.name) / 24.0).clamp(0.0, 1.0),
                      color: tokens.primary,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildFoodAnalytics(BuildContext context, ShuleTokens tokens) {
    final stock = workspace.foodStock;
    final healthyCount = stock.where((s) => !s.isLowStock).length;
    final healthFrac = stock.isEmpty ? 1.0 : healthyCount / stock.length;
    final mealCoverage = workspace.mealLogs.isEmpty
        ? 0.95
        : (workspace.mealLogs.first.servedCount /
                math.max(1, workspace.mealLogs.first.expectedCount))
            .clamp(0.0, 1.0);

    return [
      ShuleArtSurface(
        motif: CardArtMotif.ribbon,
        child: ShuleGlassCard(
          glowCorner: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill(label: _sd(context, 'FOOD & KITCHEN ANALYTICS', 'UCHAMBUZI WA CHAKULA JIKONI'), uppercase: true),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: healthFrac,
                      label: _sd(context, 'Store Health', 'Hali ya Hifadhi'),
                      caption: _sd(context, '${workspace.lowFoodStockCount} low stock', '${workspace.lowFoodStockCount} chini ya kiwango'),
                      color: workspace.lowFoodStockCount > 0 ? tokens.warning : tokens.success,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: mealCoverage,
                      label: _sd(context, 'Meal Coverage', 'Ufikikaji wa Milio'),
                      caption: _sd(context, '${workspace.mealLogs.length} meals logged', '${workspace.mealLogs.length} milio imeandikwa'),
                      color: tokens.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              FactRow(
                label: _sd(context, 'Supplier deliveries total', 'Jumla ya mizigo ya wasambazaji'),
                value: formatTzs(workspace.totalFoodSpendTzs),
              ),
              FactRow(
                label: _sd(context, 'Pending supplier invoices', 'Ankara za wasambazaji zinazosubiri'),
                value: formatTzs(workspace.pendingFoodInvoicesTzs),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: Space.lg),
      SectionHead(title: _sd(context, 'Dry Store & Fuel Levels', 'Hifadhi Kavu na Viwango vya Mafuta'), trailing: _sd(context, '${stock.length} staples', '${stock.length} mahitaji')),
      const SizedBox(height: Space.sm),
      ShuleGlassCard(
        child: Column(
          children: [
            for (final item in stock) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          '${item.quantity.toStringAsFixed(0)} ${item.unit}',
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                color: item.isLowStock ? tokens.danger : tokens.blueInk,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    AnimatedStatBar(
                      fraction: (item.quantity / (item.reorderThreshold * 3)).clamp(0.08, 1.0),
                      color: item.isLowStock ? tokens.danger : tokens.primary,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildFinanceAndExecutiveAnalytics(
    BuildContext context,
    ShuleTokens tokens,
    int total,
  ) {
    final byClass = workspace.outstandingByClass;
    final maxClass = byClass.values.fold<double>(1, (m, v) => v > m ? v : m);

    return [
      ShuleArtSurface(
        motif: CardArtMotif.ribbon,
        child: ShuleGlassCard(
          glowCorner: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill(
                label: workspace.activeStaff.role == 'BURSAR'
                    ? _sd(context, 'FINANCE PULSE · BURSAR SCOPE', 'PULSI YA FEDHA · MHASIBU')
                    : _sd(context, 'LIVE EXECUTIVE PULSE · ${workspace.identity.shortName.toUpperCase()}', 'PULSI YA UTENDAJI · ${workspace.identity.shortName.toUpperCase()}'),
                uppercase: true,
              ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: workspace.feeCollectionRate / 100.0,
                      label: _sd(context, 'Fee Collection', 'Ukusanyaji Ada'),
                      caption: formatCompactTzs(workspace.totalCollectedFees),
                      color: tokens.primary,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: workspace.attendanceRate / 100.0,
                      label: _sd(context, 'Presence', 'Upo'),
                      caption: _sd(context, '${workspace.absentCount} absent today', '${workspace.absentCount} hayupo leo'),
                      color: tokens.success,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: Space.lg),
      AnimatedFeeTrendCard(workspace: workspace),
      const SizedBox(height: Space.lg),
      SectionHead(title: _sd(context, 'Outstanding by class', 'Deni kwa darasa'), trailing: _sd(context, 'Animated', 'Inahamishika')),
      const SizedBox(height: Space.sm),
      ShuleGlassCard(
        child: Column(
          children: [
            for (var i = 0; i < byClass.entries.length; i++) ...[
              Builder(
                builder: (context) {
                  final entry = byClass.entries.elementAt(i);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.key,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            const SizedBox(width: Space.sm),
                            Text(
                              formatTzs(entry.value),
                              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: tokens.blueInk,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        AnimatedStatBar(
                          fraction: entry.value / maxClass,
                          color: tokens.primary,
                          delayMs: i * 65,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: Space.lg),
      SectionHead(title: _sd(context, 'Food & Supplier Spend', 'Matumizi ya Chakula na Wasambazaji'), trailing: _sd(context, 'Kitchen ledger', 'Daftari la Jiko')),
      const SizedBox(height: Space.sm),
      ShuleGlassCard(
        child: Column(
          children: [
            FactRow(
              label: _sd(context, 'Food & fuel deliveries', 'Mizigo ya chakula na mafuta'),
              value: formatTzs(workspace.totalFoodSpendTzs),
            ),
            FactRow(
              label: _sd(context, 'Pending supplier invoices', 'Ankara za wasambazaji zinazosubiri'),
              value: formatTzs(workspace.pendingFoodInvoicesTzs),
            ),
            FactRow(
              label: _sd(context, 'Low kitchen stock alerts', 'Tahadhari za hifadhi ndogo jikoni'),
              value: _sd(context, '${workspace.lowFoodStockCount} items', '${workspace.lowFoodStockCount} bidhaa'),
            ),
          ],
        ),
      ),
      if (workspace.access.canViewAcademics) ...[
        const SizedBox(height: Space.lg),
        SectionHead(title: _sd(context, 'NECTA CSEE divisions', 'Madara ya NECTA CSEE'), trailing: _sd(context, '$total learners', '$total wanafunzi')),
        const SizedBox(height: Space.sm),
        _buildNectaDivisionsCard(context, tokens),
      ],
    ];
  }

  Widget _buildNectaDivisionsCard(BuildContext context, ShuleTokens tokens) {
    final divCounts = <String, int>{
      'Division I': 0,
      'Division II': 0,
      'Division III': 0,
      'Division IV': 0,
      'Division 0': 0,
    };
    for (final l in workspace.learners) {
      final div = workspace.resultFor(l.id).division;
      if (divCounts.containsKey(div)) {
        divCounts[div] = divCounts[div]! + 1;
      }
    }
    final maxDiv = divCounts.values.fold<int>(1, (m, v) => v > m ? v : m);

    return ShuleGlassCard(
      child: Column(
        children: [
          for (var i = 0; i < divCounts.entries.length; i++) ...[
            Builder(
              builder: (context) {
                final entry = divCounts.entries.elementAt(i);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _sd(context, entry.key, {'Division I': 'Daraja I', 'Division II': 'Daraja II', 'Division III': 'Daraja III', 'Division IV': 'Daraja IV', 'Division 0': 'Daraja 0'}[entry.key] ?? entry.key),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          Text(
                            '${entry.value} wanafunzi',
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: tokens.blueInk,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      AnimatedStatBar(
                        fraction: entry.value / maxDiv,
                        color: i == 0
                            ? tokens.success
                            : i <= 2
                                ? tokens.primary
                                : tokens.warning,
                        height: 8,
                        delayMs: i * 50,
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/*  2. Dedicated Hostel Warden Hub (Role-Based Tab 0 for `HOSTEL`)            */
/* -------------------------------------------------------------------------- */

/// Reusable Hostel Wing management sheet: inspect all boarders housed in
/// [wing], view Room/Bed & Evening Prep status, and transfer any boarder to
/// another wing or room with 1 tap.
void showHostelWingSheet({
  required BuildContext context,
  required SchoolWorkspace workspace,
  required HostelWing wing,
}) {
  final tokens = ShuleTokens.of(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      var query = '';
      return StatefulBuilder(
        builder: (ctx, setSheetState) => ListenableBuilder(
          listenable: workspace,
          builder: (ctx, _) {
            final boarders = workspace.boardersInWing(wing.name).where((l) {
              if (query.isEmpty) return true;
              final q = query.toLowerCase();
              return l.name.toLowerCase().contains(q) || l.id.toLowerCase().contains(q);
            }).toList();

            return Container(
              height: MediaQuery.sizeOf(ctx).height * 0.84,
              decoration: BoxDecoration(
                color: tokens.canvas,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
                border: Border.all(color: tokens.border),
              ),
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.lg),
              child: Column(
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
                            Text(wing.name, style: Theme.of(ctx).textTheme.headlineSmall),
                            Text(
                              '${wing.type} · ${wing.block} · Warden: ${wing.warden} · ${boarders.length}/${wing.capacity} beds',
                              style: Theme.of(ctx).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: _sd(ctx, 'Close', 'Funga'),
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    onChanged: (v) => setSheetState(() => query = v.trim()),
                    decoration: InputDecoration(
                      hintText: _sd(ctx, 'Search boarder in this wing…', 'Tafuta mwenyeji katika bweni hili…'),
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Expanded(
                    child: boarders.isEmpty
                        ? Center(
                            child: Text(
                              _sd(ctx, 'No boarders currently assigned to ${wing.name}.', 'Hakuna wabweni waliopewa ${wing.name} sasa.'),
                              style: Theme.of(ctx).textTheme.bodyMedium,
                            ),
                          )
                        : ListView.separated(
                            itemCount: boarders.length,
                            separatorBuilder: (_, __) => const SizedBox(height: Space.xs),
                            itemBuilder: (_, idx) {
                              final b = boarders[idx];
                              final room = workspace.boarderRoomFor(b.id);
                              final eve = workspace.attendanceFor(b.id, session: 'Evening Prep');
                              return ShuleGlassCard(
                                padding: const EdgeInsets.all(Space.md),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            b.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(ctx).textTheme.titleSmall,
                                          ),
                                          Text(
                                            _sd(ctx, '${b.className} ${b.stream} · $room · Prep: $eve', '${b.className} ${b.stream} · $room · Matayarisho: $eve'),
                                            style: Theme.of(ctx).textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: Space.xs),
                                    OutlinedButton(
                                      onPressed: () => _openTransferBoarderSheet(
                                        context: ctx,
                                        workspace: workspace,
                                        learner: b,
                                        currentWing: wing.name,
                                      ),
                                      child: Text(_sd(ctx, 'Transfer', 'Hamisha')),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

void _openTransferBoarderSheet({
  required BuildContext context,
  required SchoolWorkspace workspace,
  required Learner learner,
  required String currentWing,
}) {
  final tokens = ShuleTokens.of(context);
  final wings = workspace.hostels.map((h) => h.name).toList();
  var targetWing = wings.contains(currentWing) ? currentWing : (wings.isNotEmpty ? wings.first : currentWing);
  final roomCtrl = TextEditingController(text: workspace.boarderRoomFor(learner.id));

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
          border: Border.all(color: tokens.border),
        ),
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.md,
          Space.lg,
          MediaQuery.viewInsetsOf(ctx).bottom + Space.xl,
        ),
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
              Text(_sd(ctx, 'Transfer Boarder / Room', 'Hamisha Mwenyeji / Chumba'), style: Theme.of(ctx).textTheme.headlineSmall),
              Text(
                _sd(ctx, '${learner.name} (${learner.className} ${learner.stream}) · Currently in $currentWing', '${learner.name} (${learner.className} ${learner.stream}) · Sasa yuko $currentWing'),
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              Text(_sd(ctx, 'Target Hostel Wing', 'Bweni Lengwa'), style: Theme.of(ctx).textTheme.labelMedium),
              const SizedBox(height: Space.xs),
              Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  for (final wName in wings)
                    ChoicePill(
                      label: wName,
                      compact: true,
                      selected: targetWing == wName,
                      onSelected: () => setModalState(() => targetWing = wName),
                    ),
                ],
              ),
              const SizedBox(height: Space.md),
              TextField(
                controller: roomCtrl,
                decoration: InputDecoration(
                  labelText: _sd(ctx, 'Room & Bed Number', 'Chumba na Namba ya Kitanda'),
                  hintText: _sd(ctx, 'e.g. Room 08 · Bed 2', 'k.m. Chumba 08 · Kitanda 2'),
                ),
              ),
              const SizedBox(height: Space.md),
              GradientButton(
                label: _sd(ctx, 'Confirm Hostel Transfer', 'Thibitisha Uhamishaji wa Bweni'),
                icon: Icons.swap_horiz_rounded,
                onPressed: () {
                  workspace.transferBoarderHostel(
                    learnerId: learner.id,
                    targetHostel: targetWing,
                    roomNumber: roomCtrl.text,
                  );
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _sd(ctx, 'Transferred ${learner.name} to $targetWing (${roomCtrl.text.trim()}).', 'Amehamishwa ${learner.name} kwenda $targetWing (${roomCtrl.text.trim()}).'),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class HostelHubView extends StatelessWidget {
  const HostelHubView({
    super.key,
    required this.workspace,
    required this.onOpenBoarders,
    required this.onOpenRollCall,
  });

  final SchoolWorkspace workspace;
  final VoidCallback onOpenBoarders;
  final VoidCallback onOpenRollCall;

  void _openDormInspectionSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final wings = workspace.hostels.map((h) => h.name).toList();
    var selectedWing = wings.isNotEmpty ? wings.first : 'Kilimanjaro Wing';
    var cleanliness = 'Excellent';
    final noteCtrl = TextEditingController();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
            border: Border.all(color: tokens.border),
          ),
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            MediaQuery.viewInsetsOf(ctx).bottom + Space.xl,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(_sd(ctx, 'Log Dormitory Inspection', 'Rekodi Ukaguzi wa Chumba'), style: Theme.of(ctx).textTheme.headlineSmall),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final wName in wings)
                      ChoicePill(
                        label: wName,
                        compact: true,
                        selected: selectedWing == wName,
                        onSelected: () => setModalState(() => selectedWing = wName),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  children: [
                    for (final score in const ['Excellent', 'Satisfactory', 'Needs Attention'])
                      ChoicePill(
                        label: _sd(ctx, score, {'Excellent': 'Vizuri sana', 'Satisfactory': 'Vizuri', 'Needs Attention': 'Inahitaji Kuzingatia'}[score] ?? score),
                        compact: true,
                        selected: cleanliness == score,
                        onSelected: () => setModalState(() => cleanliness = score),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: _sd(ctx, 'Inspection notes (beds, hygiene, lights-out)', 'Maelezo ya ukaguzi (vitanda, usafi, kuzima taa)'),
                  ),
                ),
                const SizedBox(height: Space.md),
                FilledButton.icon(
                  onPressed: () {
                    if (noteCtrl.text.trim().isEmpty) return;
                    workspace.recordDormInspection(
                      wingName: selectedWing,
                      cleanliness: cleanliness,
                      note: noteCtrl.text,
                    );
                    Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.fact_check_rounded, size: 18),
                  label: Text(_sd(ctx, 'Save Dorm Inspection', 'Hifadhi Ukaguzi wa Chumba')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return ListenableBuilder(
      listenable: workspace,
      builder: (context, _) {
        final staff = workspace.activeStaff;
        final hostelList = workspace.hostels;
        final boarders = workspace.learners.where((l) => l.type == 'Boarder').toList();
        final presentBoarders = boarders
            .where((l) => workspace.attendanceFor(l.id, session: 'Evening Prep') != 'Absent')
            .length;
        final totalCapacity =
            hostelList.fold<int>(0, (sum, h) => sum + h.capacity);
        final occupancyPct =
            totalCapacity == 0 ? 0.0 : (boarders.length / totalCapacity) * 100.0;

        return ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.dockClearance),
          children: [
            BrandBar(
              subtitle: _sd(context, '${workspace.identity.name.toUpperCase()} · BOARDING', '${workspace.identity.name.toUpperCase()} · BWENI'),
              trailing: StatusPill(
                label: staff.label,
                background: tokens.blueWash,
                foreground: tokens.blueInk,
              ),
            ),
            const SizedBox(height: Space.lg),
            BrandPanel(
              eyebrow: _sd(context, 'HOSTEL COMMAND · ${SchoolProfile.termLabel.toUpperCase()}', 'AMRI YA BWENI · ${SchoolProfile.termLabel.toUpperCase()}'),
              title: _sd(context, 'Boarding Wings & Occupancy', 'Mabweni na Ujazo'),
              body:
                  _sd(context, '${boarders.length} boarders across ${hostelList.length} wings (${occupancyPct.toStringAsFixed(0)}% capacity). Tap any wing below to manage rooms & transfer boarders.', '${boarders.length} wabweni katika mabweni ${hostelList.length} (${occupancyPct.toStringAsFixed(0)}% ujazo). Gusa bweni lolote hapa chini kusimamia vyumba na kuhamisha wabweni.'),
              actionLabel: _sd(context, 'View ${boarders.length} Boarders', 'Ona wabweni ${boarders.length}'),
              onAction: onOpenBoarders,
            ),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.xs,
              runSpacing: Space.xs,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CampusCareScreen(workspace: workspace),
                    ),
                  ),
                  icon: const Icon(Icons.local_hospital_outlined, size: 18),
                  label: Text(
                    _sd(context, 'Sick Bay (${workspace.activeSickBayCount}) & Gate (${workspace.activeGateOutCount})', 'Chumba cha Wagonjwa (${workspace.activeSickBayCount}) & Lango (${workspace.activeGateOutCount})'),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openDormInspectionSheet(context),
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: Text(_sd(context, 'Log Dorm Inspection', 'Rekodi Ukaguzi wa Chumba')),
                ),
              ],
            ),
            const SizedBox(height: Space.lg),
            Row(
              children: [
                Expanded(
                  child: ShuleGlassCard(
                    padding: const EdgeInsets.all(Space.md),
                    onTap: onOpenBoarders,
                    child: MetricBlock(
                      value: '${boarders.length}',
                      label: _sd(context, 'Boarders', 'Wabweni'),
                      caption: _sd(context, '$totalCapacity beds', '$totalCapacity vitanda'),
                    ),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: ShuleGlassCard(
                    padding: const EdgeInsets.all(Space.md),
                    onTap: onOpenRollCall,
                    child: MetricBlock(
                      value: '$presentBoarders',
                      label: _sd(context, 'Evening Prep', 'Matayarisho ya Jioni'),
                      caption: _sd(context, '${boarders.length - presentBoarders} absent', '${boarders.length - presentBoarders} hayupo'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.lg),
            Row(
              children: [
                Expanded(
                  child: SectionHead(
                    title: _sd(context, '${hostelList.length} Hostel wings', '${hostelList.length} mabweni'),
                    trailing: _sd(context, 'Tap to manage & transfer', 'Gusa kusimamia na kuhamisha'),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showShulePdfActionSheet(
                    context: context,
                    title: _sd(context, 'Boarding Hostels Register', 'Sajili ya Mabweni'),
                    subtitle: _sd(context, '${boarders.length} boarders across ${hostelList.length} wings', '${boarders.length} wabweni katika mabweni ${hostelList.length}'),
                    onShare: () => ShulePdfService.shareDocument(
                      name: 'ShuleAltra_Boarding_Register.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: 'Boarding Hostels Register',
                        learners: boarders,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: false,
                      ),
                    ),
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Boarding_Register.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: 'Boarding Hostels Register',
                        learners: boarders,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: false,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: Text(_sd(context, 'Share / Print', 'Shiriki / Chapisha')),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            for (var i = 0; i < hostelList.length; i++) ...[
              Builder(
                builder: (context) {
                  final wing = hostelList[i];
                  final occupied = workspace.hostelOccupancy(wing.name);
                  final ratio = wing.capacity == 0 ? 0.0 : occupied / wing.capacity;
                  return ShuleGlassCard(
                    padding: const EdgeInsets.all(Space.md),
                    onTap: () => showHostelWingSheet(
                      context: context,
                      workspace: workspace,
                      wing: wing,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const ShuleGlyph(icon: Icons.bed_rounded, size: 40),
                            const SizedBox(width: Space.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(wing.name, style: Theme.of(context).textTheme.titleSmall),
                                  Text(
                                    _sd(context, '${wing.type} · ${wing.block} · ${wing.rooms} rooms · ${wing.warden}', '${wing.type} · ${wing.block} · ${wing.rooms} vyumba · ${wing.warden}'),
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: '$occupied/${wing.capacity}',
                              background: tokens.blueWash,
                              foreground: tokens.blueInk,
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.sm),
                        AnimatedStatBar(
                          fraction: ratio,
                          color: tokens.primary,
                          height: 8,
                          delayMs: i * 60,
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: Space.sm),
            ],
            if (workspace.dormInspections.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              SectionHead(
                title: _sd(context, 'Recent Dorm Inspections', 'Ukaguzi wa Hivi Karibuni wa Vyumba'),
                trailing: _sd(context, '${workspace.dormInspections.length} logs', '${workspace.dormInspections.length} kumbukumbu'),
              ),
              const SizedBox(height: Space.sm),
              for (final insp in workspace.dormInspections.take(4)) ...[
                ShuleGlassCard(
                  padding: const EdgeInsets.all(Space.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(insp.wingName, style: Theme.of(context).textTheme.titleSmall),
                          ),
                          StatusPill(
                            label: _sd(context, insp.cleanliness, {'Excellent': 'Vizuri sana', 'Satisfactory': 'Vizuri', 'Needs Attention': 'Inahitaji Kuzingatia'}[insp.cleanliness] ?? insp.cleanliness),
                            background: (insp.cleanliness == 'Needs Attention'
                                    ? tokens.warning
                                    : tokens.success)
                                .withValues(alpha: 0.14),
                            foreground: insp.cleanliness == 'Needs Attention'
                                ? tokens.warning
                                : tokens.success,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(insp.note, style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 2),
                      Text(
                        '${insp.inspector} · ${insp.timeLabel}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.xs),
              ],
            ],
          ],
        );
      },
    );
  }
}

/* -------------------------------------------------------------------------- */
/*  3. Dedicated Transport Fleet Hub (Role-Based Tab 0 for `TRANSPORT`)       */
/* -------------------------------------------------------------------------- */

class TransportHubView extends StatelessWidget {
  const TransportHubView({
    super.key,
    required this.workspace,
    required this.onOpenRiders,
  });

  final SchoolWorkspace workspace;
  final VoidCallback onOpenRiders;

  void _openRouteChecklist(BuildContext context, TransportRoute route) {
    final tokens = ShuleTokens.of(context);
    final routeRiders = workspace.learners
        .where((l) => l.type != 'Boarder' && workspace.extraFor(l.id).route == route.name)
        .toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ListenableBuilder(
        listenable: workspace,
        builder: (ctx, _) => Container(
          height: MediaQuery.sizeOf(ctx).height * 0.78,
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
            border: Border.all(color: tokens.border),
          ),
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.lg),
          child: Column(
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
              Text(route.name, style: Theme.of(ctx).textTheme.headlineSmall),
              Text(
                _sd(ctx, '${route.vehicle} · Driver: ${route.driver} (${route.phone}) · Departs ${route.departureTime}', '${route.vehicle} · Dereva: ${route.driver} (${route.phone}) · Inaondoka ${route.departureTime}'),
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.sm),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final st in const [
                      'At School',
                      'Morning Pickup',
                      'Evening Drop-off',
                      'Delayed',
                    ]) ...[
                      ChoicePill(
                        label: _sd(ctx, st, {'At School': 'Shuleni', 'Morning Pickup': 'Kuchukua Asubuhi', 'Evening Drop-off': 'Kuachisha Jioni', 'Delayed': 'Kuchelewa'}[st] ?? st),
                        compact: true,
                        selected: workspace.routeTripStatusFor(route.name) == st,
                        onSelected: () => workspace.setRouteTripStatus(route.name, st),
                      ),
                      const SizedBox(width: Space.xs),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              SectionHead(
                title: _sd(ctx, 'Simple Boarding Checklist', 'Orodha Rahisi ya Kubeba'),
                trailing: _sd(ctx, '${routeRiders.length} riders', '${routeRiders.length} wabebwa'),
              ),
              const SizedBox(height: Space.xs),
              Expanded(
                child: ListView.separated(
                  itemCount: routeRiders.length,
                  separatorBuilder: (_, __) => const SizedBox(height: Space.xs),
                  itemBuilder: (_, idx) {
                    final r = routeRiders[idx];
                    final status = workspace.busBoardingFor(r.id);
                    return ShuleGlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.md,
                        vertical: Space.sm,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(ctx).textTheme.titleSmall,
                                ),
                                Text(
                                  _sd(ctx, '${r.className} · Guardian: ${r.guardianPhone}', '${r.className} · Mlezi: ${r.guardianPhone}'),
                                  style: Theme.of(ctx).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                          for (final opt in const [
                            ('Boarded', 'In'),
                            ('Dropped', 'Out'),
                            ('Absent', 'Abs'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: ChoicePill(
                                label: opt.$2,
                                compact: true,
                                selected: status == opt.$1,
                                onSelected: () => workspace.setBusBoarding(r.id, opt.$1),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return ListenableBuilder(
      listenable: workspace,
      builder: (context, _) {
        final routeList = workspace.routes;
        final riders = workspace.learners.where((l) => l.type != 'Boarder').toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.dockClearance),
          children: [
            BrandBar(
              subtitle: _sd(context, '${workspace.identity.name.toUpperCase()} · TRANSPORT', '${workspace.identity.name.toUpperCase()} · USAFIRISHAJI'),
              trailing: StatusPill(
                label: workspace.activeStaff.label,
                background: tokens.blueWash,
                foreground: tokens.blueInk,
              ),
            ),
            const SizedBox(height: Space.lg),
            BrandPanel(
              eyebrow: _sd(context, 'CAMPUS FLEET · SIMPLE & PRACTICAL', 'MAGARI YA SHULE · RAHISI NA VYA KWELI'),
              title: _sd(context, 'Bus Corridors & Boarding Lists', 'Njia za Mabasi na Orodha za Wabebwa'),
              body:
                  _sd(context, '${riders.length} day riders across ${routeList.length} corridors. Tap any route for morning pickup / evening drop-off checklist and guardian phone contacts.', '${riders.length} wabebwa wa mchana katika njia ${routeList.length}. Gusa njia yoyote kwa orodha ya kuchukua asubuhi / kuachisha jioni na simu za walezi.'),
              actionLabel: _sd(context, 'View ${riders.length} Riders', 'Ona wabebwa ${riders.length}'),
              onAction: onOpenRiders,
            ),
            const SizedBox(height: Space.lg),
            Row(
              children: [
                Expanded(
                  child: SectionHead(
                    title: _sd(context, '${routeList.length} Bus corridors', '${routeList.length} njia za mabasi'),
                    trailing: _sd(context, 'Tap for checklist', 'Gusa kwa orodha'),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => ShulePdfService.printDocument(
                    name: 'ShuleAltra_Transport_Manifest.pdf',
                    build: () => ShulePdfService.buildClassRegisterPdf(
                      title: 'School Transport Riders Manifest',
                      learners: riders,
                      attendanceOf: workspace.attendanceFor,
                      includeBalances: false,
                    ),
                  ),
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: Text(_sd(context, 'Print PDF', 'Chapisha PDF')),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            for (var i = 0; i < routeList.length; i++) ...[
              Builder(
                builder: (context) {
                  final route = routeList[i];
                  final count = workspace.routeRiders(route.name);
                  final trip = workspace.routeTripStatusFor(route.name);
                  return ShuleGlassCard(
                    padding: const EdgeInsets.all(Space.md),
                    onTap: () => _openRouteChecklist(context, route),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const ShuleGlyph(icon: Icons.directions_bus_rounded, size: 40),
                            const SizedBox(width: Space.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(route.name, style: Theme.of(context).textTheme.titleSmall),
                                  Text(
                                    '${route.vehicle} · ${route.departureTime} · ${route.driver}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: _sd(context, '$count riders', '$count wabebwa'),
                              background: tokens.blueWash,
                              foreground: tokens.blueInk,
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.xs),
                        Row(
                          children: [
                            StatusPill(
                              label: _sd(context, trip, {'At School': 'Shuleni', 'Morning Pickup': 'Kuchukua Asubuhi', 'Evening Drop-off': 'Kuachisha Jioni', 'Delayed': 'Kuchelewa'}[trip] ?? trip),
                              background: trip == 'Delayed'
                                  ? tokens.warning.withValues(alpha: 0.16)
                                  : tokens.success.withValues(alpha: 0.14),
                              foreground: trip == 'Delayed' ? tokens.warning : tokens.success,
                            ),
                            const SizedBox(width: Space.xs),
                            Expanded(
                              child: Text(
                                route.phone,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                            Text(
                              _sd(context, 'Checklist →', 'Orodha →'),
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: tokens.blueInk,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.sm),
                        AnimatedStatBar(
                          fraction: (count / 24.0).clamp(0.0, 1.0),
                          color: route.status == 'Active' ? tokens.primary : tokens.warning,
                          height: 8,
                          delayMs: i * 60,
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: Space.sm),
            ],
          ],
        );
      },
    );
  }
}

/* -------------------------------------------------------------------------- */
/*  4. Communications (`/dashboard/communications`)                           */
/* -------------------------------------------------------------------------- */

class CommunicationsScreen extends StatefulWidget {
  const CommunicationsScreen({super.key, required this.workspace});

  final SchoolWorkspace workspace;

  @override
  State<CommunicationsScreen> createState() => _CommunicationsScreenState();
}

class _CommunicationsScreenState extends State<CommunicationsScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _audience = 'All Guardians';

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _sendBroadcast() async {
    final t = _title.text.trim();
    final b = _body.text.trim();
    if (t.isEmpty || b.isEmpty) return;
    widget.workspace.addAnnouncement(t, b, audience: _audience);
    await ShuleMediaService.requestNotifications();
    await ShuleNotificationService.sendAlert(title: t, body: b);
    _title.clear();
    _body.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_sd(context, 'Broadcast dispatched to $_audience.', 'Tangazo limetumwa kwa $_audience.'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(_sd(context, 'Communications', 'Mawasiliano'))),
      body: ShuleBackdrop(
        child: ListenableBuilder(
          listenable: widget.workspace,
          builder: (context, _) {
            final recipients = switch (_audience) {
              'Fee Balance Follow-up' => widget.workspace.learnersWithBalanceCount,
              'Form 4 Guardians' =>
                widget.workspace.learners.where((l) => l.className == 'Form 4').length,
              'All Staff' => SchoolProfile.staffRoster.length,
              _ => widget.workspace.learners.length,
            };

            return ListView(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
              children: [
                ShuleGlassCard(
                  glowCorner: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(_sd(context, 'Compose notice', 'Tangaza'), style: Theme.of(context).textTheme.titleMedium),
                          ),
                          StatusPill(
                            label: _sd(context, '$recipients recipients', '$recipients wapokeaji'),
                            background: tokens.blueWash,
                            foreground: tokens.blueInk,
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.md),
                      DropdownButtonFormField<String>(
                        value: _audience,
                        decoration: InputDecoration(labelText: _sd(context, 'Audience', 'Wapokeaji')),
                        items: const [
                          'All Guardians',
                          'Fee Balance Follow-up',
                          'Form 4 Guardians',
                          'All Staff',
                        ]
                            .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                            .toList(),
                        onChanged: (v) => setState(() => _audience = v ?? _audience),
                      ),
                      const SizedBox(height: Space.sm),
                      TextField(
                        controller: _title,
                        decoration: InputDecoration(
                          labelText: _sd(context, 'Subject', 'Kichwa'),
                          hintText: _sd(context, 'e.g. Term 2 Fee Balance Reminder', 'k.m. Kikumbusho cha Ada Muhula 2'),
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      TextField(
                        controller: _body,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: _sd(context, 'Message', 'Ujumbe'),
                          hintText: _sd(context, 'Write your guardian or staff announcement…', 'Andika tangazo lako kwa wazazi au wafanyakazi…'),
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      GradientButton(
                        label: _sd(context, 'Send broadcast & notification', 'Tuma tangazo na arifa'),
                        icon: Icons.send_rounded,
                        onPressed: _sendBroadcast,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.lg),
                SectionHead(
                  title: _sd(context, 'Recent broadcasts', 'Tangazo za Hivi Karibuni'),
                  trailing: _sd(context, '${widget.workspace.announcements.length} messages', '${widget.workspace.announcements.length} ujumbe'),
                ),
                const SizedBox(height: Space.sm),
                for (final item in widget.workspace.announcements) ...[
                  ShuleGlassCard(
                    padding: const EdgeInsets.all(Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title, style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 4),
                        Text(item.body, style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 6),
                        Text('${item.audience} · ${item.timeLabel}', style: Theme.of(context).textTheme.labelSmall),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/*  5. Food, Kitchen, Suppliers & Optional Tuckshop Hub                       */
/* -------------------------------------------------------------------------- */

class CanteenScreen extends StatefulWidget {
  const CanteenScreen({
    super.key,
    required this.workspace,
    this.embedded = false,
  });

  final SchoolWorkspace workspace;
  final bool embedded;

  @override
  State<CanteenScreen> createState() => _CanteenScreenState();
}

class _CanteenScreenState extends State<CanteenScreen> {
  String _tab = 'store'; // 'store' | 'menu' | 'suppliers' | 'meals'
  String? _selectedLearnerId;

  void _openEditMenuSheet(BuildContext context, WeeklyMenuDay menuDay) {
    final tokens = ShuleTokens.of(context);
    final bCtrl = TextEditingController(text: menuDay.breakfast);
    final lCtrl = TextEditingController(text: menuDay.lunch);
    final dCtrl = TextEditingController(text: menuDay.dinner);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
          border: Border.all(color: tokens.border),
        ),
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.md,
          Space.lg,
          MediaQuery.of(ctx).viewInsets.bottom + Space.xl,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_sd(ctx, 'Edit ${menuDay.day} Menu', 'Hariri Menyu ya ${menuDay.day}'), style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: Space.md),
              TextField(controller: bCtrl, decoration: InputDecoration(labelText: _sd(ctx, 'Breakfast', 'Kifungua kinywa'))),
              const SizedBox(height: Space.sm),
              TextField(controller: lCtrl, decoration: InputDecoration(labelText: _sd(ctx, 'Lunch', 'Chakula cha mchana'))),
              const SizedBox(height: Space.sm),
              TextField(controller: dCtrl, decoration: InputDecoration(labelText: _sd(ctx, 'Dinner', 'Chakula cha jioni'))),
              const SizedBox(height: Space.md),
              FilledButton.icon(
                onPressed: () {
                  widget.workspace.updateMenuDay(
                    day: menuDay.day,
                    breakfast: bCtrl.text,
                    lunch: lCtrl.text,
                    dinner: dCtrl.text,
                  );
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.save_rounded, size: 18),
                label: Text(_sd(ctx, 'Save Day Menu', 'Hifadhi Menyu ya Siku')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openIssueStockSheet(BuildContext context, FoodStockItem item) {
    final tokens = ShuleTokens.of(context);
    final qtyCtrl = TextEditingController(text: item.unit == 'Cylinders' ? '1' : '15');
    var mealLabel = 'Lunch';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
            border: Border.all(color: tokens.border),
          ),
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            MediaQuery.of(ctx).viewInsets.bottom + Space.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_sd(ctx, 'Issue ${item.name}', 'Toa ${item.name}'), style: Theme.of(ctx).textTheme.headlineSmall),
              Text(
                _sd(ctx, 'Available in store: ${item.quantity.toStringAsFixed(1)} ${item.unit}', 'Zinazopatikana hifadhini: ${item.quantity.toStringAsFixed(1)} ${item.unit}'),
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.xs,
                children: [
                  for (final m in const ['Breakfast', 'Lunch', 'Dinner', 'General'])
                    ChoicePill(
                      label: _sd(ctx, m, {'Breakfast': 'Kifungua kinywa', 'Lunch': 'Chakula cha mchana', 'Dinner': 'Chakula cha jioni', 'General': 'Jumla'}[m] ?? m),
                      compact: true,
                      selected: mealLabel == m,
                      onSelected: () => setModalState(() => mealLabel = m),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              TextField(
                controller: qtyCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: _sd(ctx, 'Quantity issued (${item.unit})', 'Kiasi kilichotolewa (${item.unit})')),
              ),
              const SizedBox(height: Space.md),
              FilledButton.icon(
                onPressed: () {
                  final amt = double.tryParse(qtyCtrl.text.trim()) ?? 0;
                  if (amt <= 0) return;
                  widget.workspace.issueFoodStock(
                    stockId: item.id,
                    amount: amt,
                    mealLabel: mealLabel,
                  );
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(_sd(ctx, 'Issued $amt ${item.unit} of ${item.name} ($mealLabel).', 'Imetolewa $amt ${item.unit} ya ${item.name} ($mealLabel).'))),
                  );
                },
                icon: const Icon(Icons.outbox_rounded, size: 18),
                label: Text(_sd(ctx, 'Issue to Kitchen', 'Toa Kwa Jiko')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openRecordDeliverySheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final supplierCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: '+255 7');
    final itemCtrl = TextEditingController(text: 'Mchele (Grade 1 Rice)');
    final qtyCtrl = TextEditingController(text: '100');
    final costCtrl = TextEditingController(text: '260000');
    var unit = 'kg';
    var status = 'Paid';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
            border: Border.all(color: tokens.border),
          ),
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            MediaQuery.of(ctx).viewInsets.bottom + Space.xl,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(_sd(ctx, 'Record Supplier Delivery', 'Rekodi Mizigo ya Wasambazaji'), style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  _sd(ctx, 'Automatically adds received quantity into School Kitchen Store.', 'Huongeza kiotomatiki kiasi kilichopokelewa kwenye Hifadhi ya Jiko la Shule.'),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
                TextField(
                  controller: supplierCtrl,
                  decoration: InputDecoration(
                    labelText: _sd(ctx, 'Supplier Name', 'Jina la Msambazaji'),
                    hintText: 'e.g. Kariakoo Grain Traders / Taifa Gas',
                  ),
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: _sd(ctx, 'Supplier Phone', 'Simu ya Msambazaji')),
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: itemCtrl,
                  decoration: InputDecoration(
                    labelText: _sd(ctx, 'Food / Fuel Item', 'Bidhaa ya Chakula / Mafuta'),
                    hintText: 'Mchele, Maharage, Gesi (LPG), Mkaa, Mafuta…',
                  ),
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  children: [
                    for (final u in const ['kg', 'Litres', 'Cylinders', 'Bags'])
                      ChoicePill(
                        label: _sd(ctx, u, {'kg': 'kg', 'Litres': 'Lita', 'Cylinders': 'Silinda', 'Bags': 'Mifuko'}[u] ?? u),
                        compact: true,
                        selected: unit == u,
                        onSelected: () => setModalState(() => unit = u),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: _sd(ctx, 'Qty ($unit)', 'Kiasi ($unit)')),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: _sd(ctx, 'Total Cost (TZS)', 'Jumla ya Gharama (TZS)')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  children: [
                    for (final st in const ['Paid', 'Pending Invoice'])
                      ChoicePill(
                        label: _sd(ctx, st, {'Paid': 'Imelipwa', 'Pending Invoice': 'Ankara Inasubiri'}[st] ?? st),
                        compact: true,
                        selected: status == st,
                        onSelected: () => setModalState(() => status = st),
                      ),
                  ],
                ),
                const SizedBox(height: Space.md),
                FilledButton.icon(
                  onPressed: () {
                    final qty = double.tryParse(qtyCtrl.text.trim()) ?? 0;
                    final cost = double.tryParse(costCtrl.text.trim()) ?? 0;
                    if (supplierCtrl.text.trim().isEmpty || qty <= 0) return;
                    widget.workspace.recordFoodDelivery(
                      supplierName: supplierCtrl.text,
                      supplierPhone: phoneCtrl.text,
                      itemName: itemCtrl.text,
                      quantity: qty,
                      unit: unit,
                      totalCostTzs: cost,
                      status: status,
                      category: (unit == 'Cylinders' || unit == 'Bags') ? 'Fuel' : 'Grain',
                    );
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _sd(ctx, 'Received $qty $unit ${itemCtrl.text.trim()} from ${supplierCtrl.text.trim()}.', 'Imepokelewa $qty $unit ${itemCtrl.text.trim()} kutoka ${supplierCtrl.text.trim()}.'),
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.local_shipping_rounded, size: 18),
                  label: Text(_sd(ctx, 'Receive Into Store', 'Pokea Kwenye Hifadhi')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openMealLogSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    var meal = 'Dinner';
    final menuCtrl = TextEditingController(text: 'Ugali Maharage & Mboga za Majani');
    final countCtrl = TextEditingController(text: '${widget.workspace.boarderCount}');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
            border: Border.all(color: tokens.border),
          ),
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            MediaQuery.of(ctx).viewInsets.bottom + Space.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_sd(ctx, 'Log School Meal Service', 'Rekodi Huduma ya Milio ya Shule'), style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.xs,
                children: [
                  for (final m in const ['Breakfast', 'Lunch', 'Dinner'])
                    ChoicePill(
                      label: _sd(ctx, m, {'Breakfast': 'Kifungua kinywa', 'Lunch': 'Chakula cha mchana', 'Dinner': 'Chakula cha jioni'}[m] ?? m),
                      compact: true,
                      selected: meal == m,
                      onSelected: () => setModalState(() => meal = m),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              TextField(
                controller: menuCtrl,
                decoration: InputDecoration(labelText: _sd(ctx, 'Menu served', 'Menyu iliyotolewa')),
              ),
              const SizedBox(height: Space.sm),
              TextField(
                controller: countCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: _sd(ctx, 'Plates served', 'Sahani zilizotolewa')),
              ),
              const SizedBox(height: Space.md),
              FilledButton.icon(
                onPressed: () {
                  final served = int.tryParse(countCtrl.text.trim()) ?? 0;
                  widget.workspace.recordMealService(
                    meal: meal,
                    menu: menuCtrl.text,
                    servedCount: served,
                  );
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.restaurant_menu_rounded, size: 18),
                label: Text(_sd(ctx, 'Save Meal Log', 'Hifadhi Kumbukumbu ya Milio')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final body = ListenableBuilder(
      listenable: widget.workspace,
      builder: (context, _) {
        final sampleLearners = widget.workspace.learners.take(20).toList();
        final activeId = _selectedLearnerId ??
            (sampleLearners.isNotEmpty ? sampleLearners.first.id : '');
        final activeLearner = sampleLearners.isNotEmpty
            ? widget.workspace.learners.firstWhere(
                (l) => l.id == activeId,
                orElse: () => sampleLearners.first,
              )
            : null;
        final totalSales = widget.workspace.canteenSales
            .fold<double>(0, (sum, s) => sum + s.amount);

        return ListView(
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            widget.embedded ? Space.dockClearance : Space.xl,
          ),
          children: [
            if (widget.embedded) ...[
              BrandBar(
                subtitle: _sd(context, '${widget.workspace.identity.name.toUpperCase()} · FOOD & KITCHEN', '${widget.workspace.identity.name.toUpperCase()} · CHAKULA JIKONI'),
                trailing: StatusPill(
                  label: widget.workspace.activeStaff.label,
                  background: tokens.blueWash,
                  foreground: tokens.blueInk,
                ),
              ),
              const SizedBox(height: Space.lg),
            ],
            ShuleArtSurface(
              motif: CardArtMotif.bars,
              child: ShuleGlassCard(
                glowCorner: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: MetricBlock(
                            value: '${widget.workspace.foodStock.length}',
                            label: _sd(context, 'Store staples', 'Mahitaji Hifadhini'),
                            caption: _sd(context, '${widget.workspace.lowFoodStockCount} low stock', '${widget.workspace.lowFoodStockCount} chini ya kiwango'),
                          ),
                        ),
                        Expanded(
                          child: MetricBlock(
                            value: formatCompactTzs(widget.workspace.totalFoodSpendTzs),
                            label: _sd(context, 'Supplier spend', 'Matumizi ya Wasambazaji'),
                            caption: _sd(context, '${widget.workspace.foodDeliveries.length} deliveries', '${widget.workspace.foodDeliveries.length} mizigo'),
                          ),
                        ),
                        Expanded(
                          child: MetricBlock(
                            value: '${widget.workspace.learners.length}',
                            label: _sd(context, 'Daily diners', 'Waliokula Kila Siku'),
                            caption: _sd(context, '${widget.workspace.boarderCount} boarders', '${widget.workspace.boarderCount} wabweni'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.md),
                    Wrap(
                      spacing: Space.xs,
                      runSpacing: Space.xs,
                      children: [
                        FilledButton.icon(
                          onPressed: () => _openRecordDeliverySheet(context),
                          icon: const Icon(Icons.local_shipping_rounded, size: 18),
                          label: Text(_sd(context, 'Record Delivery', 'Rekodi Mzigo')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _openMealLogSheet(context),
                          icon: const Icon(Icons.restaurant_menu_rounded, size: 18),
                          label: Text(_sd(context, 'Log Meal', 'Rekodi Mlo')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => showShulePdfActionSheet(
                            context: context,
                            title: _sd(context, 'Food & Kitchen Audit Report', 'Ripoti ya Ukaguzi wa Chakula na Jiko'),
                            subtitle: _sd(context, 'Dry store rations, fuel (Gas/Mkaa) & supplier invoices', 'Ration za hifadhi kavu, mafuta (Gesi/Mkaa) na Ankara za wasambazaji'),
                            onShare: () => ShulePdfService.shareDocument(
                              name: 'Food_Kitchen_Audit.pdf',
                              build: () => ShulePdfService.buildFoodKitchenReportPdf(
                                workspace: widget.workspace,
                              ),
                            ),
                            onPrint: () => ShulePdfService.printDocument(
                              name: 'Food_Kitchen_Audit.pdf',
                              build: () => ShulePdfService.buildFoodKitchenReportPdf(
                                workspace: widget.workspace,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.share_rounded, size: 18),
                          label: Text(_sd(context, 'Share / Print PDF', 'Shiriki / Chapisha PDF')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final entry in const [
                    ('store', 'Store & Fuel'),
                    ('menu', 'Weekly Menu'),
                    ('suppliers', 'Suppliers'),
                    ('meals', 'Meals & Tuckshop'),
                  ]) ...[
                    ChoicePill(
                      label: _sd(context, entry.$2, {'Store & Fuel': 'Hifadhi na Mafuta', 'Weekly Menu': 'Menyu ya Wiki', 'Suppliers': 'Wasambazaji', 'Meals & Tuckshop': 'Milio na Duka la Shule'}[entry.$2] ?? entry.$2),
                      selected: _tab == entry.$1,
                      onSelected: () => setState(() => _tab = entry.$1),
                    ),
                    const SizedBox(width: Space.xs),
                  ],
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            if (_tab == 'store') ...[
              SectionHead(
                title: _sd(context, 'Dry Store, Gas & Mkaa (Ration Forecast)', 'Hifadhi Kavu, Gesi na Mkaa (Makadirio ya Ration)'),
                trailing: _sd(context, '${widget.workspace.lowFoodStockCount} low stock', '${widget.workspace.lowFoodStockCount} chini ya kiwango'),
              ),
              const SizedBox(height: Space.sm),
              for (final item in widget.workspace.foodStock) ...[
                Builder(
                  builder: (context) {
                    final daysLeft = widget.workspace.daysRemainingFor(item);
                    final dailyRate = widget.workspace.dailyUsageFor(item);
                    final urgent = item.isLowStock || daysLeft <= 5;
                    return ShuleGlassCard(
                      padding: const EdgeInsets.all(Space.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ShuleGlyph(
                                icon: item.category == 'Fuel'
                                    ? Icons.local_fire_department_rounded
                                    : Icons.inventory_2_rounded,
                                size: 40,
                              ),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.name, style: Theme.of(context).textTheme.titleSmall),
                                    Text(
                                      _sd(context, '~${dailyRate.toStringAsFixed(1)} ${item.unit}/day · Est. ~$daysLeft days left', '~${dailyRate.toStringAsFixed(1)} ${item.unit} kwa siku · Makadirio ~$daysLeft siku zimebaki'),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            color: urgent ? tokens.danger : tokens.inkMuted,
                                            fontWeight: urgent ? FontWeight.w700 : FontWeight.w400,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${item.quantity.toStringAsFixed(0)} ${item.unit}',
                                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                          color: urgent ? tokens.danger : tokens.blueInk,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  if (urgent)
                                    Text(
                                      _sd(context, 'REORDER', 'AGIZA TENA'),
                                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                            color: tokens.danger,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.sm),
                          Row(
                            children: [
                              Expanded(
                                child: AnimatedStatBar(
                                  fraction: (item.quantity / (item.reorderThreshold * 3)).clamp(0.08, 1.0),
                                  color: urgent ? tokens.danger : tokens.primary,
                                  height: 7,
                                ),
                              ),
                              const SizedBox(width: Space.sm),
                              TextButton(
                                onPressed: () => _openIssueStockSheet(context, item),
                                child: Text(_sd(context, 'Issue (-)', 'Toa (-)')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: Space.sm),
              ],
              if (widget.workspace.foodIssues.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                SectionHead(
                  title: _sd(context, 'Kitchen Issue Audit Ledger', 'Daftari la Ukaguzi wa Kutoa Jikoni'),
                  trailing: _sd(context, '${widget.workspace.foodIssues.length} issues', '${widget.workspace.foodIssues.length} kumbukumbu za kutoa'),
                ),
                const SizedBox(height: Space.sm),
                for (final iss in widget.workspace.foodIssues.take(6)) ...[
                  ShuleGlassCard(
                    padding: const EdgeInsets.all(Space.md),
                    child: Row(
                      children: [
                        const ShuleGlyph(icon: Icons.outbox_rounded, size: 36),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${iss.itemName} (${iss.mealLabel})',
                                  style: Theme.of(context).textTheme.titleSmall),
                              Text('${iss.issuedBy} · ${iss.timeLabel}',
                                  style: Theme.of(context).textTheme.labelSmall),
                            ],
                          ),
                        ),
                        StatusPill(
                          label: '-${iss.amount.toStringAsFixed(0)} ${iss.unit}',
                          background: tokens.blueWash,
                          foreground: tokens.blueInk,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.xs),
                ],
              ],
            ] else if (_tab == 'menu') ...[
              SectionHead(
                title: _sd(context, 'Weekly School Meal Menu', 'Menyu ya Wiki ya Milio ya Shule'),
                trailing: _sd(context, 'Tap day to edit', 'Gusa siku ili kuhariri'),
              ),
              const SizedBox(height: Space.sm),
              for (final m in widget.workspace.weeklyMenu) ...[
                ShuleGlassCard(
                  padding: const EdgeInsets.all(Space.md),
                  onTap: () => _openEditMenuSheet(context, m),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(m.day, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          const Spacer(),
                          Icon(Icons.edit_outlined, size: 16, color: tokens.inkMuted),
                        ],
                      ),
                      const SizedBox(height: 6),
                      FactRow(label: _sd(context, 'Breakfast', 'Kifungua kinywa'), value: m.breakfast),
                      FactRow(label: _sd(context, 'Lunch', 'Chakula cha mchana'), value: m.lunch),
                      FactRow(label: _sd(context, 'Dinner', 'Chakula cha jioni'), value: m.dinner),
                    ],
                  ),
                ),
                const SizedBox(height: Space.sm),
              ],
            ] else if (_tab == 'suppliers') ...[
              SectionHead(
                title: _sd(context, 'Food & Fuel Suppliers', 'Wasambazaji wa Chakula na Mafuta'),
                trailing: _sd(context, '${widget.workspace.foodDeliveries.length} deliveries', '${widget.workspace.foodDeliveries.length} mizigo'),
              ),
              const SizedBox(height: Space.sm),
              for (final del in widget.workspace.foodDeliveries) ...[
                ShuleGlassCard(
                  padding: const EdgeInsets.all(Space.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const ShuleGlyph(icon: Icons.local_shipping_outlined, size: 40),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(del.supplierName, style: Theme.of(context).textTheme.titleSmall),
                                Text(
                                  '${del.quantity.toStringAsFixed(0)} ${del.unit} ${del.itemName} · ${del.dateLabel}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                Text(
                                  del.supplierPhone,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                          Text(
                            formatTzs(del.totalCostTzs),
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  color: tokens.blueInk,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.xs),
                      Row(
                        children: [
                          StatusPill(
                            label: _sd(context, del.status, {'Paid': 'Imelipwa', 'Pending': 'Inasubiri'}[del.status] ?? del.status),
                            background: del.status == 'Paid'
                                ? tokens.success.withValues(alpha: 0.14)
                                : tokens.warning.withValues(alpha: 0.16),
                            foreground: del.status == 'Paid' ? tokens.success : tokens.warning,
                          ),
                          const Spacer(),
                          if (del.status != 'Paid')
                            TextButton(
                              onPressed: () => widget.workspace.markDeliveryPaid(del.id),
                              child: Text(_sd(context, 'Mark Paid', 'Weka Imelipwa')),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.sm),
              ],
            ] else ...[
              SectionHead(
                title: _sd(context, 'Daily School Meals Served', 'Milio ya Shule Yanayotolewa Kila Siku'),
                trailing: _sd(context, '${widget.workspace.mealLogs.length} today', '${widget.workspace.mealLogs.length} leo'),
              ),
              const SizedBox(height: Space.sm),
              for (final meal in widget.workspace.mealLogs) ...[
                ShuleGlassCard(
                  padding: const EdgeInsets.all(Space.md),
                  child: Row(
                    children: [
                      const ShuleGlyph(icon: Icons.soup_kitchen_rounded, size: 38),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${meal.meal} · ${meal.menu}', style: Theme.of(context).textTheme.titleSmall),
                            Text('${meal.dateLabel} · ${meal.recordedBy}', style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: '${meal.servedCount}/${meal.expectedCount}',
                        background: tokens.blueWash,
                        foreground: tokens.blueInk,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.sm),
              ],
              if (activeLearner != null) ...[
                const SizedBox(height: Space.md),
                SectionHead(
                  title: _sd(context, 'Optional Student Tuckshop POS', 'Duka la Wanafunzi (POS) — Hiari'),
                  trailing: formatTzs(totalSales),
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    for (final item in SchoolProfile.canteenMenu.take(6))
                      ActionChip(
                        backgroundColor: tokens.blueWash,
                        side: BorderSide(color: tokens.border),
                        avatar: Icon(Icons.restaurant_rounded, size: 16, color: tokens.blueInk),
                        label: Text(
                          '${item.item} · ${formatTzs(item.amount)}',
                          style: TextStyle(color: tokens.blueInk, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () {
                          widget.workspace.recordCanteenSale(
                            learner: activeLearner,
                            menuItem: item,
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(_sd(context, 'Charged ${item.item} to ${activeLearner.name}.', 'Imechajiwa ${item.item} kwa ${activeLearner.name}.')),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ],
          ],
        );
      },
    );

    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(_sd(context, 'Food, Kitchen & Suppliers', 'Chakula, Jiko na Wasambazaji'))),
      body: ShuleBackdrop(child: body),
    );
  }
}

/* -------------------------------------------------------------------------- */
/*  6. Facilities, Labs, Maintenance Tickets & Institutional Assets           */
/* -------------------------------------------------------------------------- */

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, required this.workspace});

  final SchoolWorkspace workspace;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  String _tab = 'facilities'; // 'facilities' | 'maintenance' | 'assets'
  String _category = 'All';

  void _openReportFaultSheet(BuildContext context, {String? initialFacility}) {
    final tokens = ShuleTokens.of(context);
    var facility = initialFacility ??
        (widget.workspace.facilities.isNotEmpty
            ? widget.workspace.facilities.first.name
            : 'General Campus');
    var priority = 'Urgent';
    final issueCtrl = TextEditingController();
    final fundiCtrl = TextEditingController(text: 'Campus Maintenance Team');
    final costCtrl = TextEditingController(text: '50000');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
            border: Border.all(color: tokens.border),
          ),
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            MediaQuery.of(ctx).viewInsets.bottom + Space.xl,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(_sd(ctx, 'Report Facility Fault / Repair', 'Ripoti Hitilafu / Matengenezo ya Vifaa'), style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  _sd(ctx, 'Track broken desks, plumbing, LUKU/solar, or lab apparatus repairs.', 'Fuatilia matengenezo ya viti vilivyovunjika, mabomba, LUKU/jua, na vifaa vya maabula.'),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final f in widget.workspace.facilities)
                      ChoicePill(
                        label: f.name,
                        compact: true,
                        selected: facility == f.name,
                        onSelected: () => setModalState(() => facility = f.name),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  children: [
                    for (final p in const ['Urgent', 'Normal'])
                      ChoicePill(
                        label: _sd(ctx, p, {'Urgent': 'Haraka', 'Normal': 'Kawaida'}[p] ?? p),
                        compact: true,
                        selected: priority == p,
                        onSelected: () => setModalState(() => priority = p),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: issueCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: _sd(ctx, 'Describe fault / repair needed', 'Eleza hitilafu / matengenezo yanayohitajika'),
                    hintText: _sd(ctx, 'e.g. 8 broken student desks / Leaking dorm pipe…', 'k.m. viti 8 vya wanafunzi vilivyovunjika / mabomba ya bweni yanayotiririka…'),
                  ),
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: fundiCtrl,
                        decoration: InputDecoration(labelText: _sd(ctx, 'Assigned Fundi / Tech', 'Fundi / Teknolojia Aliyepewa')),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: _sd(ctx, 'Est. TZS', 'Makadirio TZS')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.md),
                FilledButton.icon(
                  onPressed: () {
                    if (issueCtrl.text.trim().isEmpty) return;
                    widget.workspace.reportMaintenanceTicket(
                      facilityName: facility,
                      issue: issueCtrl.text,
                      priority: priority,
                      assignedFundi: fundiCtrl.text,
                      estimatedCostTzs: double.tryParse(costCtrl.text.trim()) ?? 0,
                    );
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(_sd(ctx, 'Logged $priority maintenance ticket for $facility.', 'Imerekodiwa tiketi ya matengenezo ya ${_prioritySw(priority)} kwa $facility.'))),
                    );
                  },
                  icon: const Icon(Icons.build_rounded, size: 18),
                  label: Text(_sd(ctx, 'Create Maintenance Ticket', 'Tengeneza Tiketi ya Matengenezo')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openBookFacilitySheet(BuildContext context, CampusFacility f) {
    final tokens = ShuleTokens.of(context);
    var status = f.status;
    final bookingCtrl = TextEditingController(text: f.nextBooking);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: tokens.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
            border: Border.all(color: tokens.border),
          ),
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            MediaQuery.of(ctx).viewInsets.bottom + Space.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(f.name, style: Theme.of(ctx).textTheme.headlineSmall),
              Text(_sd(ctx, '${f.type} · Capacity ${f.capacity}', '${f.type} · Uwezo ${f.capacity}'), style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.xs,
                children: [
                  for (final st in const ['Ready', 'Needs Repair', 'Under Maintenance'])
                    ChoicePill(
                      label: _sd(ctx, st, {'Ready': 'Tayari', 'Needs Repair': 'Inahitaji Kurekebisha', 'Under Maintenance': 'Matengenezo'}[st] ?? st),
                      compact: true,
                      selected: status == st,
                      onSelected: () => setModalState(() => status = st),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              TextField(
                controller: bookingCtrl,
                decoration: InputDecoration(
                  labelText: _sd(ctx, 'Next Practical / Session Booking', 'Uwekaji Nafasi Uliyofuata'),
                  hintText: _sd(ctx, 'e.g. Form 4A Physics Practical · Fri 10:20', 'k.m. Kidato 4A Vitendo vya Fizikia · Iju 10:20'),
                ),
              ),
              const SizedBox(height: Space.md),
              FilledButton.icon(
                onPressed: () {
                  widget.workspace.updateFacilityStatus(
                    f.id,
                    status,
                    nextBooking: bookingCtrl.text.trim(),
                  );
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.save_rounded, size: 18),
                label: Text(_sd(ctx, 'Update Room / Lab', 'Sasisha Chumba / Maabula')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(_sd(context, 'Facilities & Maintenance', 'Vifaa na Matengenezo'))),
      body: ShuleBackdrop(
        child: ListenableBuilder(
          listenable: widget.workspace,
          builder: (context, _) {
            final categories = <String>{'All', ...widget.workspace.assets.map((a) => a.category)}.toList();
            final filteredAssets = _category == 'All'
                ? widget.workspace.assets
                : widget.workspace.assets.where((a) => a.category == _category).toList();
            final totalValue = filteredAssets.fold<double>(0, (sum, a) => sum + a.value);

            return ListView(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
              children: [
                ShuleArtSurface(
                  motif: CardArtMotif.orbits,
                  child: ShuleGlassCard(
                    glowCorner: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: MetricBlock(
                                value: '${widget.workspace.facilities.length}',
                                label: _sd(context, 'Rooms & Labs', 'Vyumba na Maabula'),
                                caption: _sd(context, 'Campus spaces', 'Nafasi za kampasi'),
                              ),
                            ),
                            Expanded(
                              child: MetricBlock(
                                value: '${widget.workspace.openMaintenanceCount}',
                                label: _sd(context, 'Open Faults', 'Hitilafu Zilizo wazi'),
                                caption: _sd(context, 'Maintenance queue', 'Foleni ya Matengenezo'),
                              ),
                            ),
                            Expanded(
                              child: MetricBlock(
                                value: formatCompactTzs(totalValue),
                                label: _sd(context, 'Assets value', 'Thamani ya Rasilimali'),
                                caption: _sd(context, '${widget.workspace.assets.length} items', '${widget.workspace.assets.length} bidhaa'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.md),
                        FilledButton.icon(
                          onPressed: () => _openReportFaultSheet(context),
                          icon: const Icon(Icons.build_circle_outlined, size: 18),
                          label: Text(_sd(context, 'Report Fault / Repair', 'Ripoti Hitilafu / Matengenezo')),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Space.md),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final t in const [
                        ('facilities', 'Rooms & Labs'),
                        ('maintenance', 'Maintenance Tickets'),
                        ('assets', 'Assets Register'),
                      ]) ...[
                        ChoicePill(
                          label: t.$2,
                          selected: _tab == t.$1,
                          onSelected: () => setState(() => _tab = t.$1),
                        ),
                        const SizedBox(width: Space.xs),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Space.md),
                if (_tab == 'facilities') ...[
                  SectionHead(
                    title: _sd(context, 'Campus Rooms, Labs & Utilities', 'Vyumba, Maabula na Huduma za Kampasi'),
                    trailing: _sd(context, 'Tap to book / update', 'Gusa kubadilisha/sasisha'),
                  ),
                  const SizedBox(height: Space.sm),
                  for (final f in widget.workspace.facilities) ...[
                    ShuleGlassCard(
                      padding: const EdgeInsets.all(Space.md),
                      onTap: () => _openBookFacilitySheet(context, f),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ShuleGlyph(
                                icon: f.type == 'Lab'
                                    ? Icons.science_rounded
                                    : f.type == 'Dormitory'
                                        ? Icons.bed_rounded
                                        : f.type == 'Utility'
                                            ? Icons.bolt_rounded
                                            : Icons.meeting_room_rounded,
                                size: 40,
                              ),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(f.name, style: Theme.of(context).textTheme.titleSmall),
                                    Text(_sd(context, '${f.type} · Capacity ${f.capacity}', '${f.type} · Uwezo ${f.capacity}'),
                                        style: Theme.of(context).textTheme.bodySmall),
                                  ],
                                ),
                              ),
                              StatusPill(
                                label: _sd(context, f.status, {'Ready': 'Tayari', 'Needs Repair': 'Inahitaji Kurekebisha', 'Under Maintenance': 'Matengenezo'}[f.status] ?? f.status),
                                background: f.status == 'Ready'
                                    ? tokens.success.withValues(alpha: 0.14)
                                    : tokens.warning.withValues(alpha: 0.16),
                                foreground: f.status == 'Ready' ? tokens.success : tokens.warning,
                              ),
                            ],
                          ),
                          if (f.nextBooking.isNotEmpty) ...[
                            const SizedBox(height: Space.xs),
                            Text(_sd(context, 'Schedule: ${f.nextBooking}', 'Ratiba: ${f.nextBooking}'),
                                style: Theme.of(context).textTheme.labelSmall),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                ] else if (_tab == 'maintenance') ...[
                  SectionHead(
                    title: _sd(context, 'Maintenance & Repair Tickets', 'Tiketi za Matengenezo na Kurekebisha'),
                    trailing: _sd(context, '${widget.workspace.openMaintenanceCount} open', '${widget.workspace.openMaintenanceCount} wazi'),
                  ),
                  const SizedBox(height: Space.sm),
                  for (final t in widget.workspace.maintenanceTickets) ...[
                    ShuleGlassCard(
                      padding: const EdgeInsets.all(Space.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(t.facilityName,
                                    style: Theme.of(context).textTheme.titleSmall),
                              ),
                              StatusPill(
                                label: _sd(context, t.priority, {'Urgent': 'Haraka', 'Normal': 'Kawaida'}[t.priority] ?? t.priority),
                                background: t.priority == 'Urgent'
                                    ? tokens.danger.withValues(alpha: 0.14)
                                    : tokens.blueWash,
                                foreground: t.priority == 'Urgent' ? tokens.danger : tokens.blueInk,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(t.issue, style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 4),
                          Text(
                            _sd(context, '${t.assignedFundi} · Est. ${formatTzs(t.estimatedCostTzs)} · ${t.timeLabel}', '${t.assignedFundi} · Makadirio ${formatTzs(t.estimatedCostTzs)} · ${t.timeLabel}'),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: Space.xs),
                          Row(
                            children: [
                              StatusPill(
                                label: _sd(context, t.status, {'Open': 'Wazi', 'In Progress': 'Inaendelea', 'Fixed': 'Imekamilika'}[t.status] ?? t.status),
                                background: t.status == 'Fixed'
                                    ? tokens.success.withValues(alpha: 0.14)
                                    : tokens.warning.withValues(alpha: 0.16),
                                foreground: t.status == 'Fixed' ? tokens.success : tokens.warning,
                              ),
                              const Spacer(),
                              if (t.status == 'Open')
                                TextButton(
                                  onPressed: () =>
                                      widget.workspace.updateMaintenanceStatus(t.id, 'In Progress'),
                                  child: Text(_sd(context, 'Start Repair', 'Anza Kurekebisha')),
                                ),
                              if (t.status != 'Fixed')
                                TextButton(
                                  onPressed: () =>
                                      widget.workspace.updateMaintenanceStatus(t.id, 'Fixed'),
                                  child: Text(_sd(context, 'Mark Fixed', 'Weka Imekamilika')),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                ] else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final cat in categories) ...[
                          ChoicePill(
                            label: _sd(context, cat, cat == 'All' ? 'Zote' : cat),
                            selected: _category == cat,
                            onSelected: () => setState(() => _category = cat),
                          ),
                          const SizedBox(width: Space.xs),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  for (final asset in filteredAssets) ...[
                    ShuleGlassCard(
                      padding: const EdgeInsets.all(Space.md),
                      child: Row(
                        children: [
                          const ShuleGlyph(icon: Icons.inventory_2_outlined, size: 40),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(asset.name, style: Theme.of(context).textTheme.titleSmall),
                                Text(
                                  '${asset.tag} · ${asset.category} · ${asset.location}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: Space.xs,
                                  children: [
                                    StatusPill(
                                      label: _sd(context, asset.status, {'Operational': 'Inafanya Kazi'}[asset.status] ?? asset.status),
                                      background: asset.status == 'Operational'
                                          ? tokens.success.withValues(alpha: 0.14)
                                          : tokens.warning.withValues(alpha: 0.16),
                                      foreground: asset.status == 'Operational'
                                          ? tokens.success
                                          : tokens.warning,
                                    ),
                                    StatusPill(
                                      label: '${asset.condition} · ${formatTzs(asset.value)}',
                                      background: tokens.blueWash,
                                      foreground: tokens.blueInk,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/*  7. Shule Guide (`/dashboard/ai-tools`)                                    */
/* -------------------------------------------------------------------------- */

class ShuleGuideScreen extends StatefulWidget {
  const ShuleGuideScreen({super.key, required this.workspace});

  final SchoolWorkspace workspace;

  @override
  State<ShuleGuideScreen> createState() => _ShuleGuideScreenState();
}

class _ShuleGuideScreenState extends State<ShuleGuideScreen> {
  final _input = TextEditingController();
  final List<({String q, String a})> _history = [];

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _ask(String question) {
    final q = question.trim();
    if (q.isEmpty) return;
    final lower = q.toLowerCase();
    final w = widget.workspace;
    final access = w.access;
    String answer;

    if (lower.contains('owe') || lower.contains('balance') || lower.contains('follow') || lower.contains('fee')) {
      if (!access.canViewFinance) {
        answer =
            _sd(context, 'Fee balances are restricted to Accounts and Admin roles. Your current role (${w.activeStaff.label}) does not have financial ledger access.', 'Salio la ada limezuiwa kwa Wafukuza Fedha na Watawala. Nafasi yako ya sasa (${w.activeStaff.label}) haina ufikiaji wa daftari la fedha.');
      } else {
        final top = w.topFollowUpQueue.take(3).map((l) => '${l.name} (${formatTzs(l.balance)})').join(', ');
        answer =
            _sd(context, '${w.learnersWithBalanceCount} learners have an open balance totalling ${formatTzs(w.totalOutstandingFees)} (${w.feeCollectionRate.toStringAsFixed(1)}% collected). Highest balances: $top.', '${w.learnersWithBalanceCount} wanafunzi wana deni jumla ya ${formatTzs(w.totalOutstandingFees)} (${w.feeCollectionRate.toStringAsFixed(1)}% imekusanywa). Madeni makubwa zaidi: $top.');
      }
    } else if (lower.contains('grade') || lower.contains('necta') || lower.contains('result') || lower.contains('exam')) {
      if (!access.canViewAcademics) {
        answer =
            _sd(context, 'Academic results and NECTA grades are restricted to Teaching and Admin roles. Your current role (${w.activeStaff.label}) cannot inspect student grades.', 'Matokeo ya masomo na madara ya NECTA yamezuiwa kwa Wafundishaji na Watawala. Nafasi yako ya sasa (${w.activeStaff.label}) haiwezi kukagua madara ya wanafunzi.');
      } else {
        answer =
            _sd(context, 'NECTA CSEE results are tracked across Form 1–4 (${w.learners.length} learners). Open Academics or tap any learner card to inspect subject scores and print Report Cards.', 'Matokeo ya NECTA CSEE yafuatiliwa katika Kidato 1–4 (${w.learners.length} wanafunzi). Fungua Masomo au gusa kadi yoyote ya mwanafunzi kuona alama za masomo na kuchapisha Ripoti za Madara.');
      }
    } else if (lower.contains('absent') || lower.contains('attend') || lower.contains('present')) {
      final absentNames = w.learners
          .where((l) => w.attendanceFor(l.id) == 'Absent')
          .map((l) => '${l.name} (${l.className})')
          .join(', ');
      answer =
          _sd(context, 'Register presence is ${w.attendanceRate.toStringAsFixed(1)}%. ${w.presentCount} present, ${w.lateCount} late, and ${w.absentCount} absent today: $absentNames.', 'Upo kwenye rejista ni ${w.attendanceRate.toStringAsFixed(1)}%. ${w.presentCount} wapo, ${w.lateCount} wamechelewa, na ${w.absentCount} hayupo leo: $absentNames.');
    } else if (lower.contains('disput') || lower.contains('pending') || lower.contains('ledger')) {
      if (!access.canViewFinance) {
        answer =
            _sd(context, 'Ledger verification status is restricted to Accounts and Admin roles.', 'Hali ya uthibitisho wa daftari imezuiwa kwa Wafukuza Fedha na Watawala.');
      } else {
        answer =
            _sd(context, 'Finance ledger has ${w.transactions.length} entries: ${w.verifiedReceiptCount} Verified, ${w.pendingReceiptCount} Pending (${formatTzs(w.pendingPaymentsAmount)}), and ${w.disputedReceiptCount} Disputed.', 'Daftari la fedha lina kumbukumbu ${w.transactions.length}: ${w.verifiedReceiptCount} zimethibitishwa, ${w.pendingReceiptCount} zinasubiri (${formatTzs(w.pendingPaymentsAmount)}), na ${w.disputedReceiptCount} zinapingwa.');
      }
    } else if (lower.contains('hostel') || lower.contains('board') || lower.contains('bus') || lower.contains('route')) {
      answer =
          _sd(context, 'There are ${w.boarderCount} boarders across 5 wings (Kilimanjaro, Serengeti, Lake Victoria, Zanzibar, Ruaha) and ${w.dayScholarCount} day scholars across 5 bus routes.', 'Kuna wabweni ${w.boarderCount} katika mabweni 5 (Kilimanjaro, Serengeti, Lake Victoria, Zanzibar, Ruaha) na wanafunzi wa mchana ${w.dayScholarCount} katika njia 5 za mabasi.');
    } else {
      answer = access.canViewFinance
          ? _sd(context, '${SchoolProfile.schoolName} currently manages ${w.learners.length} O-Level learners (Form 1–4), ${w.attendanceRate.toStringAsFixed(1)}% present today, with ${formatCompactTzs(w.totalCollectedFees)} collected and ${formatCompactTzs(w.totalOutstandingFees)} outstanding.', '${SchoolProfile.schoolName} sasa inasimamia wanafunzi ${w.learners.length} wa O-Level (Kidato 1–4), ${w.attendanceRate.toStringAsFixed(1)}% wapo leo, ${formatCompactTzs(w.totalCollectedFees)} imekusanywa na ${formatCompactTzs(w.totalOutstandingFees)} bado inadaiwa.')
          : _sd(context, '${SchoolProfile.schoolName} currently manages ${w.learners.length} O-Level learners (${w.boarderCount} boarders, ${w.dayScholarCount} day), with ${w.attendanceRate.toStringAsFixed(1)}% present today. ${access.summary}', '${SchoolProfile.schoolName} sasa inasimamia wanafunzi ${w.learners.length} wa O-Level (${w.boarderCount} wabweni, ${w.dayScholarCount} wa mchana), ${w.attendanceRate.toStringAsFixed(1)}% wapo leo. ${access.summary}');
    }

    setState(() {
      _history.insert(0, (q: q, a: answer));
      _input.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(_sd(context, 'Shule Guide · Local Help', 'Mwongozo Shule · Msaada wa Ndani'))),
      body: ShuleBackdrop(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
          children: [
            ShuleGlassCard(
              glowCorner: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_sd(context, 'Ask your live school register', 'Uliza kuhusu rejista hai ya shule yako'), style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: Space.xs),
                  Text(
                    _sd(context, 'Answers instantly offline from your live 150-learner workspace.', 'Majibu papo hapo bila mtandao kutoka kwenye nafasi yako ya wanafunzi 150 hai.'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Space.md),
                  Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      for (final prompt in [
                        _sd(context, 'Who owes the highest balances?', 'Nani anadaiwa deni kubwa zaidi?'),
                        _sd(context, 'Who is absent today?', 'Nani hayupo leo?'),
                        _sd(context, 'How many disputed ledger entries?', 'Kiasi gani cha kumbukumbu zinazopingwa?'),
                        _sd(context, 'Boarding and transport summary', 'Muhtasari wa bweni na usafiri'),
                      ])
                        ActionChip(
                          backgroundColor: tokens.blueWash,
                          side: BorderSide(color: tokens.border),
                          label: Text(
                            prompt,
                            style: TextStyle(color: tokens.blueInk, fontWeight: FontWeight.w700),
                          ),
                          onPressed: () => _ask(prompt),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _input,
                          onSubmitted: _ask,
                          decoration: InputDecoration(
                            hintText: _sd(context, 'Ask about balances, attendance, hostels…', 'Uliza kuhusu madeni, mahudhurio, mabweni…'),
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.xs),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: tokens.primary,
                          foregroundColor: tokens.onPrimary,
                        ),
                        onPressed: () => _ask(_input.text),
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.lg),
            for (final item in _history) ...[
              ShuleGlassCard(
                padding: const EdgeInsets.all(Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.q, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: tokens.blueInk)),
                    const SizedBox(height: 6),
                    Text(item.a, style: Theme.of(context).textTheme.bodyMedium),
                  ],
                ),
              ),
              const SizedBox(height: Space.sm),
            ],
          ],
        ),
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/*  8. Audit Trail (`/dashboard/audit`)                                       */
/* -------------------------------------------------------------------------- */

class AuditTrailScreen extends StatelessWidget {
  const AuditTrailScreen({super.key, required this.workspace});

  final SchoolWorkspace workspace;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(_sd(context, 'Audit Trail', 'Kumbukumbu za Ukaguzi'))),
      body: ShuleBackdrop(
        child: ListenableBuilder(
          listenable: workspace,
          builder: (context, _) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
              children: [
                Notice(
                  tone: NoticeTone.info,
                  title: _sd(context, 'Who changed what, and when', 'Nani alibadilisha nini, na lini'),
                  body:
                      _sd(context, 'Every payment, verification, enrolment, attendance change and broadcast is recorded here automatically.', 'Kila malipo, uthibitisho, usajili, mabadiliko ya mahudhurio na tangazo vinarekodiwa hapa kiotomatiki.'),
                ),
                const SizedBox(height: Space.lg),
                for (final entry in workspace.auditTrail) ...[
                  ShuleGlassCard(
                    padding: const EdgeInsets.all(Space.md),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const ShuleGlyph(icon: Icons.history_rounded, size: 38),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(entry.action, style: Theme.of(context).textTheme.titleSmall),
                              Text(entry.target, style: Theme.of(context).textTheme.bodySmall),
                              const SizedBox(height: 3),
                              Text(
                                '${entry.actor} · ${entry.timeLabel}',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
