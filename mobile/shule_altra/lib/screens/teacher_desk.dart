/// Tanzanian Teacher Duties Desk — Class Teacher, Subject Teacher Loads,
/// Clubs & Sports Patron, Conduct Log, and Teacher on Duty (TOD) Logbook.
///
/// Embedded cleanly inside `School Day → Duties` so Headmasters & Teachers see
/// real daily Tanzanian school workflows without modifying the 5-tab dock.
library;

import 'package:flutter/material.dart';

import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../design/card_art.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';

class TeacherDeskView extends StatelessWidget {
  const TeacherDeskView({
    super.key,
    required this.workspace,
    required this.onJumpToAcademics,
    required this.onJumpToAttendance,
  });

  final SchoolWorkspace workspace;
  final void Function(String className, String? subject) onJumpToAcademics;
  final void Function(String className) onJumpToAttendance;

  void _openClassRemarkSheet(BuildContext context, List<Learner> classLearners) {
    if (classLearners.isEmpty) return;
    final tokens = ShuleTokens.of(context);
    var selected = classLearners.first;
    final ctrl = TextEditingController(
      text: workspace.classTeacherRemarkFor(selected.id),
    );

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
                Text('Class Teacher Remark', style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  'Prints directly on the learner\'s official end-of-term NECTA Report Card.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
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
                        selected: selected.id == l.id,
                        onSelected: () {
                          setModalState(() {
                            selected = l;
                            ctrl.text = workspace.classTeacherRemarkFor(l.id);
                          });
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: Space.md),
                TextField(
                  controller: ctrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Class Teacher comment',
                    hintText: 'Comment on discipline, attendance & academic progress…',
                  ),
                ),
                const SizedBox(height: Space.md),
                FilledButton.icon(
                  onPressed: () {
                    workspace.setClassTeacherRemark(selected.id, ctrl.text);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Saved Class Teacher remark for ${selected.name}.')),
                    );
                  },
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('Save Remark'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openConductSheet(BuildContext context, List<Learner> classLearners) {
    if (classLearners.isEmpty) return;
    final tokens = ShuleTokens.of(context);
    var selected = classLearners.first;
    var delta = 5;
    var category = 'Leadership';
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
                Text('Log Student Conduct', style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  'Award commendations (+5) or log discipline cautions (-5) for parent transparency.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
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
                        selected: selected.id == l.id,
                        onSelected: () => setModalState(() => selected = l),
                      );
                    },
                  ),
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    ChoicePill(
                      label: '+5 Commendation',
                      compact: true,
                      selected: delta > 0,
                      onSelected: () => setModalState(() => delta = 5),
                    ),
                    ChoicePill(
                      label: '-5 Caution',
                      compact: true,
                      selected: delta < 0,
                      onSelected: () => setModalState(() => delta = -5),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final cat in const ['Leadership', 'Academic Effort', 'Discipline', 'Attendance'])
                      ChoicePill(
                        label: cat,
                        compact: true,
                        selected: category == cat,
                        onSelected: () => setModalState(() => category = cat),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Note',
                    hintText: 'e.g. Led morning revision group / Late to prep…',
                  ),
                ),
                const SizedBox(height: Space.md),
                FilledButton.icon(
                  onPressed: () {
                    if (noteCtrl.text.trim().isEmpty) return;
                    workspace.addConductNote(
                      learner: selected,
                      pointsDelta: delta,
                      category: category,
                      note: noteCtrl.text,
                    );
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Logged ${delta > 0 ? '+$delta' : '$delta'} conduct pts for ${selected.name}.',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.verified_rounded, size: 18),
                  label: const Text('Record Conduct Entry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openTodLogSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    var slot = 'Morning Assembly (07:30)';
    var status = 'Normal';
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
                Text('Teacher on Duty (TOD) Entry', style: Theme.of(ctx).textTheme.headlineSmall),
                Text(
                  'Official daily duty logbook reviewed by the Head Master.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    for (final s in const [
                      'Morning Assembly (07:30)',
                      'Dining & Break (13:15)',
                      'Evening Prep (19:30)',
                      'Gate & Discipline',
                    ])
                      ChoicePill(
                        label: s,
                        compact: true,
                        selected: slot == s,
                        onSelected: () => setModalState(() => slot = s),
                      ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs,
                  children: [
                    for (final st in const ['Normal', 'Attention', 'Resolved'])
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
                  controller: noteCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Duty report observation',
                    hintText: 'Uniform check, meal quality, lab safety, dorm lights-out…',
                  ),
                ),
                const SizedBox(height: Space.md),
                FilledButton.icon(
                  onPressed: () {
                    if (noteCtrl.text.trim().isEmpty) return;
                    workspace.addTodLog(slot: slot, note: noteCtrl.text, status: status);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Recorded Teacher on Duty log entry.')),
                    );
                  },
                  icon: const Icon(Icons.assignment_turned_in_rounded, size: 18),
                  label: const Text('Save TOD Log'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openClubSessionSheet(BuildContext context, SchoolClub club) {
    final tokens = ShuleTokens.of(context);
    final noteCtrl = TextEditingController(text: club.latestNote);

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
              Text(club.name, style: Theme.of(ctx).textTheme.headlineSmall),
              Text(
                'Patron: ${club.patron} · ${club.meetingSlot} · ${club.memberIds.length} members',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Session activity & progress note',
                  hintText: 'Attendance, competition prep, project milestone…',
                ),
              ),
              const SizedBox(height: Space.md),
              FilledButton.icon(
                onPressed: () {
                  workspace.logClubSession(clubId: club.id, note: noteCtrl.text);
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Updated ${club.name} session log.')),
                  );
                },
                icon: const Icon(Icons.groups_rounded, size: 18),
                label: const Text('Save Club Update'),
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
    final duty = workspace.teacherDutyProfile;
    final myClassLearners = workspace.learners
        .where((l) => l.className == duty.classTeacherClass && l.stream == duty.classTeacherStream)
        .toList();
    final presentInMyClass =
        myClassLearners.where((l) => workspace.attendanceFor(l.id) == 'Present').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Class Teacher Command Card (with sculptural translucent ribbon)
        ShuleArtSurface(
          motif: CardArtMotif.ribbon,
          child: ShuleGlassCard(
            glowCorner: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    StatusPill(
                      label: 'Class Teacher · ${duty.classLabel}',
                      icon: Icons.school_outlined,
                    ),
                    const StatusPill(
                      label: 'TOD Week 8',
                      icon: Icons.assignment_ind_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Text(
                  duty.dutyTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: MetricBlock(
                        value: '${myClassLearners.length}',
                        label: '${duty.classLabel} learners',
                        caption: '$presentInMyClass present today',
                      ),
                    ),
                    Expanded(
                      child: MetricBlock(
                        value: '${duty.assignedSubjects.length}',
                        label: 'Subject loads',
                        caption: '${duty.assignedSubjects.fold<int>(0, (s, e) => s + e.periodsPerWeek)} periods/wk',
                      ),
                    ),
                    Expanded(
                      child: MetricBlock(
                        value: '${workspace.clubs.length}',
                        label: 'School clubs',
                        caption: 'Co-curricular',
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
                      onPressed: () => onJumpToAttendance(duty.classTeacherClass),
                      icon: const Icon(Icons.fact_check_rounded, size: 18),
                      label: Text('${duty.classLabel} Roll Call'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _openClassRemarkSheet(context, myClassLearners),
                      icon: const Icon(Icons.rate_review_outlined, size: 18),
                      label: const Text('Report Remarks'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _openConductSheet(context, myClassLearners),
                      icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                      label: const Text('Conduct Log'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.lg),

        // 2. Subject Teacher Loads
        SectionHead(
          title: 'Subject Teacher Loads',
          trailing: 'Tap to enter marks',
        ),
        const SizedBox(height: Space.sm),
        for (final load in duty.assignedSubjects) ...[
          ShuleArtSurface(
            motif: CardArtMotif.bars,
            child: ShuleGlassCard(
              padding: const EdgeInsets.all(Space.md),
              onTap: () => onJumpToAcademics(load.className, load.subject),
              child: Row(
                children: [
                  const ShuleGlyph(icon: Icons.menu_book_rounded, size: 40),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${load.className} · ${load.subject}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          '${load.periodsPerWeek} periods/week · NECTA Mark Entry & Analytics',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: 'Marks',
                    background: tokens.blueWash,
                    foreground: tokens.blueInk,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.sm),
        ],

        const SizedBox(height: Space.md),
        // 3. Clubs, Sports & Societies Patron
        SectionHead(
          title: 'Clubs & Co-Curricular Patron',
          trailing: '${workspace.clubs.length} active clubs',
        ),
        const SizedBox(height: Space.sm),
        for (final club in workspace.clubs) ...[
          ShuleArtSurface(
            motif: CardArtMotif.orbits,
            child: ShuleGlassCard(
              padding: const EdgeInsets.all(Space.md),
              onTap: () => _openClubSessionSheet(context, club),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ShuleGlyph(
                        icon: club.category == 'Sports'
                            ? Icons.sports_soccer_rounded
                            : club.category == 'STEM'
                                ? Icons.science_rounded
                                : club.category == 'Leadership'
                                    ? Icons.health_and_safety_rounded
                                    : Icons.record_voice_over_rounded,
                        size: 40,
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(club.name, style: Theme.of(context).textTheme.titleSmall),
                            Text(
                              '${club.patron} · ${club.meetingSlot}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: '${club.memberIds.length} members',
                        background: tokens.blueWash,
                        foreground: tokens.blueInk,
                      ),
                    ],
                  ),
                  if (club.latestNote.isNotEmpty) ...[
                    const SizedBox(height: Space.xs),
                    Text(
                      club.latestNote,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.sm),
        ],

        const SizedBox(height: Space.md),
        // 4. Teacher on Duty (TOD) Logbook
        Row(
          children: [
            const Expanded(
              child: SectionHead(title: 'Teacher on Duty (TOD) Logbook'),
            ),
            TextButton.icon(
              onPressed: () => _openTodLogSheet(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Log Duty'),
            ),
          ],
        ),
        const SizedBox(height: Space.xs),
        for (final log in workspace.todLogs.take(5)) ...[
          ShuleGlassCard(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(log.slot, style: Theme.of(context).textTheme.titleSmall),
                    ),
                    StatusPill(
                      label: log.status,
                      background: log.status == 'Attention'
                          ? tokens.warning.withValues(alpha: 0.16)
                          : tokens.success.withValues(alpha: 0.14),
                      foreground: log.status == 'Attention' ? tokens.warning : tokens.success,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(log.note, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                Text(
                  '${log.recordedBy} · ${log.timeLabel}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
        ],

        if (workspace.conductNotes.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          SectionHead(
            title: 'Recent Conduct Log',
            trailing: '${workspace.conductNotes.length} entries',
          ),
          const SizedBox(height: Space.sm),
          for (final entry in workspace.conductNotes.take(4)) ...[
            ShuleGlassCard(
              padding: const EdgeInsets.all(Space.md),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: (entry.pointsDelta >= 0 ? tokens.success : tokens.danger)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      entry.pointsDelta >= 0 ? '+${entry.pointsDelta}' : '${entry.pointsDelta}',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: entry.pointsDelta >= 0 ? tokens.success : tokens.danger,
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
                          '${entry.learnerName} · ${entry.category}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(entry.note, style: Theme.of(context).textTheme.bodySmall),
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
  }
}
