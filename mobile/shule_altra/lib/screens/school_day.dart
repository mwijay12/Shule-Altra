/// Daily Operations Hub — mirrors Attendance, Finance (with ClickPesa ledger,
/// Verify/Dispute controls, Outstanding by Class & Petty Cash Expenses),
/// Academics (NECTA CSEE), and Timetable from `shule-direct-pro.vercel.app`.
library;

import 'package:flutter/material.dart';

import '../app/session.dart';
import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../data/sample_timetable.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../format.dart';
import '../services/device_services.dart';
import 'learner_detail.dart';
import 'modules.dart';

enum SchoolDayTab { attendance, finance, academics, timetable }

class SchoolDayScreen extends StatefulWidget {
  const SchoolDayScreen({
    super.key,
    required this.session,
    required this.workspace,
    this.initialTab = SchoolDayTab.attendance,
  });

  final AppSession session;
  final SchoolWorkspace workspace;
  final SchoolDayTab initialTab;

  @override
  State<SchoolDayScreen> createState() => _SchoolDayScreenState();
}

class _SchoolDayScreenState extends State<SchoolDayScreen> {
  late SchoolDayTab _tab;
  String _selectedClass = 'Form 4';
  String _selectedDay = 'Monday';
  String _ledgerFilter = 'All';

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }

  @override
  void didUpdateWidget(covariant SchoolDayScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _tab = widget.initialTab;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return ListenableBuilder(
      listenable: widget.workspace,
      builder: (context, _) {
        final access = widget.workspace.access;
        final allowedTabs = <(SchoolDayTab, String)>[
          (SchoolDayTab.attendance, 'Attendance'),
          if (access.canViewFinance) (SchoolDayTab.finance, 'Finance'),
          if (access.canViewAcademics) (SchoolDayTab.academics, 'Academics'),
          if (access.canViewAcademics) (SchoolDayTab.timetable, 'Timetable'),
        ];
        final activeTab = allowedTabs.any((e) => e.$1 == _tab)
            ? _tab
            : allowedTabs.first.$1;

        return ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.dockClearance),
          children: [
            Text(
              allowedTabs.length == 1 ? 'Daily Roll Call' : 'School Day',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 28),
            ),
            Text(
              '${SchoolProfile.schoolName} · ${SchoolProfile.termLabel}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (allowedTabs.length > 1) ...[
              const SizedBox(height: Space.md),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in allowedTabs) ...[
                      ChoicePill(
                        label: entry.$2,
                        selected: activeTab == entry.$1,
                        onSelected: () => setState(() => _tab = entry.$1),
                      ),
                      const SizedBox(width: Space.xs),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: Space.lg),
            switch (activeTab) {
              SchoolDayTab.attendance => _buildAttendance(context, tokens),
              SchoolDayTab.finance => _buildFinance(context, tokens),
              SchoolDayTab.academics => _buildAcademics(context, tokens),
              SchoolDayTab.timetable => _buildTimetable(context, tokens),
            },
          ],
        );
      },
    );
  }

  Widget _classBar({bool includeAll = false}) {
    final classes = includeAll
        ? const ['All', 'Form 4', 'Form 3', 'Form 2', 'Form 1']
        : const ['Form 4', 'Form 3', 'Form 2', 'Form 1'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final cls in classes) ...[
            ChoicePill(
              label: cls,
              compact: true,
              selected: _selectedClass == cls,
              onSelected: () => setState(() => _selectedClass = cls),
            ),
            const SizedBox(width: Space.xs),
          ],
        ],
      ),
    );
  }

  Widget _buildAttendance(BuildContext context, ShuleTokens tokens) {
    final activeClass = _selectedClass;
    final classLearners = activeClass == 'All'
        ? widget.workspace.learners
        : widget.workspace.learners.where((l) => l.className == activeClass).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShuleGlassCard(
          glowCorner: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: MetricBlock(
                      value: '${widget.workspace.attendanceRate.toStringAsFixed(1)}%',
                      label: 'Presence',
                    ),
                  ),
                  Expanded(
                    child: MetricBlock(
                      value: '${widget.workspace.presentCount}',
                      label: 'Present',
                    ),
                  ),
                  Expanded(
                    child: MetricBlock(
                      value: '${widget.workspace.absentCount}',
                      label: 'Absent',
                      caption: '${widget.workspace.lateCount} late',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  FilledButton.icon(
                    onPressed: () {
                      widget.workspace.markClassPresent(activeClass);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Marked all $activeClass learners present.')),
                      );
                    },
                    icon: const Icon(Icons.done_all_rounded, size: 18),
                    label: Text('Mark $activeClass present'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => ShulePdfService.printDocument(
                      name: 'Attendance_${activeClass.replaceAll(' ', '_')}.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: '$activeClass Attendance Sheet',
                        learners: classLearners,
                        attendanceOf: widget.workspace.attendanceFor,
                      ),
                    ),
                    icon: const Icon(Icons.print_rounded, size: 18),
                    label: const Text('Print sheet'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        _classBar(includeAll: true),
        const SizedBox(height: Space.md),
        SectionHead(title: '$activeClass Roll Call', trailing: '${classLearners.length} learners'),
        const SizedBox(height: Space.sm),
        for (final learner in classLearners) ...[
          _AttendanceTile(
            learner: learner,
            status: widget.workspace.attendanceFor(learner.id),
            onStatus: (next) => widget.workspace.setAttendance(learner.id, next),
          ),
          const SizedBox(height: Space.sm),
        ],
      ],
    );
  }

  Widget _buildFinance(BuildContext context, ShuleTokens tokens) {
    final defaulters = widget.workspace.learners
        .where((l) => (l.balance ?? 0) > 0)
        .toList()
      ..sort((a, b) => (b.balance ?? 0).compareTo(a.balance ?? 0));

    final filteredTx = _ledgerFilter == 'All'
        ? widget.workspace.transactions
        : widget.workspace.transactions.where((t) => t.status == _ledgerFilter).toList();
    final byClass = widget.workspace.outstandingByClass;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShuleGlassCard(
          glowCorner: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: MetricBlock(
                      value: '${widget.workspace.feeCollectionRate.toStringAsFixed(1)}%',
                      label: 'Collection rate',
                      caption: formatTzs(widget.workspace.totalCollectedFees),
                    ),
                  ),
                  Expanded(
                    child: MetricBlock(
                      value: formatTzs(widget.workspace.totalOutstandingFees),
                      label: 'Outstanding',
                      caption: '${defaulters.length} learners',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.sm),
              FactRow(
                label: 'Verified receipts',
                value: '${widget.workspace.verifiedReceiptCount}',
              ),
              FactRow(
                label: 'Awaiting confirmation',
                value:
                    '${widget.workspace.pendingReceiptCount} (${formatTzs(widget.workspace.pendingPaymentsAmount)})',
              ),
              FactRow(
                label: 'Audit disputes',
                value: '${widget.workspace.disputedReceiptCount}',
              ),
              const SizedBox(height: Space.sm),
              OutlinedButton.icon(
                onPressed: () => ShulePdfService.printDocument(
                  name: 'Fee_Defaulters_Ledger.pdf',
                  build: () => ShulePdfService.buildClassRegisterPdf(
                    title: 'Fee Balance & Defaulters Report',
                    learners: defaulters,
                    attendanceOf: widget.workspace.attendanceFor,
                  ),
                ),
                icon: const Icon(Icons.print_rounded, size: 18),
                label: const Text('Print defaulters PDF'),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        const SectionHead(title: 'Outstanding by class', trailing: 'Form 1–4'),
        const SizedBox(height: Space.sm),
        ShuleGlassCard(
          child: Column(
            children: [
              for (final entry in byClass.entries)
                FactRow(label: entry.key, value: formatTzs(entry.value)),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        SectionHead(title: 'Global balances', trailing: 'Top ${defaulters.take(8).length} of ${defaulters.length}'),
        const SizedBox(height: Space.sm),
        ShuleGlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < defaulters.take(8).length; i++) ...[
                Builder(
                  builder: (context) {
                    final learner = defaulters[i];
                    return InkWell(
                      onTap: () => showLearnerDetail(
                        context: context,
                        workspace: widget.workspace,
                        learnerId: learner.id,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.md,
                          vertical: Space.md,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    learner.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontSize: 14.5),
                                  ),
                                  Text(
                                    '${learner.id} · ${learner.className} · Paid ${formatTzs(widget.workspace.paidFor(learner))}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: Space.sm),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  formatTzs(learner.balance),
                                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                        color: tokens.ink,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                ),
                                Text('Tap to pay', style: Theme.of(context).textTheme.labelSmall),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                if (i < defaulters.take(8).length - 1)
                  Divider(height: 1, thickness: 1, color: tokens.border),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionHead(
          title: 'Payment ledger',
          trailing: '${filteredTx.length} of ${widget.workspace.transactions.length}',
        ),
        const SizedBox(height: Space.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final status in const ['All', 'Verified', 'Pending', 'Disputed']) ...[
                ChoicePill(
                  label: status,
                  selected: _ledgerFilter == status,
                  onSelected: () => setState(() => _ledgerFilter = status),
                ),
                const SizedBox(width: Space.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.sm),
        for (final tx in filteredTx.take(15)) ...[
          ShuleGlassCard(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const ShuleGlyph(icon: Icons.receipt_long_rounded, size: 38),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tx.studentName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            '${tx.controlNumber} · ${tx.paymentMethod} · ${tx.recordedBy}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatTzs(tx.amount),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: tx.status == 'Disputed' ? tokens.danger : tokens.success,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.xs),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(
                      label: tx.status,
                      background: tx.status == 'Verified'
                          ? tokens.success.withValues(alpha: 0.14)
                          : tx.status == 'Disputed'
                              ? tokens.danger.withValues(alpha: 0.14)
                              : tokens.warning.withValues(alpha: 0.16),
                      foreground: tx.status == 'Verified'
                          ? tokens.success
                          : tx.status == 'Disputed'
                              ? tokens.danger
                              : tokens.warning,
                    ),
                    Text(tx.dateLabel, style: Theme.of(context).textTheme.labelSmall),
                    if (tx.status != 'Verified')
                      TextButton(
                        onPressed: () => widget.workspace.setTransactionStatus(tx.id, 'Verified'),
                        child: const Text('Verify'),
                      ),
                    if (tx.status != 'Disputed')
                      TextButton(
                        onPressed: () => widget.workspace.setTransactionStatus(tx.id, 'Disputed'),
                        child: const Text('Dispute'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
        ],
        const SizedBox(height: Space.lg),
        SectionHead(
          title: 'Petty cash & expenses',
          trailing: '${widget.workspace.pettyCash.length} entries',
        ),
        const SizedBox(height: Space.sm),
        for (final exp in widget.workspace.pettyCash.take(6)) ...[
          ShuleGlassCard(
            padding: const EdgeInsets.all(Space.md),
            child: Row(
              children: [
                const ShuleGlyph(icon: Icons.payments_outlined, size: 38),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(exp.description, style: Theme.of(context).textTheme.titleSmall),
                      Text(
                        '${exp.department} · ${exp.category} · ${exp.status} · ${exp.dateLabel}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  formatTzs(exp.amount),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: tokens.blueInk,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
        ],
      ],
    );
  }

  Widget _buildAcademics(BuildContext context, ShuleTokens tokens) {
    final activeClass = _selectedClass == 'All' ? 'Form 4' : _selectedClass;
    final classLearners = widget.workspace.learners
        .where((l) => l.className == activeClass)
        .toList()
      ..sort(
        (a, b) => widget.workspace
            .resultFor(b.id)
            .average
            .compareTo(widget.workspace.resultFor(a.id).average),
      );
    final divOne =
        classLearners.where((l) => widget.workspace.resultFor(l.id).division == 'Division I').length;
    final classAvg = classLearners.isEmpty
        ? 0.0
        : classLearners
                .map((l) => widget.workspace.resultFor(l.id).average)
                .reduce((a, b) => a + b) /
            classLearners.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _classBar(),
        const SizedBox(height: Space.md),
        ShuleGlassCard(
          glowCorner: true,
          child: Row(
            children: [
              Expanded(
                child: MetricBlock(
                  value: '${classAvg.toStringAsFixed(1)}%',
                  label: '$activeClass avg',
                ),
              ),
              Expanded(
                child: MetricBlock(
                  value: '$divOne',
                  label: 'Division I',
                ),
              ),
              Expanded(
                child: MetricBlock(
                  value: '${classLearners.length}',
                  label: 'Candidates',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionHead(title: '$activeClass NECTA Ranking', trailing: 'Tap for report card'),
        const SizedBox(height: Space.sm),
        for (var i = 0; i < classLearners.length; i++) ...[
          Builder(
            builder: (context) {
              final learner = classLearners[i];
              final res = widget.workspace.resultFor(learner.id);
              return ShuleGlassCard(
                padding: const EdgeInsets.all(Space.md),
                onTap: () => showLearnerDetail(
                  context: context,
                  workspace: widget.workspace,
                  learnerId: learner.id,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tokens.blueWash,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(
                        '#${i + 1}',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: tokens.blueInk,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            learner.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15),
                          ),
                          Text(
                            '${res.division} · ${res.points} pts · Avg ${res.average.toStringAsFixed(1)}%',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Print ${learner.name} report card',
                      onPressed: () => ShulePdfService.printDocument(
                        name: 'ReportCard_${learner.id}.pdf',
                        build: () => ShulePdfService.buildReportCardPdf(
                          learner: learner,
                          scores: widget.workspace.scoresFor(learner.id),
                          result: res,
                        ),
                      ),
                      icon: Icon(Icons.print_rounded, color: tokens.blueInk),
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
  }

  Widget _buildTimetable(BuildContext context, ShuleTokens tokens) {
    final activeClass = _selectedClass == 'All' ? 'Form 4' : _selectedClass;
    final lessons = sampleTimetable[_selectedDay] ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _classBar()),
            IconButton(
              tooltip: 'Print class timetable PDF',
              onPressed: () => ShulePdfService.printDocument(
                name: 'Timetable_${activeClass.replaceAll(' ', '_')}.pdf',
                build: () => ShulePdfService.buildTimetablePdf(
                  className: activeClass,
                  stream: 'A',
                ),
              ),
              icon: Icon(Icons.print_rounded, color: tokens.blueInk),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final day in sampleTimetable.keys) ...[
                ChoicePill(
                  label: day.substring(0, 3),
                  selected: _selectedDay == day,
                  onSelected: () => setState(() => _selectedDay = day),
                ),
                const SizedBox(width: Space.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionHead(title: '$activeClass · $_selectedDay', trailing: '${lessons.length} periods'),
        const SizedBox(height: Space.sm),
        for (final lesson in lessons) ...[
          ShuleGlassCard(
            padding: const EdgeInsets.all(Space.md),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: tokens.blueWash,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    lesson.time,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: tokens.blueInk,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lesson.subject, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15)),
                      Text(lesson.teacher, style: Theme.of(context).textTheme.bodySmall),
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
  }
}

class _AttendanceTile extends StatelessWidget {
  const _AttendanceTile({
    required this.learner,
    required this.status,
    required this.onStatus,
  });

  final Learner learner;
  final String status;
  final ValueChanged<String> onStatus;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return ShuleGlassCard(
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  learner.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14.5),
                ),
                Text(
                  '${learner.id} · ${learner.className} · ${learner.type}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in const [
                ('Present', 'P'),
                ('Late', 'L'),
                ('Absent', 'A'),
              ]) ...[
                GestureDetector(
                  onTap: () => onStatus(item.$1),
                  child: Container(
                    width: 34,
                    height: 34,
                    margin: const EdgeInsets.only(left: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: status == item.$1
                          ? (item.$1 == 'Present'
                              ? tokens.primary
                              : item.$1 == 'Late'
                                  ? tokens.warning
                                  : tokens.danger)
                          : tokens.innerSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: status == item.$1 ? Colors.transparent : tokens.border,
                      ),
                    ),
                    child: Text(
                      item.$2,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: status == item.$1 ? Colors.white : tokens.inkMuted,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
