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
                    Text('Fee collections trend', style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      'TZS ${totalPeriod.toStringAsFixed(1)}M in $_range window',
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
                subtitle: '${workspace.identity.name.toUpperCase()} · ANALYTICS',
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
      appBar: AppBar(title: Text('${workspace.activeStaff.label} Analytics')),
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
              const StatusPill(label: 'ACADEMIC ANALYTICS · TEACHER SCOPE', uppercase: true),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: f4Pass,
                      label: 'Form 4 Pass',
                      caption: 'GPA ${workspace.classGpaFor('Form 4').toStringAsFixed(2)}',
                      color: tokens.primary,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: workspace.attendanceRate / 100.0,
                      label: 'Presence',
                      caption: '${workspace.absentCount} absent today',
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
      const SectionHead(title: 'Class NECTA GPA (Form 1–4)', trailing: 'Lower is stronger'),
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
        SectionHead(title: 'Form 4 Subject Means', trailing: '${subjects.length} subjects'),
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
      SectionHead(title: 'School NECTA Divisions', trailing: '$total learners'),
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
              const StatusPill(label: 'BOARDING ANALYTICS · HOSTEL SCOPE', uppercase: true),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: occ,
                      label: 'Bed Occupancy',
                      caption: '${boarders.length}/$totalBeds beds',
                      color: tokens.primary,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: pres,
                      label: 'Boarder Roll Call',
                      caption: '${boarders.length - present} absent',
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
      SectionHead(title: 'Wing Utilization', trailing: '${workspace.hostels.length} wings'),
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
              const StatusPill(label: 'FLEET ANALYTICS · TRANSPORT SCOPE', uppercase: true),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: boardedFrac,
                      label: 'Riders Boarded',
                      caption: '$boarded of ${riders.length}',
                      color: tokens.primary,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: routeFrac,
                      label: 'Active Corridors',
                      caption: '$activeRoutes of ${workspace.routes.length}',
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
      SectionHead(title: 'Corridor Load', trailing: '${workspace.routes.length} buses'),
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
                          '${workspace.routeRiders(r.name)} riders · ${workspace.routeTripStatusFor(r.name)}',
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
              const StatusPill(label: 'FOOD & KITCHEN ANALYTICS', uppercase: true),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: healthFrac,
                      label: 'Store Health',
                      caption: '${workspace.lowFoodStockCount} low stock',
                      color: workspace.lowFoodStockCount > 0 ? tokens.warning : tokens.success,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: mealCoverage,
                      label: 'Meal Coverage',
                      caption: '${workspace.mealLogs.length} meals logged',
                      color: tokens.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              FactRow(
                label: 'Supplier deliveries total',
                value: formatTzs(workspace.totalFoodSpendTzs),
              ),
              FactRow(
                label: 'Pending supplier invoices',
                value: formatTzs(workspace.pendingFoodInvoicesTzs),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: Space.lg),
      SectionHead(title: 'Dry Store & Fuel Levels', trailing: '${stock.length} staples'),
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
                    ? 'FINANCE PULSE · BURSAR SCOPE'
                    : 'LIVE EXECUTIVE PULSE · ${workspace.identity.shortName.toUpperCase()}',
                uppercase: true,
              ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: workspace.feeCollectionRate / 100.0,
                      label: 'Fee Collection',
                      caption: formatCompactTzs(workspace.totalCollectedFees),
                      color: tokens.primary,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AnimatedRingMeter(
                      fraction: workspace.attendanceRate / 100.0,
                      label: 'Presence',
                      caption: '${workspace.absentCount} absent today',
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
      const SectionHead(title: 'Outstanding by class', trailing: 'Animated'),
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
      const SectionHead(title: 'Food & Supplier Spend', trailing: 'Kitchen ledger'),
      const SizedBox(height: Space.sm),
      ShuleGlassCard(
        child: Column(
          children: [
            FactRow(
              label: 'Food & fuel deliveries',
              value: formatTzs(workspace.totalFoodSpendTzs),
            ),
            FactRow(
              label: 'Pending supplier invoices',
              value: formatTzs(workspace.pendingFoodInvoicesTzs),
            ),
            FactRow(
              label: 'Low kitchen stock alerts',
              value: '${workspace.lowFoodStockCount} items',
            ),
          ],
        ),
      ),
      if (workspace.access.canViewAcademics) ...[
        const SizedBox(height: Space.lg),
        SectionHead(title: 'NECTA CSEE divisions', trailing: '$total learners'),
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
                              entry.key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          Text(
                            '${entry.value} students',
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
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    onChanged: (v) => setSheetState(() => query = v.trim()),
                    decoration: const InputDecoration(
                      hintText: 'Search boarder in this wing…',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Expanded(
                    child: boarders.isEmpty
                        ? Center(
                            child: Text(
                              'No boarders currently assigned to ${wing.name}.',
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
                                            '${b.className} ${b.stream} · $room · Prep: $eve',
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
                                      child: const Text('Transfer'),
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
              Text('Transfer Boarder / Room', style: Theme.of(ctx).textTheme.headlineSmall),
              Text(
                '${learner.name} (${learner.className} ${learner.stream}) · Currently in $currentWing',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              Text('Target Hostel Wing', style: Theme.of(ctx).textTheme.labelMedium),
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
                decoration: const InputDecoration(
                  labelText: 'Room & Bed Number',
                  hintText: 'e.g. Room 08 · Bed 2',
                ),
              ),
              const SizedBox(height: Space.md),
              GradientButton(
                label: 'Confirm Hostel Transfer',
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
                        'Transferred ${learner.name} to $targetWing (${roomCtrl.text.trim()}).',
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
                Text('Log Dormitory Inspection', style: Theme.of(ctx).textTheme.headlineSmall),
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
                        label: score,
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
                  decoration: const InputDecoration(
                    labelText: 'Inspection notes (beds, hygiene, lights-out)',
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
                  label: const Text('Save Dorm Inspection'),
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
              subtitle: '${workspace.identity.name.toUpperCase()} · BOARDING',
              trailing: StatusPill(
                label: staff.label,
                background: tokens.blueWash,
                foreground: tokens.blueInk,
              ),
            ),
            const SizedBox(height: Space.lg),
            BrandPanel(
              eyebrow: 'HOSTEL COMMAND · ${SchoolProfile.termLabel.toUpperCase()}',
              title: 'Boarding Wings & Occupancy',
              body:
                  '${boarders.length} boarders across ${hostelList.length} wings (${occupancyPct.toStringAsFixed(0)}% capacity). Tap any wing below to manage rooms & transfer boarders.',
              actionLabel: 'View ${boarders.length} Boarders',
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
                    'Sick Bay (${workspace.activeSickBayCount}) & Gate (${workspace.activeGateOutCount})',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openDormInspectionSheet(context),
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: const Text('Log Dorm Inspection'),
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
                      label: 'Boarders',
                      caption: '$totalCapacity beds',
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
                      label: 'Evening Prep',
                      caption: '${boarders.length - presentBoarders} absent',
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
                    title: '${hostelList.length} Hostel wings',
                    trailing: 'Tap to manage & transfer',
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showShulePdfActionSheet(
                    context: context,
                    title: 'Boarding Hostels Register',
                    subtitle: '${boarders.length} boarders across ${hostelList.length} wings',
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
                  label: const Text('Share / Print'),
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
                                    '${wing.type} · ${wing.block} · ${wing.rooms} rooms · ${wing.warden}',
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
                title: 'Recent Dorm Inspections',
                trailing: '${workspace.dormInspections.length} logs',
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
                            label: insp.cleanliness,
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
                '${route.vehicle} · Driver: ${route.driver} (${route.phone}) · Departs ${route.departureTime}',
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
                        label: st,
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
                title: 'Simple Boarding Checklist',
                trailing: '${routeRiders.length} riders',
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
                                  '${r.className} · Guardian: ${r.guardianPhone}',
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
              subtitle: '${workspace.identity.name.toUpperCase()} · TRANSPORT',
              trailing: StatusPill(
                label: workspace.activeStaff.label,
                background: tokens.blueWash,
                foreground: tokens.blueInk,
              ),
            ),
            const SizedBox(height: Space.lg),
            BrandPanel(
              eyebrow: 'CAMPUS FLEET · SIMPLE & PRACTICAL',
              title: 'Bus Corridors & Boarding Lists',
              body:
                  '${riders.length} day riders across ${routeList.length} corridors. Tap any route for morning pickup / evening drop-off checklist and guardian phone contacts.',
              actionLabel: 'View ${riders.length} Riders',
              onAction: onOpenRiders,
            ),
            const SizedBox(height: Space.lg),
            Row(
              children: [
                Expanded(
                  child: SectionHead(
                    title: '${routeList.length} Bus corridors',
                    trailing: 'Tap for checklist',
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
                  label: const Text('Print PDF'),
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
                              label: '$count riders',
                              background: tokens.blueWash,
                              foreground: tokens.blueInk,
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.xs),
                        Row(
                          children: [
                            StatusPill(
                              label: trip,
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
                              'Checklist →',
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
      SnackBar(content: Text('Broadcast dispatched to $_audience.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: const Text('Communications')),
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
                            child: Text('Compose notice', style: Theme.of(context).textTheme.titleMedium),
                          ),
                          StatusPill(
                            label: '$recipients recipients',
                            background: tokens.blueWash,
                            foreground: tokens.blueInk,
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.md),
                      DropdownButtonFormField<String>(
                        value: _audience,
                        decoration: const InputDecoration(labelText: 'Audience'),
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
                        decoration: const InputDecoration(
                          labelText: 'Subject',
                          hintText: 'e.g. Term 2 Fee Balance Reminder',
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      TextField(
                        controller: _body,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Message',
                          hintText: 'Write your guardian or staff announcement…',
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      GradientButton(
                        label: 'Send broadcast & notification',
                        icon: Icons.send_rounded,
                        onPressed: _sendBroadcast,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.lg),
                SectionHead(
                  title: 'Recent broadcasts',
                  trailing: '${widget.workspace.announcements.length} messages',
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
              Text('Edit ${menuDay.day} Menu', style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: Space.md),
              TextField(controller: bCtrl, decoration: const InputDecoration(labelText: 'Breakfast')),
              const SizedBox(height: Space.sm),
              TextField(controller: lCtrl, decoration: const InputDecoration(labelText: 'Lunch')),
              const SizedBox(height: Space.sm),
              TextField(controller: dCtrl, decoration: const InputDecoration(labelText: 'Dinner')),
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
                label: const Text('Save Day Menu'),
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
              Text('Issue ${item.name}', style: Theme.of(ctx).textTheme.headlineSmall),
              Text(
                'Available in store: ${item.quantity.toStringAsFixed(1)} ${item.unit}',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.xs,
                children: [
                  for (final m in const ['Breakfast', 'Lunch', 'Dinner', 'General'])
                    ChoicePill(
                      label: m,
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
                decoration: InputDecoration(labelText: 'Quantity issued (${item.unit})'),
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
                    SnackBar(content: Text('Issued $amt ${item.unit} of ${item.name} ($mealLabel).')),
                  );
                },
                icon: const Icon(Icons.outbox_rounded, size: 18),
                label: const Text('Issue to Kitchen'),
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
                Text('Record Supplier Delivery', style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  'Automatically adds received quantity into School Kitchen Store.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
                TextField(
                  controller: supplierCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Supplier Name',
                    hintText: 'e.g. Kariakoo Grain Traders / Taifa Gas',
                  ),
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Supplier Phone'),
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: itemCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Food / Fuel Item',
                    hintText: 'Mchele, Maharage, Gesi (LPG), Mkaa, Mafuta…',
                  ),
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  children: [
                    for (final u in const ['kg', 'Litres', 'Cylinders', 'Bags'])
                      ChoicePill(
                        label: u,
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
                        decoration: InputDecoration(labelText: 'Qty ($unit)'),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Total Cost (TZS)'),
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
                        label: st,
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
                          'Received $qty $unit ${itemCtrl.text.trim()} from ${supplierCtrl.text.trim()}.',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.local_shipping_rounded, size: 18),
                  label: const Text('Receive Into Store'),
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
              Text('Log School Meal Service', style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.xs,
                children: [
                  for (final m in const ['Breakfast', 'Lunch', 'Dinner'])
                    ChoicePill(
                      label: m,
                      compact: true,
                      selected: meal == m,
                      onSelected: () => setModalState(() => meal = m),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              TextField(
                controller: menuCtrl,
                decoration: const InputDecoration(labelText: 'Menu served'),
              ),
              const SizedBox(height: Space.sm),
              TextField(
                controller: countCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Plates served'),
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
                label: const Text('Save Meal Log'),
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
                subtitle: '${widget.workspace.identity.name.toUpperCase()} · FOOD & KITCHEN',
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
                            label: 'Store staples',
                            caption: '${widget.workspace.lowFoodStockCount} low stock',
                          ),
                        ),
                        Expanded(
                          child: MetricBlock(
                            value: formatCompactTzs(widget.workspace.totalFoodSpendTzs),
                            label: 'Supplier spend',
                            caption: '${widget.workspace.foodDeliveries.length} deliveries',
                          ),
                        ),
                        Expanded(
                          child: MetricBlock(
                            value: '${widget.workspace.learners.length}',
                            label: 'Daily diners',
                            caption: '${widget.workspace.boarderCount} boarders',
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
                          label: const Text('Record Delivery'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _openMealLogSheet(context),
                          icon: const Icon(Icons.restaurant_menu_rounded, size: 18),
                          label: const Text('Log Meal'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => showShulePdfActionSheet(
                            context: context,
                            title: 'Food & Kitchen Audit Report',
                            subtitle: 'Dry store rations, fuel (Gas/Mkaa) & supplier invoices',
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
                          label: const Text('Share / Print PDF'),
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
                      label: entry.$2,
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
                title: 'Dry Store, Gas & Mkaa (Ration Forecast)',
                trailing: '${widget.workspace.lowFoodStockCount} low stock',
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
                                      '~${dailyRate.toStringAsFixed(1)} ${item.unit}/day · Est. ~$daysLeft days left',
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
                                      'REORDER',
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
                                child: const Text('Issue (-)'),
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
                  title: 'Kitchen Issue Audit Ledger',
                  trailing: '${widget.workspace.foodIssues.length} issues',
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
              const SectionHead(
                title: 'Weekly School Meal Menu',
                trailing: 'Tap day to edit',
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
                      FactRow(label: 'Breakfast', value: m.breakfast),
                      FactRow(label: 'Lunch', value: m.lunch),
                      FactRow(label: 'Dinner', value: m.dinner),
                    ],
                  ),
                ),
                const SizedBox(height: Space.sm),
              ],
            ] else if (_tab == 'suppliers') ...[
              SectionHead(
                title: 'Food & Fuel Suppliers',
                trailing: '${widget.workspace.foodDeliveries.length} deliveries',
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
                            label: del.status,
                            background: del.status == 'Paid'
                                ? tokens.success.withValues(alpha: 0.14)
                                : tokens.warning.withValues(alpha: 0.16),
                            foreground: del.status == 'Paid' ? tokens.success : tokens.warning,
                          ),
                          const Spacer(),
                          if (del.status != 'Paid')
                            TextButton(
                              onPressed: () => widget.workspace.markDeliveryPaid(del.id),
                              child: const Text('Mark Paid'),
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
                title: 'Daily School Meals Served',
                trailing: '${widget.workspace.mealLogs.length} today',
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
                  title: 'Optional Student Tuckshop POS',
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
                              content: Text('Charged ${item.item} to ${activeLearner.name}.'),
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
      appBar: AppBar(title: const Text('Food, Kitchen & Suppliers')),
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
                Text('Report Facility Fault / Repair', style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  'Track broken desks, plumbing, LUKU/solar, or lab apparatus repairs.',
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
                        label: p,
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
                  decoration: const InputDecoration(
                    labelText: 'Describe fault / repair needed',
                    hintText: 'e.g. 8 broken student desks / Leaking dorm pipe…',
                  ),
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: fundiCtrl,
                        decoration: const InputDecoration(labelText: 'Assigned Fundi / Tech'),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Est. TZS'),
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
                      SnackBar(content: Text('Logged $priority maintenance ticket for $facility.')),
                    );
                  },
                  icon: const Icon(Icons.build_rounded, size: 18),
                  label: const Text('Create Maintenance Ticket'),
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
              Text('${f.type} · Capacity ${f.capacity}', style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.xs,
                children: [
                  for (final st in const ['Ready', 'Needs Repair', 'Under Maintenance'])
                    ChoicePill(
                      label: st,
                      compact: true,
                      selected: status == st,
                      onSelected: () => setModalState(() => status = st),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              TextField(
                controller: bookingCtrl,
                decoration: const InputDecoration(
                  labelText: 'Next Practical / Session Booking',
                  hintText: 'e.g. Form 4A Physics Practical · Fri 10:20',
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
                label: const Text('Update Room / Lab'),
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
      appBar: AppBar(title: const Text('Facilities & Maintenance')),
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
                                label: 'Rooms & Labs',
                                caption: 'Campus spaces',
                              ),
                            ),
                            Expanded(
                              child: MetricBlock(
                                value: '${widget.workspace.openMaintenanceCount}',
                                label: 'Open Faults',
                                caption: 'Maintenance queue',
                              ),
                            ),
                            Expanded(
                              child: MetricBlock(
                                value: formatCompactTzs(totalValue),
                                label: 'Assets value',
                                caption: '${widget.workspace.assets.length} items',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.md),
                        FilledButton.icon(
                          onPressed: () => _openReportFaultSheet(context),
                          icon: const Icon(Icons.build_circle_outlined, size: 18),
                          label: const Text('Report Fault / Repair'),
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
                    title: 'Campus Rooms, Labs & Utilities',
                    trailing: 'Tap to book / update',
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
                                    Text('${f.type} · Capacity ${f.capacity}',
                                        style: Theme.of(context).textTheme.bodySmall),
                                  ],
                                ),
                              ),
                              StatusPill(
                                label: f.status,
                                background: f.status == 'Ready'
                                    ? tokens.success.withValues(alpha: 0.14)
                                    : tokens.warning.withValues(alpha: 0.16),
                                foreground: f.status == 'Ready' ? tokens.success : tokens.warning,
                              ),
                            ],
                          ),
                          if (f.nextBooking.isNotEmpty) ...[
                            const SizedBox(height: Space.xs),
                            Text('Schedule: ${f.nextBooking}',
                                style: Theme.of(context).textTheme.labelSmall),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                ] else if (_tab == 'maintenance') ...[
                  SectionHead(
                    title: 'Maintenance & Repair Tickets',
                    trailing: '${widget.workspace.openMaintenanceCount} open',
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
                                label: t.priority,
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
                            '${t.assignedFundi} · Est. ${formatTzs(t.estimatedCostTzs)} · ${t.timeLabel}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: Space.xs),
                          Row(
                            children: [
                              StatusPill(
                                label: t.status,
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
                                  child: const Text('Start Repair'),
                                ),
                              if (t.status != 'Fixed')
                                TextButton(
                                  onPressed: () =>
                                      widget.workspace.updateMaintenanceStatus(t.id, 'Fixed'),
                                  child: const Text('Mark Fixed'),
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
                            label: cat,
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
                                      label: asset.status,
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
            'Fee balances are restricted to Accounts and Admin roles. Your current role (${w.activeStaff.label}) does not have financial ledger access.';
      } else {
        final top = w.topFollowUpQueue.take(3).map((l) => '${l.name} (${formatTzs(l.balance)})').join(', ');
        answer =
            '${w.learnersWithBalanceCount} learners have an open balance totalling ${formatTzs(w.totalOutstandingFees)} (${w.feeCollectionRate.toStringAsFixed(1)}% collected). Highest balances: $top.';
      }
    } else if (lower.contains('grade') || lower.contains('necta') || lower.contains('result') || lower.contains('exam')) {
      if (!access.canViewAcademics) {
        answer =
            'Academic results and NECTA grades are restricted to Teaching and Admin roles. Your current role (${w.activeStaff.label}) cannot inspect student grades.';
      } else {
        answer =
            'NECTA CSEE results are tracked across Form 1–4 (${w.learners.length} learners). Open Academics or tap any learner card to inspect subject scores and print Report Cards.';
      }
    } else if (lower.contains('absent') || lower.contains('attend') || lower.contains('present')) {
      final absentNames = w.learners
          .where((l) => w.attendanceFor(l.id) == 'Absent')
          .map((l) => '${l.name} (${l.className})')
          .join(', ');
      answer =
          'Register presence is ${w.attendanceRate.toStringAsFixed(1)}%. ${w.presentCount} present, ${w.lateCount} late, and ${w.absentCount} absent today: $absentNames.';
    } else if (lower.contains('disput') || lower.contains('pending') || lower.contains('ledger')) {
      if (!access.canViewFinance) {
        answer =
            'Ledger verification status is restricted to Accounts and Admin roles.';
      } else {
        answer =
            'Finance ledger has ${w.transactions.length} entries: ${w.verifiedReceiptCount} Verified, ${w.pendingReceiptCount} Pending (${formatTzs(w.pendingPaymentsAmount)}), and ${w.disputedReceiptCount} Disputed.';
      }
    } else if (lower.contains('hostel') || lower.contains('board') || lower.contains('bus') || lower.contains('route')) {
      answer =
          'There are ${w.boarderCount} boarders across 5 wings (Kilimanjaro, Serengeti, Lake Victoria, Zanzibar, Ruaha) and ${w.dayScholarCount} day scholars across 5 bus routes.';
    } else {
      answer = access.canViewFinance
          ? '${SchoolProfile.schoolName} currently manages ${w.learners.length} O-Level learners (Form 1–4), ${w.attendanceRate.toStringAsFixed(1)}% present today, with ${formatCompactTzs(w.totalCollectedFees)} collected and ${formatCompactTzs(w.totalOutstandingFees)} outstanding.'
          : '${SchoolProfile.schoolName} currently manages ${w.learners.length} O-Level learners (${w.boarderCount} boarders, ${w.dayScholarCount} day), with ${w.attendanceRate.toStringAsFixed(1)}% present today. ${access.summary}';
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
      appBar: AppBar(title: const Text('Shule Guide · Local Help')),
      body: ShuleBackdrop(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
          children: [
            ShuleGlassCard(
              glowCorner: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Ask your live school register', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: Space.xs),
                  Text(
                    'Answers instantly offline from your live 150-learner workspace.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Space.md),
                  Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      for (final prompt in const [
                        'Who owes the highest balances?',
                        'Who is absent today?',
                        'How many disputed ledger entries?',
                        'Boarding and transport summary',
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
                          decoration: const InputDecoration(
                            hintText: 'Ask about balances, attendance, hostels…',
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
      appBar: AppBar(title: const Text('Audit Trail')),
      body: ShuleBackdrop(
        child: ListenableBuilder(
          listenable: workspace,
          builder: (context, _) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
              children: [
                Notice(
                  tone: NoticeTone.info,
                  title: 'Who changed what, and when',
                  body:
                      'Every payment, verification, enrolment, attendance change and broadcast is recorded here automatically.',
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
