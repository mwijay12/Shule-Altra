/// Command Deck home screen — mirrors `https://shule-direct-pro.vercel.app/dashboard`
/// with exact 150-learner KPIs, disputed ledger alert, top-6 Follow-Up Queue,
/// latest ClickPesa/Accounts office ledger stream, and all 17 website modules.
library;

import 'package:flutter/material.dart';

import '../app/locale_controller.dart';
import '../app/session.dart';
import '../data/demo_school_store.dart';
import '../design/card_art.dart';
import '../design/doodles.dart';
import '../design/glass.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../format.dart';
import '../services/device_services.dart';
import 'campus.dart';
import 'campus_care.dart';
import 'learner_detail.dart';
import 'modules.dart';
import 'reports.dart';
import 'school_day.dart';

/// Returns a time-appropriate greeting in English or Kiswahili based on local
/// device time (morning 05–11, afternoon 12–16, evening 17–20, night 21–04).
String timeGreetingFor({required bool sw, DateTime? now}) {
  final hour = (now ?? DateTime.now()).hour;
  if (hour >= 5 && hour < 12) {
    return sw ? 'Habari za asubuhi' : 'Good morning';
  }
  if (hour >= 12 && hour < 17) {
    return sw ? 'Habari za mchana' : 'Good afternoon';
  }
  if (hour >= 17 && hour < 21) {
    return sw ? 'Habari za jioni' : 'Good evening';
  }
  return sw ? 'Habari za usiku' : 'Good evening';
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.session,
    required this.workspace,
    required this.onOpenLearners,
    required this.onOpenSchoolDay,
    required this.onOpenMore,
  });

  final AppSession session;
  final SchoolWorkspace workspace;
  final VoidCallback onOpenLearners;
  final ValueChanged<SchoolDayTab> onOpenSchoolDay;
  final VoidCallback onOpenMore;

  void _openNotificationsSheet(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: tokens.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
          border: Border.all(color: tokens.glassBorder),
        ),
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
        child: ListenableBuilder(
          listenable: workspace,
          builder: (ctx, _) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4.5,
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
                                child: Text(
                                  sw ? 'Arifa za shule' : 'School notifications',
                                  style: Theme.of(ctx).textTheme.headlineSmall,
                                ),
                    ),
                    TextButton(
                      onPressed: workspace.markAllAnnouncementsRead,
                      child: Text(sw ? 'Weka alama' : 'Mark read'),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                for (final item in workspace.announcements.take(5)) ...[
                  ShuleGlassCard(
                    padding: const EdgeInsets.all(Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                            if (item.unread)
                              StatusPill(
                                label: sw ? 'MPYA' : 'NEW',
                                background: tokens.blueWash,
                                foreground: tokens.blueInk,
                                uppercase: true,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(item.body, style: Theme.of(ctx).textTheme.bodySmall),
                        const SizedBox(height: 4),
                        Text(
                          '${item.audience} · ${item.timeLabel}',
                          style: Theme.of(ctx).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                const SizedBox(height: Space.sm),
                GradientButton(
                  label: sw
                      ? 'Tuma arifa ya majaribio ya simu'
                      : 'Send test phone notification',
                  icon: Icons.notifications_active_rounded,
                  onPressed: () async {
                    await ShuleMediaService.requestNotifications();
                    final sent = await ShuleNotificationService.sendAlert(
                      title: 'Shule Altra · ${SchoolProfile.schoolName}',
                      body: sw
                          ? 'Mahudhurio ${workspace.attendanceRate.toStringAsFixed(1)}% · wanafunzi ${workspace.learners.length} · salio ${formatCompactTzs(workspace.totalOutstandingFees)}.'
                          : 'Register presence ${workspace.attendanceRate.toStringAsFixed(1)}% · ${workspace.learners.length} learners · ${formatCompactTzs(workspace.totalOutstandingFees)} outstanding.',
                    );
                    if (!ctx.mounted) return;
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text(
                          sent
                              ? (sw
                                  ? 'Arifa ya Android imetumwa.'
                                  : 'Sent Android notification.')
                              : (sw
                                  ? 'Arifa imewashwa (arifa za asili huonekana kwenye simu za Android).'
                                  : 'Notification triggered (native alerts appear on Android devices).'),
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

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([workspace, session]),
      builder: (context, _) {
        final staff = workspace.activeStaff;
        final unread = workspace.unreadAnnouncements;
        final followUp = workspace.topFollowUpQueue;
        final disputed = workspace.disputedReceiptCount;

        final localeCtrl = ShuleLocaleScope.maybeOf(context);
        final sw = localeCtrl?.isSwahili ?? false;

        return ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.dockClearance),
          children: [
            BrandBar(
              subtitle: workspace.identity.name.toUpperCase(),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (localeCtrl != null) ...[
                    Semantics(
                      button: true,
                      label: sw ? 'Switch language to English' : 'Badili lugha kwenda Kiswahili',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Corners.button),
                        onTap: localeCtrl.toggle,
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(Corners.button),
                            border: Border.all(color: tokens.border),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            localeCtrl.code,
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: tokens.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                  ],
                  Semantics(
                    button: true,
                    label: sw
                        ? 'Arifa ($unread hazijasomwa)'
                        : 'Notifications ($unread unread)',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Corners.button),
                      onTap: () => _openNotificationsSheet(context),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius: BorderRadius.circular(Corners.button),
                              border: Border.all(color: tokens.border),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.notifications_none_rounded,
                              size: 20,
                              color: tokens.ink,
                            ),
                          ),
                          if (unread > 0)
                            Positioned(
                              right: -2,
                              top: -2,
                              child: Container(
                                width: 18,
                                height: 18,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: tokens.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  '$unread',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.lg),
            ShuleLumenHeroCard(
              eyebrow: sw
                  ? 'DAWATI LA USIMAMIZI · ${SchoolProfile.termLabel.toUpperCase()}'
                  : 'COMMAND DECK · ${SchoolProfile.termLabel.toUpperCase()}',
              title: '${timeGreetingFor(sw: sw)}, ${staff.label}',
              body: sw
                  ? '${workspace.identity.shortName} · wanafunzi ${workspace.learners.length} (bweni ${workspace.boarderCount}, kutwa ${workspace.dayScholarCount}), mahudhurio ${workspace.attendanceRate.toStringAsFixed(1)}%, salio ${formatTzs(workspace.totalOutstandingFees)}.'
                  : '${workspace.identity.shortName} · ${workspace.learners.length} learners (${workspace.boarderCount} boarders, ${workspace.dayScholarCount} day), ${workspace.attendanceRate.toStringAsFixed(1)}% register presence, ${formatTzs(workspace.totalOutstandingFees)} outstanding.',
              actionLabel: sw ? 'Fungua Wanafunzi' : 'Open Learners',
              onAction: onOpenLearners,
              secondaryLabel: sw ? 'Maktaba' : 'Maktaba',
              onSecondaryAction: () => onOpenSchoolDay(SchoolDayTab.library),
            ),
            if (workspace.canPreviewRoles) ...[
              const SizedBox(height: Space.md),
              ShuleGlassCard(
                padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.visibility_outlined, size: 16, color: tokens.primary),
                        const SizedBox(width: Space.xs),
                        Expanded(
                          child: Text(
                            sw
                                ? 'Mwonekano wa Role (Admin Preview)'
                                : 'Preview app as role (Admin)',
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: tokens.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final role in SchoolProfile.demoRoles) ...[
                            ChoicePill(
                              label: role.label,
                              selected: staff.role == role.role,
                              onSelected: () {
                                ShuleHaptics.selection();
                                workspace.previewAsRole(role);
                              },
                            ),
                            const SizedBox(width: Space.xs),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (disputed > 0) ...[
              const SizedBox(height: Space.md),
              ShuleGlassCard(
                padding: const EdgeInsets.all(Space.md),
                onTap: () => onOpenSchoolDay(SchoolDayTab.finance),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: tokens.warning, size: 22),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        '$disputed disputed ledger ${disputed == 1 ? 'entry' : 'entries'} awaiting finance review',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: tokens.warning,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: tokens.inkMuted),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Space.lg),
            // Phase 3 staggered entrance + count-up KPIs
            Rise(
              delay: MotionPrefs.of(context).delay(0),
              child: Row(
                children: [
                  Expanded(
                    child: ShuleArtSurface(
                      motif: CardArtMotif.orbits,
                      child: ShuleGlassCard(
                        padding: const EdgeInsets.all(Space.md),
                        onTap: onOpenLearners,
                        child: MetricBlock(
                          value: '${workspace.learners.length}',
                          label: sw ? 'Waliojisajili' : 'Enrolled',
                          caption: sw
                              ? 'Wabweni ${workspace.boarderCount} · mchana ${workspace.dayScholarCount}'
                              : '${workspace.boarderCount} boarders · ${workspace.dayScholarCount} day',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: ShuleArtSurface(
                      motif: CardArtMotif.ribbon,
                      child: ShuleGlassCard(
                        padding: const EdgeInsets.all(Space.md),
                        onTap: () => onOpenSchoolDay(SchoolDayTab.attendance),
                        child: MetricBlock(
                          value: '${workspace.attendanceRate.toStringAsFixed(1)}%',
                          label: sw ? 'Kuwepo' : 'Presence',
                          caption: sw
                              ? '${workspace.absentCount} hawapo leo'
                              : '${workspace.absentCount} absent today',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
            Rise(
              delay: MotionPrefs.of(context).delay(1),
              child: Row(
                children: [
                  Expanded(
                    child: ShuleArtSurface(
                      motif: CardArtMotif.bars,
                      child: ShuleGlassCard(
                        padding: const EdgeInsets.all(Space.md),
                        onTap: () => onOpenSchoolDay(SchoolDayTab.finance),
                        child: MetricBlock(
                          value: formatTzs(workspace.totalOutstandingFees),
                          label: sw ? 'Salio la Ada' : 'Outstanding',
                          caption: sw
                              ? 'Wanafunzi ${workspace.learnersWithBalanceCount}'
                              : '${workspace.learnersWithBalanceCount} learners',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: ShuleArtSurface(
                      motif: CardArtMotif.sparkles,
                      child: ShuleGlassCard(
                        padding: const EdgeInsets.all(Space.md),
                        onTap: () => onOpenSchoolDay(SchoolDayTab.finance),
                        child: MetricBlock(
                          value: '${workspace.feeCollectionRate.toStringAsFixed(1)}%',
                          label: sw ? 'Ukusanyaji wa Ada' : 'Fee Collection',
                          caption: sw
                              ? 'Risiti ${workspace.verifiedReceiptCount} zimethibitishwa'
                              : '${workspace.verifiedReceiptCount} verified receipts',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            // Dedicated Admin Staff & Access Management card (manage people, not students only)
            Rise(
              delay: MotionPrefs.of(context).delay(2),
              child: ShuleGlassCard(
                padding: const EdgeInsets.all(Space.md),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CampusScreen(workspace: workspace),
                  ),
                ),
                child: Row(
                  children: [
                    const ShuleGlyph(icon: Icons.admin_panel_settings_rounded, size: 44),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sw
                                ? 'Simamia Wafanyakazi na Wadhifa'
                                : 'Manage Staff & Roles',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            sw
                                ? 'Hai ${workspace.activeStaffCount} kati ya ${workspace.staffRoster.length} · RBAC imewashwa'
                                : '${workspace.activeStaffCount} active of ${workspace.staffRoster.length} staff · RBAC data isolation active',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    StatusPill(
                      label: sw ? 'Simamia' : 'Manage',
                      background: tokens.blueWash,
                      foreground: tokens.blueInk,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.lg),
            // Animated Fee Collections chart right on the Command Deck
            AnimatedFeeTrendCard(workspace: workspace),
            const SizedBox(height: Space.xl),
            // Exact Follow-Up Queue matching live website top 6 balances
            SectionHead(
              title: sw ? 'Foleni ya ufuatiliaji' : 'Follow-up queue',
              trailing: 'Top ${followUp.length} balances',
            ),
            const SizedBox(height: Space.sm),
            ShuleGlassCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < followUp.take(6).length; i++) ...[
                    Builder(
                      builder: (context) {
                        final learner = followUp[i];
                        return InkWell(
                          onTap: () => showLearnerDetail(
                            context: context,
                            workspace: workspace,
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
                                            .titleSmall
                                            ?.copyWith(fontWeight: FontWeight.w700),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${learner.id} · ${learner.className} · Paid ${formatTzs(workspace.paidFor(learner))}',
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
                                    Text(
                                      sw ? 'Taarifa ya ada' : 'Fee statement',
                                      style: Theme.of(context).textTheme.labelSmall,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    if (i < followUp.take(6).length - 1)
                      Divider(height: 1, thickness: 1, color: tokens.border),
                  ],
                ],
              ),
            ),
            const SizedBox(height: Space.lg),
            // Latest Ledger Stream matching website CP-2026-* receipts
            SectionHead(
              title: sw ? 'Mtiririko wa leja' : 'Latest ledger stream',
              trailing: '${workspace.transactions.length} receipts',
            ),
            const SizedBox(height: Space.sm),
            ShuleGlassCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < workspace.transactions.take(4).length; i++) ...[
                    Builder(
                      builder: (context) {
                        final tx = workspace.transactions[i];
                        return InkWell(
                          onTap: () => onOpenSchoolDay(SchoolDayTab.finance),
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
                                        tx.studentName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context).textTheme.titleSmall,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${tx.controlNumber} · ${tx.paymentMethod}',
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
                                      formatTzs(tx.amount),
                                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                            color: tokens.ink,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: const [FontFeature.tabularFigures()],
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    StatusPill.forStatus(context, tx.status),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    if (i < workspace.transactions.take(4).length - 1)
                      Divider(height: 1, thickness: 1, color: tokens.border),
                  ],
                ],
              ),
            ),
            const SizedBox(height: Space.xl),
            SectionHead(
              title: sw ? 'Moduli zote za shule' : 'All school modules',
              trailing: sw ? 'Sawa na tovuti kamili' : 'Full website parity',
            ),
            const SizedBox(height: Space.md),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 680 ? 3 : 2;
                const spacing = Space.md;
                final tileWidth = (constraints.maxWidth - spacing * (columns - 1)) / columns;
                final tiles = <Widget>[
                  FeatureTile(
                    doodle: Doodle.building,
                    icon: Icons.groups_rounded,
                    title: sw ? 'Wanafunzi' : 'Students',
                    caption: sw
                        ? 'Wanafunzi ${workspace.learners.length} · Kidato 1–4'
                        : '${workspace.learners.length} O-Level · Form 1–4',
                    onTap: onOpenLearners,
                  ),
                  FeatureTile(
                    doodle: Doodle.book,
                    icon: Icons.fact_check_rounded,
                    title: sw ? 'Mahudhurio' : 'Attendance',
                    caption: sw
                        ? 'Mahudhurio ya kila siku ${workspace.attendanceRate.toStringAsFixed(1)}%'
                        : '${workspace.attendanceRate.toStringAsFixed(1)}% daily roll call',
                    onTap: () => onOpenSchoolDay(SchoolDayTab.attendance),
                  ),
                  FeatureTile(
                    doodle: Doodle.receipt,
                    icon: Icons.account_balance_wallet_rounded,
                    title: sw ? 'Fedha' : 'Finance',
                    caption: sw
                        ? 'Daftari, ClickPesa na matumizi'
                        : 'Ledger, ClickPesa & expenses',
                    onTap: () => onOpenSchoolDay(SchoolDayTab.finance),
                  ),
                  FeatureTile(
                    doodle: Doodle.reportCard,
                    icon: Icons.workspace_premium_rounded,
                    title: sw ? 'Taaluma' : 'Academics',
                    caption: sw
                        ? 'NECTA GPA, alama na madaraja'
                        : 'NECTA GPA, marks & divisions',
                    onTap: () => onOpenSchoolDay(SchoolDayTab.academics),
                  ),
                  FeatureTile(
                    doodle: Doodle.book,
                    icon: Icons.menu_book_rounded,
                    title: 'Maktaba',
                    caption: sw
                        ? 'Faili ${workspace.libraryItems.length} · vitabu ${workspace.physicalBooks.length} vya TIE'
                        : '${workspace.libraryItems.length} files · ${workspace.physicalBooks.length} TIE books',
                    onTap: () => onOpenSchoolDay(SchoolDayTab.library),
                  ),
                  FeatureTile(
                    doodle: Doodle.sparkles,
                    icon: Icons.assignment_ind_rounded,
                    title: sw ? 'Wajibu wa Walimu' : 'Teacher Duties',
                    caption: sw
                        ? 'Mwalimu wa darasa, vilabu na TOD'
                        : 'Class teacher, clubs & TOD log',
                    onTap: () => onOpenSchoolDay(SchoolDayTab.duties),
                  ),
                  FeatureTile(
                    doodle: Doodle.sparkles,
                    icon: Icons.calendar_today_rounded,
                    title: sw ? 'Ratiba' : 'Timetable',
                    caption: sw
                        ? 'Masomo ya wiki, Kidato 1–4'
                        : 'Weekly Form 1–4 lessons',
                    onTap: () => onOpenSchoolDay(SchoolDayTab.timetable),
                  ),
                  FeatureTile(
                    doodle: Doodle.reportCard,
                    icon: Icons.analytics_outlined,
                    title: sw ? 'Uchambuzi' : 'Analytics',
                    caption: sw
                        ? 'Takwimu halisi kwa kila wadhifa'
                        : 'Role-scoped live metrics',
                    onTap: () => _push(context, AnalyticsScreen(workspace: workspace)),
                  ),
                  FeatureTile(
                    doodle: Doodle.sparkles,
                    icon: Icons.campaign_outlined,
                    title: sw ? 'Mawasiliano' : 'Communications',
                    caption: sw
                        ? 'Taarifa za walezi na wafanyakazi'
                        : 'Guardian & staff notices',
                    onTap: () => _push(context, CommunicationsScreen(workspace: workspace)),
                  ),
                  FeatureTile(
                    doodle: Doodle.receipt,
                    icon: Icons.soup_kitchen_rounded,
                    title: sw ? 'Chakula na Jiko' : 'Food & Kitchen',
                    caption: sw
                        ? 'Ration, menyu, gesi/mkaa na wasambazaji'
                        : 'Rations, menu, gas/mkaa & suppliers',
                    onTap: () => _push(context, CanteenScreen(workspace: workspace)),
                  ),
                  FeatureTile(
                    doodle: Doodle.building,
                    icon: Icons.build_circle_outlined,
                    title: sw ? 'Miundombinu na Maabara' : 'Facilities & Labs',
                    caption: sw
                        ? 'Sehemu ${workspace.facilities.length} · hitilafu ${workspace.openMaintenanceCount} zisizotatuliwa'
                        : '${workspace.facilities.length} spaces · ${workspace.openMaintenanceCount} open faults',
                    onTap: () => _push(context, InventoryScreen(workspace: workspace)),
                  ),
                  FeatureTile(
                    doodle: Doodle.sparkles,
                    icon: Icons.local_hospital_outlined,
                    title: sw ? 'Zahanati na Lango' : 'Sick Bay & Gate',
                    caption: sw
                        ? 'Zahanati ${workspace.activeSickBayCount} · waliotoka ${workspace.activeGateOutCount}'
                        : '${workspace.activeSickBayCount} sick bay · ${workspace.activeGateOutCount} gate out',
                    onTap: () => _push(context, CampusCareScreen(workspace: workspace)),
                  ),
                  FeatureTile(
                    doodle: Doodle.building,
                    icon: Icons.domain_rounded,
                    title: sw ? 'Bweni na Usafiri' : 'Hostels & Fleet',
                    caption: sw
                        ? 'Mabweni 5 · njia 5 za basi · wafanyakazi 16'
                        : '5 wings · 5 bus routes · 16 staff',
                    onTap: () => _push(context, CampusScreen(workspace: workspace)),
                  ),
                  FeatureTile(
                    doodle: Doodle.reportCard,
                    icon: Icons.print_rounded,
                    title: sw ? 'Ripoti na Ukaguzi' : 'Reports & Audit',
                    caption: sw
                        ? 'PDF rasmi na ukaguzi wa kumbukumbu'
                        : 'Official PDFs & audit trail',
                    onTap: () => _push(context, ReportsScreen(workspace: workspace)),
                  ),
                ];

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final tile in tiles) SizedBox(width: tileWidth, child: tile),
                  ],
                );
              },
            ),
            const SizedBox(height: Space.lg),
            ShuleGlassCard(
              padding: const EdgeInsets.all(Space.md),
              onTap: () => _push(context, AuditTrailScreen(workspace: workspace)),
              child: Row(
                children: [
                  const ShuleGlyph(icon: Icons.history_rounded, size: 40),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sw ? 'Ukaguzi wa kumbukumbu' : 'Audit trail',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          sw
                              ? 'Matukio ${workspace.auditTrail.length} yameandikwa · Nani alibadilisha nini, na lini'
                              : '${workspace.auditTrail.length} logged events · Who changed what, and when',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: tokens.inkMuted),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
