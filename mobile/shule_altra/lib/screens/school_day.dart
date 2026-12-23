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
  String _selectedClass = SchoolProfile.classTiers.last;
  String _selectedStream = 'A';
  String _selectedDay = 'Monday';
  String _ledgerFilter = 'All';
  String _attendanceQuery = '';
  String _attendanceStream = 'All';
  String _attendanceStatusFilter = 'All';
  String _attendanceSession = 'Morning 07:30';
  bool _myTimetableOnly = false;
  final TextEditingController _attendanceSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }

  @override
  void dispose() {
    _attendanceSearchCtrl.dispose();
    super.dispose();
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
    // Newest class first, following the school's active level tiers.
    final classes = includeAll
        ? <String>['All', ...SchoolProfile.classTiers.reversed]
        : <String>[...SchoolProfile.classTiers.reversed];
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
    final w = widget.workspace;
    final availableStreams = <String>{
      'A',
      'B',
      'C',
      for (final l in w.learners)
        if (l.stream.trim().isNotEmpty) l.stream.trim(),
    }.toList()
      ..sort();
    final classLearners = (activeClass == 'All'
            ? w.learners
            : w.learners.where((l) => l.className == activeClass))
        .where((l) {
      if (_attendanceStream != 'All' && l.stream != _attendanceStream) {
        return false;
      }
      if (_attendanceStatusFilter == 'Truants') {
        if (!w.isTruant(l.id)) return false;
      } else if (_attendanceStatusFilter != 'All' &&
          w.attendanceFor(l.id, session: _attendanceSession) !=
              _attendanceStatusFilter) {
        return false;
      }
      if (_attendanceQuery.isNotEmpty) {
        final q = _attendanceQuery.toLowerCase();
        if (!l.name.toLowerCase().contains(q) && !l.id.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
    final sessionRate = w.attendanceRateFor(_attendanceSession);
    final sessionPresent = w.presentCountFor(_attendanceSession);
    final sessionAbsent = w.absentCountFor(_attendanceSession);
    final sessionLate = w.lateCountFor(_attendanceSession);
    final truants = w.truantCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShuleArtSurface(
          motif: CardArtMotif.orbits,
          child: ShuleGlassCard(
            glowCorner: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final sess in SchoolWorkspace.attendanceSessions) ...[
                        ChoicePill(
                          label: sess,
                          compact: true,
                          selected: _attendanceSession == sess,
                          onSelected: () => setState(() => _attendanceSession = sess),
                        ),
                        const SizedBox(width: Space.xs),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: MetricBlock(
                        value: '${sessionRate.toStringAsFixed(1)}%',
                        label: 'Presence',
                        caption: _attendanceSession.split(' ').first,
                      ),
                    ),
                    Expanded(
                      child: MetricBlock(
                        value: '$sessionPresent',
                        label: 'Present',
                      ),
                    ),
                    Expanded(
                      child: MetricBlock(
                        value: '$sessionAbsent',
                        label: 'Absent',
                        caption: '$sessionLate late',
                      ),
                    ),
                  ],
                ),
                if (truants > 0) ...[
                  const SizedBox(height: Space.sm),
                  InkWell(
                    borderRadius: BorderRadius.circular(Corners.field),
                    onTap: () => setState(() {
                      _attendanceStatusFilter =
                          _attendanceStatusFilter == 'Truants' ? 'All' : 'Truants';
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 8),
                      decoration: BoxDecoration(
                        color: tokens.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(Corners.field),
                        border: Border.all(color: tokens.warning.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, size: 18, color: tokens.warning),
                          const SizedBox(width: Space.xs),
                          Expanded(
                            child: Text(
                              '$truants truancy alert(s) (Mkwepa Vipindi): Present in Morning, Absent in Afternoon/Prep',
                              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: tokens.warning,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          Text(
                            _attendanceStatusFilter == 'Truants' ? 'Showing' : 'Filter',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: tokens.warning,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        w.markClassPresent(
                          activeClass,
                          session: _attendanceSession,
                          stream: _attendanceStream,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Marked $activeClass${_attendanceStream != 'All' ? ' Stream $_attendanceStream' : ''} present ($_attendanceSession).',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.done_all_rounded, size: 18),
                      label: Text('Mark $activeClass present'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => showShulePdfActionSheet(
                        context: context,
                        title: '$activeClass Attendance Sheet',
                        subtitle: '$_attendanceSession · ${classLearners.length} learners',
                        onShare: () => ShulePdfService.shareDocument(
                          name: 'Attendance_${activeClass.replaceAll(' ', '_')}.pdf',
                          build: () => ShulePdfService.buildClassRegisterPdf(
                            title: '$activeClass Attendance ($_attendanceSession)',
                            learners: classLearners,
                            attendanceOf: (id) => w.attendanceFor(id, session: _attendanceSession),
                          ),
                        ),
                        onPrint: () => ShulePdfService.printDocument(
                          name: 'Attendance_${activeClass.replaceAll(' ', '_')}.pdf',
                          build: () => ShulePdfService.buildClassRegisterPdf(
                            title: '$activeClass Attendance ($_attendanceSession)',
                            learners: classLearners,
                            attendanceOf: (id) => w.attendanceFor(id, session: _attendanceSession),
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
        TextField(
          controller: _attendanceSearchCtrl,
          onChanged: (v) => setState(() => _attendanceQuery = v.trim()),
          decoration: InputDecoration(
            hintText: 'Search learner name or admission ID (500+ ready)…',
            prefixIcon: Icon(Icons.search_rounded, color: tokens.inkMuted),
            suffixIcon: _attendanceQuery.isNotEmpty
                ? IconButton(
                    tooltip: 'Clear',
                    onPressed: () {
                      _attendanceSearchCtrl.clear();
                      setState(() => _attendanceQuery = '');
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  )
                : null,
          ),
        ),
        const SizedBox(height: Space.sm),
        _classBar(includeAll: true),
        const SizedBox(height: Space.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final st in <String>['All', ...availableStreams]) ...[
                ChoicePill(
                  label: st == 'All' ? 'All Streams' : 'Stream $st',
                  compact: true,
                  selected: _attendanceStream == st,
                  onSelected: () => setState(() => _attendanceStream = st),
                ),
                const SizedBox(width: Space.xs),
              ],
              const SizedBox(width: Space.xs),
              for (final status in const ['All', 'Truants', 'Absent', 'Late', 'Present']) ...[
                ChoicePill(
                  label: status == 'All'
                      ? 'All Status'
                      : (status == 'Truants' ? 'Mkwepa ($truants)' : status),
                  compact: true,
                  selected: _attendanceStatusFilter == status,
                  onSelected: () => setState(() => _attendanceStatusFilter = status),
                ),
                const SizedBox(width: Space.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionHead(
          title: '$activeClass Roll Call',
          trailing: '${classLearners.length} learners · ${_attendanceSession.split(' ').first}',
        ),
        const SizedBox(height: Space.sm),
        if (classLearners.isEmpty)
          ShuleGlassCard(
            child: Text(
              'No learners match this roll call filter.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          )
        else
          for (final learner in classLearners) ...[
            _AttendanceTile(
              learner: learner,
              status: w.attendanceFor(learner.id, session: _attendanceSession),
              morningStatus: w.attendanceFor(learner.id, session: 'Morning 07:30'),
              afternoonStatus: w.attendanceFor(learner.id, session: 'Afternoon 14:00'),
              eveningStatus: w.attendanceFor(learner.id, session: 'Evening Prep'),
              isTruant: w.isTruant(learner.id),
              onStatus: (next) => w.setAttendance(
                learner.id,
                next,
                session: _attendanceSession,
              ),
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
                onPressed: () => showShulePdfActionSheet(
                  context: context,
                  title: 'Fee Defaulters Ledger',
                  subtitle: '${defaulters.length} learners with open balances',
                  onShare: () => ShulePdfService.shareDocument(
                    name: 'Fee_Defaulters_Ledger.pdf',
                    build: () => ShulePdfService.buildClassRegisterPdf(
                      title: 'Fee Balance & Defaulters Report',
                      learners: defaulters,
                      attendanceOf: widget.workspace.attendanceFor,
                    ),
                  ),
                  onPrint: () => ShulePdfService.printDocument(
                    name: 'Fee_Defaulters_Ledger.pdf',
                    build: () => ShulePdfService.buildClassRegisterPdf(
                      title: 'Fee Balance & Defaulters Report',
                      learners: defaulters,
                      attendanceOf: widget.workspace.attendanceFor,
                    ),
                  ),
                ),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Share / Print defaulters PDF'),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        SectionHead(title: 'Outstanding by class', trailing: SchoolProfile.classSpan),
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

  /// Parses pasted Excel / CSV / TSV rows (`ALT-2026-001, 78` or `FARAJA SHAYO\t84`)
  /// against [classLearners] so teachers can import 500+ marks in one tap.
  Map<String, int> _parseSpreadsheetMarks(String raw, List<Learner> classLearners) {
    final byId = <String, Learner>{
      for (final l in classLearners) l.id.toUpperCase(): l,
    };
    final result = <String, int>{};
    for (final line in raw.split(RegExp(r'\r?\n'))) {
      final clean = line.trim();
      if (clean.isEmpty) continue;
      final parts = clean.split(RegExp(r'[,;\t]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      if (parts.length < 2) continue;
      final scoreVal = int.tryParse(parts.last.replaceAll('%', '').trim());
      if (scoreVal == null) continue;
      final key = parts.first.toUpperCase();
      Learner? matched = byId[key];
      if (matched == null) {
        for (final l in classLearners) {
          if (l.name.toUpperCase().contains(key) || l.id.toUpperCase() == key) {
            matched = l;
            break;
          }
        }
      }
      if (matched != null) {
        result[matched.id] = scoreVal.clamp(0, 100);
      }
    }
    return result;
  }

  void _openMarkEntrySheet(
    BuildContext context,
    String activeClass,
    List<Learner> classLearners, {
    String? initialSubject,
  }) {
    if (classLearners.isEmpty) return;
    final tokens = ShuleTokens.of(context);
    final allowedSubjects = widget.workspace.allowedTeacherSubjects;
    final defaultSubject = (initialSubject != null &&
            NectaGrading.subjects.contains(initialSubject) &&
            allowedSubjects.contains(initialSubject))
        ? initialSubject
        : (allowedSubjects.isNotEmpty ? allowedSubjects.first : NectaGrading.subjects.first);

    var selectedSubject = defaultSubject;
    var mode = 'roster'; // 'roster' | 'excel'
    var streamFilter = 'All';
    var search = '';
    final searchCtrl = TextEditingController();
    final csvCtrl = TextEditingController();
    final pendingEdits = <String, int>{};
    final rowControllers = <String, TextEditingController>{};

    TextEditingController controllerFor(String learnerId, String subject) {
      final key = '$learnerId|$subject';
      return rowControllers.putIfAbsent(key, () {
        final existing = pendingEdits[learnerId] ??
            widget.workspace.scoresFor(learnerId)[subject];
        return TextEditingController(text: existing != null ? '$existing' : '');
      });
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isAcademic = widget.workspace.isAcademicMaster;
          final filteredLearners = classLearners.where((l) {
            if (streamFilter != 'All' && l.stream != streamFilter) return false;
            if (search.isNotEmpty) {
              final q = search.toLowerCase();
              if (!l.name.toLowerCase().contains(q) &&
                  !l.id.toLowerCase().contains(q)) {
                return false;
              }
            }
            return true;
          }).toList();
          final parsedCsv = mode == 'excel'
              ? _parseSpreadsheetMarks(csvCtrl.text, classLearners)
              : const <String, int>{};

          return Container(
            height: MediaQuery.sizeOf(ctx).height * 0.88,
            decoration: BoxDecoration(
              color: tokens.canvas,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
              border: Border.all(color: tokens.border),
            ),
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              MediaQuery.of(ctx).viewInsets.bottom + Space.md,
            ),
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
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$activeClass Gradebook (${classLearners.length})',
                            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Text(
                            '${widget.workspace.activeTerm} · ${widget.workspace.activeExamType} · ${isAcademic ? 'Academic Master (All Subjects)' : 'Subject Teacher Scope'}',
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
                // Mode switch: Fast Vertical 500+ Roster vs Excel/CSV Paste
                Row(
                  children: [
                    ChoicePill(
                      label: 'Roster List (Swipe)',
                      compact: true,
                      selected: mode == 'roster',
                      onSelected: () => setModalState(() => mode = 'roster'),
                    ),
                    const SizedBox(width: Space.xs),
                    ChoicePill(
                      label: 'Excel / CSV Import',
                      compact: true,
                      selected: mode == 'excel',
                      onSelected: () => setModalState(() => mode = 'excel'),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                // Subject selector respecting Subject Teacher vs Academic Master permissions
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: NectaGrading.subjects.length,
                    separatorBuilder: (_, __) => const SizedBox(width: Space.xs),
                    itemBuilder: (_, idx) {
                      final subj = NectaGrading.subjects[idx];
                      final allowed = widget.workspace.canEditSubjectFor(activeClass, subj);
                      return Opacity(
                        opacity: allowed ? 1.0 : 0.45,
                        child: ChoicePill(
                          label: allowed ? subj : '$subj (Locked)',
                          compact: true,
                          selected: selectedSubject == subj,
                          onSelected: () {
                            if (!allowed) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Only $subj subject teacher or Academic Master can edit $subj marks.',
                                  ),
                                ),
                              );
                              return;
                            }
                            setModalState(() {
                              selectedSubject = subj;
                              pendingEdits.clear();
                              rowControllers.clear();
                            });
                          },
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: Space.sm),
                if (mode == 'roster') ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchCtrl,
                          onChanged: (v) => setModalState(() => search = v.trim()),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Search learner or ALT-2026-…',
                            prefixIcon: Icon(Icons.search_rounded, size: 18, color: tokens.inkMuted),
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.xs),
                      for (final st in const ['All', 'A', 'B']) ...[
                        ChoicePill(
                          label: st,
                          compact: true,
                          selected: streamFilter == st,
                          onSelected: () => setModalState(() => streamFilter = st),
                        ),
                        if (st != 'B') const SizedBox(width: 4),
                      ],
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  Expanded(
                    child: ListView.separated(
                      itemCount: filteredLearners.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, idx) {
                        final learner = filteredLearners[idx];
                        final ctrl = controllerFor(learner.id, selectedSubject);
                        final val = int.tryParse(ctrl.text.trim());
                        final valid = val?.clamp(0, 100);
                        final grade = valid != null ? NectaGrading.gradeLetter(valid) : '–';

                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.md,
                            vertical: Space.xs,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(Corners.field),
                            border: Border.all(
                              color: pendingEdits.containsKey(learner.id)
                                  ? tokens.primary
                                  : tokens.border,
                            ),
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
                                      style: Theme.of(ctx).textTheme.titleSmall,
                                    ),
                                    Text(
                                      '${learner.id} · Stream ${learner.stream}',
                                      style: Theme.of(ctx).textTheme.labelSmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: Space.sm),
                              SizedBox(
                                width: 66,
                                child: TextField(
                                  controller: ctrl,
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.center,
                                  onChanged: (raw) {
                                    final parsed = int.tryParse(raw.trim());
                                    setModalState(() {
                                      if (parsed != null) {
                                        pendingEdits[learner.id] = parsed.clamp(0, 100);
                                      }
                                    });
                                  },
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    hintText: '0-100',
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: Space.xs),
                              Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: tokens.blueWash,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  grade,
                                  style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                                        color: tokens.blueInk,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  FilledButton.icon(
                    onPressed: pendingEdits.isEmpty
                        ? null
                        : () {
                            final saved = widget.workspace.bulkUpdateScores(
                              subject: selectedSubject,
                              scoresByLearnerId: pendingEdits,
                            );
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Saved $saved $selectedSubject marks ($activeClass) — synced live!',
                                ),
                              ),
                            );
                          },
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: Text(
                      pendingEdits.isEmpty
                          ? 'Edit scores above to save'
                          : 'Save ${pendingEdits.length} $selectedSubject Marks',
                    ),
                  ),
                ] else ...[
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Paste columns directly from Excel or Google Sheets (Admission ID or Student Name, followed by Score 0–100):',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                          const SizedBox(height: Space.xs),
                          TextField(
                            controller: csvCtrl,
                            maxLines: 8,
                            onChanged: (_) => setModalState(() {}),
                            decoration: InputDecoration(
                              hintText:
                                  '${classLearners.first.id}, 82\n${classLearners.length > 1 ? classLearners[1].id : 'ALT-2026-002'}, 74',
                            ),
                          ),
                          const SizedBox(height: Space.sm),
                          ShuleGlassCard(
                            padding: const EdgeInsets.all(Space.md),
                            child: Row(
                              children: [
                                Icon(Icons.table_chart_outlined, color: tokens.primary),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: Text(
                                    parsedCsv.isEmpty
                                        ? 'Paste Excel/CSV lines above to preview matched learners.'
                                        : '${parsedCsv.length} learners matched for $selectedSubject ($activeClass). Ready to import.',
                                    style: Theme.of(ctx).textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  FilledButton.icon(
                    onPressed: parsedCsv.isEmpty
                        ? null
                        : () {
                            final saved = widget.workspace.bulkUpdateScores(
                              subject: selectedSubject,
                              scoresByLearnerId: parsedCsv,
                            );
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Imported $saved $selectedSubject marks from Excel/CSV!',
                                ),
                              ),
                            );
                          },
                    icon: const Icon(Icons.upload_rounded, size: 18),
                    label: Text(
                      parsedCsv.isEmpty
                          ? 'Import Excel / CSV Marks'
                          : 'Import ${parsedCsv.length} Matched Marks',
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAcademics(BuildContext context, ShuleTokens tokens) {
    final activeClass = _selectedClass == 'All' ? SchoolProfile.classTiers.last : _selectedClass;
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
                      label: const Text('Enter / Import Marks'),
                    ),
                  if (widget.workspace.activeStaff.role == 'TEACHER')
                    ChoicePill(
                      label: widget.workspace.isAcademicMaster
                          ? 'Academic Master (All)'
                          : 'Subject Teacher (Mine)',
                      compact: true,
                      selected: widget.workspace.isAcademicMaster,
                      onSelected: () => widget.workspace.setTeacherAcademicMasterMode(
                        !widget.workspace.isAcademicMaster,
                      ),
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

  void _openTimetableExportSheet(BuildContext context, String activeClass) {
    final tokens = ShuleTokens.of(context);
    final w = widget.workspace;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
          border: Border.all(color: tokens.border),
        ),
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
        child: SafeArea(
          top: false,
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
              Text('Timetable PDF (A4 Landscape)', style: Theme.of(ctx).textTheme.headlineSmall),
              Text(
                'Export either $activeClass Stream $_selectedStream OR the Whole-School Master Booklet (Forms 1–4 × Streams A–C).',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              GradientButton(
                label: 'Share / Save $activeClass $_selectedStream PDF',
                icon: Icons.share_rounded,
                onPressed: () {
                  Navigator.pop(ctx);
                  ShulePdfService.shareDocument(
                    name: 'Timetable_${activeClass.replaceAll(' ', '')}_$_selectedStream.pdf',
                    build: () => ShulePdfService.buildTimetablePdf(
                      className: activeClass,
                      stream: _selectedStream,
                      workspace: w,
                    ),
                  );
                },
              ),
              const SizedBox(height: Space.xs),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  ShulePdfService.printDocument(
                    name: 'Timetable_${activeClass.replaceAll(' ', '')}_$_selectedStream.pdf',
                    build: () => ShulePdfService.buildTimetablePdf(
                      className: activeClass,
                      stream: _selectedStream,
                      workspace: w,
                    ),
                  );
                },
                icon: const Icon(Icons.print_rounded, size: 18),
                label: Text('Print $activeClass Stream $_selectedStream (Landscape)'),
              ),
              const SizedBox(height: Space.md),
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.pop(ctx);
                  ShulePdfService.shareDocument(
                    name: 'WholeSchool_Master_Timetable.pdf',
                    build: () => ShulePdfService.buildWholeSchoolTimetablePdf(workspace: w),
                  );
                },
                icon: const Icon(Icons.table_chart_rounded, size: 18),
                label: const Text('Share Whole-School Master PDF (Forms 1–4 · A–C)'),
              ),
              const SizedBox(height: Space.xs),
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  ShulePdfService.printDocument(
                    name: 'WholeSchool_Master_Timetable.pdf',
                    build: () => ShulePdfService.buildWholeSchoolTimetablePdf(workspace: w),
                  );
                },
                icon: const Icon(Icons.print_outlined, size: 18),
                label: const Text('Print Whole-School Master Booklet (Landscape)'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openEditLessonSheet(
    BuildContext context,
    String activeClass, {
    int? editIndex,
    SampleLesson? existing,
  }) {
    final tokens = ShuleTokens.of(context);
    final w = widget.workspace;
    const presetTimes = <String>[
      '08:00 - 08:40',
      '08:40 - 09:20',
      '09:20 - 10:00',
      '10:20 - 11:00',
      '11:00 - 11:40',
      '11:40 - 12:20',
      '12:20 - 13:00',
      '14:00 - 14:40',
      '14:40 - 15:20',
    ];
    final timeCtrl = TextEditingController(
      text: existing?.time ?? '14:40 - 15:20',
    );
    var subject = (existing != null && NectaGrading.subjects.contains(existing.subject))
        ? existing.subject
        : NectaGrading.subjects.first;
    final defaultT = w.defaultTeacherForSubject(subject)?.fullName ?? w.activeStaff.fullName;
    final teacherCtrl = TextEditingController(
      text: existing?.teacher ?? defaultT,
    );
    final teachers = w.subjectTeachers;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final clash = w.teacherClashWarning(
            day: _selectedDay,
            time: timeCtrl.text,
            teacher: teacherCtrl.text,
            excludeClassName: activeClass,
            excludeStream: _selectedStream,
          );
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
                  Text(
                    editIndex != null ? 'Edit Timetable Period' : 'Add Timetable Period',
                    style: Theme.of(ctx).textTheme.headlineSmall,
                  ),
                  Text(
                    '$activeClass Stream $_selectedStream · $_selectedDay',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Space.md),
                  Text('Subject', style: Theme.of(ctx).textTheme.labelMedium),
                  const SizedBox(height: Space.xs),
                  Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      for (final s in NectaGrading.subjects)
                        ChoicePill(
                          label: s,
                          compact: true,
                          selected: subject == s,
                          onSelected: () => setModalState(() {
                            subject = s;
                            final matched = w.defaultTeacherForSubject(s);
                            if (matched != null) {
                              teacherCtrl.text = matched.fullName;
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  Text('Quick Time Slot', style: Theme.of(ctx).textTheme.labelMedium),
                  const SizedBox(height: Space.xs),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final t in presetTimes) ...[
                          ChoicePill(
                            label: t,
                            compact: true,
                            selected: timeCtrl.text.trim() == t,
                            onSelected: () => setModalState(() => timeCtrl.text = t),
                          ),
                          const SizedBox(width: Space.xs),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    controller: timeCtrl,
                    onChanged: (_) => setModalState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Period Time (e.g. 10:20 - 11:00)',
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Text('Assign Subject Teacher', style: Theme.of(ctx).textTheme.labelMedium),
                  const SizedBox(height: Space.xs),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final t in teachers.take(10)) ...[
                          ChoicePill(
                            label:
                                '${t.fullName.replaceFirst('MWL. ', '')}${t.subjectSpecialty.isNotEmpty ? ' (${t.subjectSpecialty})' : ''}',
                            compact: true,
                            selected: teacherCtrl.text.trim().toUpperCase() ==
                                t.fullName.toUpperCase(),
                            onSelected: () => setModalState(() => teacherCtrl.text = t.fullName),
                          ),
                          const SizedBox(width: Space.xs),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(
                    controller: teacherCtrl,
                    onChanged: (_) => setModalState(() {}),
                    decoration: const InputDecoration(labelText: 'Teacher Name'),
                  ),
                  if (clash != null) ...[
                    const SizedBox(height: Space.sm),
                    Notice(
                      tone: NoticeTone.caution,
                      title: 'Teacher double-booking warning',
                      body: clash,
                    ),
                  ],
                  const SizedBox(height: Space.md),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            if (timeCtrl.text.trim().isEmpty) return;
                            final slot = (
                              time: timeCtrl.text.trim(),
                              subject: subject,
                              teacher: teacherCtrl.text.trim().isNotEmpty
                                  ? teacherCtrl.text.trim()
                                  : w.activeStaff.fullName,
                            );
                            if (editIndex != null) {
                              w.updateTimetableLesson(
                                className: activeClass,
                                stream: _selectedStream,
                                day: _selectedDay,
                                index: editIndex,
                                updated: slot,
                              );
                            } else {
                              w.addTimetableLesson(
                                _selectedDay,
                                slot,
                                className: activeClass,
                                stream: _selectedStream,
                              );
                            }
                            Navigator.pop(ctx);
                          },
                          icon: Icon(
                            editIndex != null ? Icons.save_rounded : Icons.add_rounded,
                            size: 18,
                          ),
                          label: Text(editIndex != null ? 'Save Changes' : 'Add Period'),
                        ),
                      ),
                      if (editIndex != null) ...[
                        const SizedBox(width: Space.sm),
                        OutlinedButton.icon(
                          onPressed: () {
                            w.deleteTimetableLesson(
                              className: activeClass,
                              stream: _selectedStream,
                              day: _selectedDay,
                              index: editIndex,
                            );
                            Navigator.pop(ctx);
                          },
                          icon: Icon(Icons.delete_outline_rounded, size: 18, color: tokens.danger),
                          label: Text('Remove', style: TextStyle(color: tokens.danger)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTimetable(BuildContext context, ShuleTokens tokens) {
    final activeClass = _selectedClass == 'All' ? SchoolProfile.classTiers.last : _selectedClass;
    final allLessons = widget.workspace.lessonsForDay(
      _selectedDay,
      className: activeClass,
      stream: _selectedStream,
    );
    final allowedSubjects = widget.workspace.allowedTeacherSubjects;
    final indexedLessons = <(int, SampleLesson)>[
      for (var i = 0; i < allLessons.length; i++)
        if (!_myTimetableOnly ||
            allowedSubjects.any((s) => allLessons[i].subject.contains(s)))
          (i, allLessons[i]),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _classBar()),
            IconButton(
              tooltip: 'Add period',
              onPressed: () => _openEditLessonSheet(context, activeClass),
              icon: Icon(Icons.add_circle_outline_rounded, color: tokens.blueInk),
            ),
            IconButton(
              tooltip: 'Share or print landscape timetable PDF',
              onPressed: () => _openTimetableExportSheet(context, activeClass),
              icon: Icon(Icons.print_rounded, color: tokens.blueInk),
            ),
          ],
        ),
        const SizedBox(height: Space.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final st in SchoolWorkspace.streamNames) ...[
                ChoicePill(
                  label: 'Stream $st',
                  compact: true,
                  selected: _selectedStream == st,
                  onSelected: () => setState(() => _selectedStream = st),
                ),
                const SizedBox(width: Space.xs),
              ],
              const SizedBox(width: Space.xs),
              ChoicePill(
                label: 'My Subjects',
                compact: true,
                selected: _myTimetableOnly,
                onSelected: () => setState(() => _myTimetableOnly = !_myTimetableOnly),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final day in SchoolWorkspace.weekDays) ...[
                ChoicePill(
                  label: day.substring(0, 3),
                  compact: true,
                  selected: _selectedDay == day,
                  onSelected: () => setState(() => _selectedDay = day),
                ),
                const SizedBox(width: Space.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionHead(
          title: '$activeClass · $_selectedDay',
          trailing: 'Stream $_selectedStream · ${indexedLessons.length} periods',
        ),
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: [
            OutlinedButton.icon(
              onPressed: () => _openTimetableExportSheet(context, activeClass),
              icon: const Icon(Icons.share_rounded, size: 16),
              label: Text('Export $activeClass $_selectedStream / Whole School PDF'),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        for (final entry in indexedLessons) ...[
          Builder(
            builder: (context) {
              final idx = entry.$1;
              final lesson = entry.$2;
              return ShuleGlassCard(
                padding: const EdgeInsets.all(Space.md),
                onTap: () => _openEditLessonSheet(
                  context,
                  activeClass,
                  editIndex: idx,
                  existing: lesson,
                ),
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
                          Text(
                            lesson.subject,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15),
                          ),
                          Text(lesson.teacher, style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    Icon(Icons.edit_outlined, size: 18, color: tokens.inkMuted),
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
}

class _AttendanceTile extends StatelessWidget {
  const _AttendanceTile({
    required this.learner,
    required this.status,
    required this.morningStatus,
    required this.afternoonStatus,
    required this.eveningStatus,
    required this.isTruant,
    required this.onStatus,
  });

  final Learner learner;
  final String status;
  final String morningStatus;
  final String afternoonStatus;
  final String eveningStatus;
  final bool isTruant;
  final ValueChanged<String> onStatus;

  Widget _sessionDot(BuildContext context, ShuleTokens tokens, String label, String s) {
    final c = s == 'Present'
        ? tokens.success
        : s == 'Late'
            ? tokens.warning
            : tokens.danger;
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$label:${s[0]}',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: c,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }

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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        learner.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14.5),
                      ),
                    ),
                    if (isTruant)
                      Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: tokens.warning.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'MKWEPA',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: tokens.warning,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                  ],
                ),
                Text(
                  '${learner.id} · ${learner.className} ${learner.stream} · ${learner.type}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    _sessionDot(context, tokens, 'AM', morningStatus),
                    _sessionDot(context, tokens, 'PM', afternoonStatus),
                    _sessionDot(context, tokens, 'EVE', eveningStatus),
                  ],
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
