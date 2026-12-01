/// Daily Operations Hub — mirrors Attendance, Finance (with ClickPesa ledger,
/// Verify/Dispute controls, Outstanding by Class & Petty Cash Expenses),
/// Academics (NECTA CSEE), and Timetable from `shule-direct-pro.vercel.app`.
library;

import 'package:flutter/material.dart';

import '../app/session.dart';
import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../data/sample_timetable.dart';
import '../design/card_art.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../format.dart';
import '../services/device_services.dart';
import 'learner_detail.dart';
import 'library.dart';
import 'teacher_desk.dart';

enum SchoolDayTab { attendance, finance, academics, library, duties, timetable }

class SchoolDayScreen extends StatefulWidget {
  const SchoolDayScreen({
    super.key,
    required this.session,
    required this.workspace,
    this.initialTab = SchoolDayTab.attendance,
    this.onOpenAi,
  });

  final AppSession session;
  final SchoolWorkspace workspace;
  final SchoolDayTab initialTab;
  final VoidCallback? onOpenAi;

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
          if (access.canViewAcademics) (SchoolDayTab.library, 'Maktaba'),
          if (access.canViewAcademics) (SchoolDayTab.duties, 'Duties'),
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
              '${widget.workspace.identity.shortName} · ${SchoolProfile.termLabel}',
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
              SchoolDayTab.library => MaktabaView(
                  workspace: widget.workspace,
                  onOpenAi: widget.onOpenAi,
                ),
              SchoolDayTab.duties => TeacherDeskView(
                  workspace: widget.workspace,
                  onJumpToAcademics: (className, subject) {
                    setState(() {
                      _selectedClass = className;
                      _tab = SchoolDayTab.academics;
                    });
                    if (subject != null) {
                      final classLearners = widget.workspace.learners
                          .where((l) => l.className == className)
                          .toList();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        _openMarkEntrySheet(
                          context,
                          className,
                          classLearners,
                          initialSubject: subject,
                        );
                      });
                    }
                  },
                  onJumpToAttendance: (className) {
                    setState(() {
                      _selectedClass = className;
                      _tab = SchoolDayTab.attendance;
                    });
                  },
                ),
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

  void _openMarkEntrySheet(
    BuildContext context,
    String activeClass,
    List<Learner> classLearners, {
    String? initialSubject,
  }) {
    if (classLearners.isEmpty) return;
    final tokens = ShuleTokens.of(context);
    var selectedLearner = classLearners.first;
    var selectedSubject =
        (initialSubject != null && NectaGrading.subjects.contains(initialSubject))
            ? initialSubject
            : NectaGrading.subjects.first;
    final initialScore =
        widget.workspace.scoresFor(selectedLearner.id)[selectedSubject] ?? 72;
    final scoreCtrl = TextEditingController(text: '$initialScore');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final parsed = int.tryParse(scoreCtrl.text.trim());
          final validScore = parsed != null ? parsed.clamp(0, 100) : null;
          final liveGrade =
              validScore != null ? NectaGrading.gradeLetter(validScore) : '–';
          return Container(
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
                  Text(
                    'Enter $activeClass Marks',
                    style: Theme.of(ctx).textTheme.headlineSmall,
                  ),
                  Text(
                    '${widget.workspace.activeTerm} · ${widget.workspace.activeExamType} ${widget.workspace.activeAcademicYear} · Syncs live to Web & Mobile',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Space.md),
                  Text('Learner', style: Theme.of(ctx).textTheme.labelMedium),
                  const SizedBox(height: Space.xs),
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: classLearners.length,
                      separatorBuilder: (_, __) => const SizedBox(width: Space.xs),
                      itemBuilder: (_, idx) {
                        final l = classLearners[idx];
                        return ChoicePill(
                          label: l.name,
                          compact: true,
                          selected: selectedLearner.id == l.id,
                          onSelected: () {
                            final existing =
                                widget.workspace.scoresFor(l.id)[selectedSubject];
                            setModalState(() {
                              selectedLearner = l;
                              if (existing != null) {
                                scoreCtrl.text = '$existing';
                              }
                            });
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Text('Subject', style: Theme.of(ctx).textTheme.labelMedium),
                  const SizedBox(height: Space.xs),
                  Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      for (final subject in NectaGrading.subjects)
                        ChoicePill(
                          label: subject,
                          compact: true,
                          selected: selectedSubject == subject,
                          onSelected: () {
                            final existing = widget.workspace
                                .scoresFor(selectedLearner.id)[subject];
                            setModalState(() {
                              selectedSubject = subject;
                              if (existing != null) {
                                scoreCtrl.text = '$existing';
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: scoreCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setModalState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Score (0 – 100)',
                            suffixText: '%',
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Container(
                        width: 64,
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tokens.blueWash,
                          borderRadius: BorderRadius.circular(Corners.field),
                          border: Border.all(color: tokens.primary.withValues(alpha: 0.3)),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              liveGrade,
                              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                                    color: tokens.blueInk,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            Text('NECTA', style: Theme.of(ctx).textTheme.labelSmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  FilledButton.icon(
                    onPressed: validScore == null
                        ? null
                        : () {
                            widget.workspace.updateScore(
                              selectedLearner.id,
                              selectedSubject,
                              validScore,
                            );
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Saved ${selectedLearner.name} · $selectedSubject $validScore% ($liveGrade)',
                                ),
                              ),
                            );
                          },
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: const Text('Save Score'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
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
    final divCounts = widget.workspace.divisionCountsFor(activeClass);
    final divOne = divCounts['I'] ?? 0;
    final passedCount = classLearners.length - (divCounts['0'] ?? 0);
    final passRate = classLearners.isEmpty
        ? 0.0
        : (passedCount / classLearners.length) * 100;
    final classGpa = widget.workspace.classGpaFor(activeClass);
    final gpaLetter = classGpa <= 0
        ? '–'
        : classGpa <= 1.6
            ? 'A'
            : classGpa <= 2.6
                ? 'B'
                : classGpa <= 3.6
                    ? 'C'
                    : classGpa <= 4.6
                        ? 'D'
                        : 'F';
    final session = widget.workspace.activeExamSession;
    final statusLabel = switch (session.status) {
      'published' => 'Published',
      'locked' => 'Locked',
      _ => 'Open Entry',
    };
    final statusColor = switch (session.status) {
      'published' => tokens.success,
      'locked' => tokens.warning,
      _ => tokens.primary,
    };
    final canManageExam =
        widget.workspace.isActualAdmin || widget.workspace.access.canManageStaff;
    final canEnterMarks =
        widget.workspace.access.canViewAcademics &&
        (!widget.workspace.isActiveExamLocked || widget.workspace.isActualAdmin);
    final subjectStats = widget.workspace.subjectPerformanceFor(activeClass);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _classBar(),
        const SizedBox(height: Space.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final term in const ['Term 1', 'Term 2', 'Term 3']) ...[
                ChoicePill(
                  label: term,
                  compact: true,
                  selected: widget.workspace.activeTerm == term,
                  onSelected: () => widget.workspace.setActiveExam(
                    term: term,
                    examType: widget.workspace.activeExamType,
                  ),
                ),
                const SizedBox(width: Space.xs),
              ],
              const SizedBox(width: Space.xs),
              for (final exam in const ['Mid-Term', 'Terminal', 'Annual', 'Mock']) ...[
                ChoicePill(
                  label: exam,
                  compact: true,
                  selected: widget.workspace.activeExamType == exam,
                  onSelected: () => widget.workspace.setActiveExam(
                    term: widget.workspace.activeTerm,
                    examType: exam,
                  ),
                ),
                const SizedBox(width: Space.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        ShuleArtSurface(
          motif: CardArtMotif.ribbon,
          child: ShuleGlassCard(
            glowCorner: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const ExcludeSemantics(child: ShuleVectorTrophy(size: 38)),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        '${widget.workspace.activeTerm} · ${widget.workspace.activeExamType} ${widget.workspace.activeAcademicYear}',
                        style: Theme.of(context).textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    StatusPill(
                      label: statusLabel,
                      background: statusColor.withValues(alpha: 0.14),
                      foreground: statusColor,
                    ),
                  ],
                ),
              const SizedBox(height: Space.sm),
              Row(
                children: [
                  Expanded(
                    child: MetricBlock(
                      value: classGpa > 0 ? classGpa.toStringAsFixed(4) : '0.0000',
                      label: '$activeClass GPA',
                      caption: 'Grade $gpaLetter · NECTA',
                    ),
                  ),
                  Expanded(
                    child: MetricBlock(
                      value: '$divOne',
                      label: 'Division I',
                      caption: 'of ${classLearners.length} candidates',
                    ),
                  ),
                  Expanded(
                    child: MetricBlock(
                      value: '${passRate.toStringAsFixed(1)}%',
                      label: 'Pass rate',
                      caption: 'Div I–IV',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.sm),
              Text(
                'Divisions · I: ${divCounts['I']}  ·  II: ${divCounts['II']}  ·  III: ${divCounts['III']}  ·  IV: ${divCounts['IV']}  ·  0: ${divCounts['0']}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.inkMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  if (canEnterMarks)
                    FilledButton.icon(
                      onPressed: () =>
                          _openMarkEntrySheet(context, activeClass, classLearners),
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('Enter Marks'),
                    ),
                  if (canManageExam && session.status == 'open_entry')
                    OutlinedButton.icon(
                      onPressed: () {
                        widget.workspace.publishActiveExamSession();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Published ${widget.workspace.activeTerm} ${widget.workspace.activeExamType} results.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.publish_rounded, size: 18),
                      label: const Text('Publish Results'),
                    ),
                  if (canManageExam && session.status == 'published')
                    OutlinedButton.icon(
                      onPressed: () {
                        widget.workspace.publishActiveExamSession(lock: true);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Exam session locked.')),
                        );
                      },
                      icon: const Icon(Icons.lock_outline_rounded, size: 18),
                      label: const Text('Lock Marks'),
                    ),
                  if (canManageExam && session.status != 'open_entry')
                    TextButton.icon(
                      onPressed: () => widget.workspace.reopenActiveExamSession(),
                      icon: const Icon(Icons.lock_open_rounded, size: 16),
                      label: const Text('Reopen Entry'),
                    ),
                ],
              ),
            ],
          ),
        ),
        ),
        if (subjectStats.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          SectionHead(
            title: 'Subject Performance',
            trailing: '${subjectStats.length} subjects',
          ),
          const SizedBox(height: Space.sm),
          SizedBox(
            height: 98,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: subjectStats.length,
              separatorBuilder: (_, __) => const SizedBox(width: Space.sm),
              itemBuilder: (context, idx) {
                final stat = subjectStats[idx];
                return SizedBox(
                  width: 168,
                  child: ShuleGlassCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.md,
                      vertical: Space.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          stat.subject,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${stat.average.toStringAsFixed(1)}%',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: tokens.blueWash,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                stat.grade,
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: tokens.blueInk,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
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
