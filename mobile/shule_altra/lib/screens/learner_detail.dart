/// Role-Scoped Learner Dossier modal sheet — strict RBAC data isolation:
///  * `ADMIN`: full dossier (academics, finance, hostel/route, photo, PDFs)
///  * `TEACHER`: NECTA grades, attendance, conduct, guardian & Report Card PDF (NO fees)
///  * `BURSAR`: fee account, ClickPesa payment recording, guardian & Fee Statement PDF (NO exam grades)
///  * `HOSTEL`: boarding wing, roll call, conduct, emergency contact & Student ID PDF (NO grades, NO fees)
///  * `TRANSPORT`: bus route, roll call, emergency pickup phone & Student ID PDF (NO grades, NO fees)
///  * `CANTEEN`: meal card photo, ID & recent canteen baskets (NO grades, NO tuition fees)
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app/locale_controller.dart';
import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../data/school_config.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../format.dart';
import '../services/device_services.dart';

Future<void> showLearnerDetail({
  required BuildContext context,
  required SchoolWorkspace workspace,
  required String learnerId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _LearnerDetailSheet(
      workspace: workspace,
      learnerId: learnerId,
    ),
  );
}

class _LearnerDetailSheet extends StatefulWidget {
  const _LearnerDetailSheet({
    required this.workspace,
    required this.learnerId,
  });

  final SchoolWorkspace workspace;
  final String learnerId;

  @override
  State<_LearnerDetailSheet> createState() => _LearnerDetailSheetState();
}

class _LearnerDetailSheetState extends State<_LearnerDetailSheet> {
  String? _statusNote;

  Future<void> _pickPhoto(Learner learner, {required bool fromCamera}) async {
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final perm = fromCamera
        ? await ShuleMediaService.requestCamera()
        : await ShuleMediaService.requestPhotos();
    final bytes = await ShuleMediaService.pickPhoto(fromCamera: fromCamera);
    if (!mounted) return;
    if (bytes != null) {
      widget.workspace.setLearnerPhoto(learner.id, bytes);
      setState(() => _statusNote = sw
          ? 'Picha ya pasipoti imesasishwa kutoka ${fromCamera ? 'kamera' : 'ghala'}.'
          : 'Passport photo updated from ${fromCamera ? 'camera' : 'gallery'}.');
    } else {
      setState(
        () => _statusNote = sw
            ? 'Hakuna picha iliyochaguliwa (${fromCamera ? 'Kamera' : 'Ghala'} ruhusa: $perm).'
            : 'No photo selected (${fromCamera ? 'Camera' : 'Gallery'} permission: $perm).',
      );
    }
  }

  Future<void> _printReportCard(Learner learner) async {
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final scores = widget.workspace.scoresFor(learner.id);
    final result = widget.workspace.resultFor(learner.id);
    Future<Uint8List> builder() => ShulePdfService.buildReportCardPdf(
          learner: learner,
          scores: scores,
          result: result,
        );
    await showShulePdfActionSheet(
      context: context,
      title: sw ? 'Kitabu cha Matokeo cha NECTA' : 'NECTA Report Card',
      subtitle: '${learner.name} · ${learner.className} ${learner.stream}',
      onShare: () async {
        await ShulePdfService.shareDocument(
          name: 'ReportCard_${learner.id}.pdf',
          build: builder,
        );
        if (!mounted) return;
        setState(() => _statusNote = sw
            ? 'Imeshirikiwa / kuhifadhiwa PDF ya kitabu cha matokeo cha ${learner.name}.'
            : 'Shared / saved ${learner.name}\'s report card PDF.');
      },
      onPrint: () async {
        final ok = await ShulePdfService.printDocument(
          name: 'ReportCard_${learner.id}.pdf',
          build: builder,
        );
        if (!mounted) return;
        setState(
          () => _statusNote = ok
              ? (sw
                  ? 'Dirisha la kuchapisha limefunguliwa kwa kitabu cha matokeo cha ${learner.name}.'
                  : 'Opened print dialog for ${learner.name}\'s report card.')
              : (sw
                  ? 'PDF imetengenezwa. Unganisha printa au fungua kwenye kifaa cha Android ili kuchapisha.'
                  : 'PDF generated. Connect a printer or open on an Android device to print.'),
        );
      },
    );
  }

  Future<void> _printFeeStatement(Learner learner) async {
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    Future<Uint8List> builder() => ShulePdfService.buildFeeStatementPdf(
          learner: learner,
          annualFee: widget.workspace.annualFeeFor(learner),
          paid: widget.workspace.paidFor(learner),
          transactions: widget.workspace.transactions,
        );
    await showShulePdfActionSheet(
      context: context,
      title: sw ? 'Taarifa ya Ada ya Mwanafunzi' : 'Student Fee Statement',
      subtitle: '${learner.name} · ${learner.id}',
      onShare: () async {
        await ShulePdfService.shareDocument(
          name: 'FeeStatement_${learner.id}.pdf',
          build: builder,
        );
        if (!mounted) return;
        setState(() => _statusNote = sw
            ? 'Imeshirikiwa / kuhifadhiwa PDF ya taarifa ya ada ya ${learner.name}.'
            : 'Shared / saved ${learner.name}\'s fee statement PDF.');
      },
      onPrint: () async {
        final ok = await ShulePdfService.printDocument(
          name: 'FeeStatement_${learner.id}.pdf',
          build: builder,
        );
        if (!mounted) return;
        setState(
          () => _statusNote = ok
              ? (sw
                  ? 'Dirisha la kuchapisha limefunguliwa kwa taarifa ya ada ya ${learner.name}.'
                  : 'Opened print dialog for ${learner.name}\'s fee statement.')
              : (sw
                  ? 'Taarifa ya ada iko tayari kwenye vifaa vya kuchapisha vya Android.'
                  : 'Fee statement ready on Android print devices.'),
        );
      },
    );
  }

  Future<void> _printIdCard(Learner learner) async {
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    Future<Uint8List> builder() => ShulePdfService.buildStudentIdCardPdf(
          learner: learner,
          photoBytes: widget.workspace.photoFor(learner.id),
        );
    await showShulePdfActionSheet(
      context: context,
      title: sw ? 'Kiti cha Kitambulisho cha Mwanafunzi' : 'Student ID Card',
      subtitle: '${learner.name} · ISO ID-1 Vector PDF',
      onShare: () async {
        await ShulePdfService.shareDocument(
          name: 'StudentID_${learner.id}.pdf',
          build: builder,
        );
        if (!mounted) return;
        setState(() => _statusNote = sw
            ? 'Imeshirikiwa / kuhifadhiwa PDF ya kitambulisho cha ${learner.name}.'
            : 'Shared / saved ${learner.name}\'s Student ID PDF.');
      },
      onPrint: () async {
        final ok = await ShulePdfService.printDocument(
          name: 'StudentID_${learner.id}.pdf',
          build: builder,
        );
        if (!mounted) return;
        setState(
          () => _statusNote = ok
              ? (sw
                  ? 'Dirisha la kuchapisha limefunguliwa kwa kitambulisho cha ${learner.name}.'
                  : 'Opened print dialog for ${learner.name}\'s Student ID.')
              : (sw
                  ? 'PDF ya kitambulisho iko tayari kwenye vifaa vya kuchapisha vya Android.'
                  : 'Student ID PDF ready on Android print devices.'),
        );
      },
    );
  }

  Future<void> _openPaymentDialog(Learner learner) async {
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    final amountCtrl = TextEditingController(
      text: ((learner.balance ?? 0) > 0 ? (learner.balance ?? 0).round() : 100000).toString(),
    );
    var method = 'ClickPesa';
    var feeType = 'Tuition';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(sw ? 'Rekodi malipo · ${learner.name}' : 'Record payment · ${learner.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: sw ? 'Kiasi (TZS)' : 'Amount (TZS)',
                  prefixIcon: const Icon(Icons.payments_outlined),
                ),
              ),
              const SizedBox(height: Space.md),
              DropdownButtonFormField<String>(
                value: method,
                decoration: InputDecoration(labelText: sw ? 'Njia ya Malipo' : 'Payment method'),
                items: const ['ClickPesa', 'M-Pesa', 'CRDB Bank', 'NMB Bank', 'Airtel Money', 'Cash']
                    .map((m) => DropdownMenuItem(value: m, child: Text(sw && m == 'Cash' ? 'Taslimu' : m)))
                    .toList(),
                onChanged: (v) => setDialogState(() => method = v ?? method),
              ),
              const SizedBox(height: Space.md),
              DropdownButtonFormField<String>(
                value: feeType,
                decoration: InputDecoration(labelText: sw ? 'Aina ya Ada' : 'Fee category'),
                items: const ['Tuition', 'Boarding & Tuition', 'Exam Fees', 'Transport']
                    .map((t) => DropdownMenuItem(
                          value: t,
                          child: Text(sw
                              ? switch (t) {
                                  'Tuition' => 'Ada ya Masomo',
                                  'Boarding & Tuition' => 'Bweni na Masomo',
                                  'Exam Fees' => 'Ada za Mtihani',
                                  'Transport' => 'Usafiri',
                                  _ => t,
                                }
                              : t),
                        ))
                    .toList(),
                onChanged: (v) => setDialogState(() => feeType = v ?? feeType),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(sw ? 'Ghairi' : 'Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(sw ? 'Hifadhi Malipo' : 'Save payment')),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    final amount = double.tryParse(amountCtrl.text.replaceAll(',', '').trim()) ?? 0;
    if (amount <= 0) return;
    final tx = widget.workspace.recordPayment(
      studentId: learner.id,
      amount: amount,
      feeType: feeType,
      paymentMethod: method,
    );
    await ShuleNotificationService.sendAlert(
      title: sw ? 'Malipo ya ada yameandikwa' : 'Fee payment recorded',
      body: sw
          ? '${formatTzs(amount)} yamepokelewa kwa ${learner.name} kupitia $method (${tx.controlNumber}).'
          : '${formatTzs(amount)} received for ${learner.name} via $method (${tx.controlNumber}).',
    );
    if (!mounted) return;
    setState(() => _statusNote = sw
        ? 'Imeandikwa ${formatTzs(amount)} kupitia $method · Rejea ${tx.controlNumber}.'
        : 'Recorded ${formatTzs(amount)} via $method · Ref ${tx.controlNumber}.');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    return ListenableBuilder(
      listenable: widget.workspace,
      builder: (context, _) {
        final access = widget.workspace.access;
        final staff = widget.workspace.activeStaff;
        final learner = widget.workspace.learners.firstWhere(
          (l) => l.id == widget.learnerId,
          orElse: () => widget.workspace.learners.first,
        );
        final extra = widget.workspace.extraFor(learner.id);
        final photo = widget.workspace.photoFor(learner.id);
        final attendance = widget.workspace.attendanceFor(learner.id);
        final scores = widget.workspace.scoresFor(learner.id);
        final result = widget.workspace.resultFor(learner.id);
        final annual = widget.workspace.annualFeeFor(learner);
        final paid = widget.workspace.paidFor(learner);
        final canteenOrders = widget.workspace.canteenSales
            .where((s) => s.studentName == learner.name)
            .take(5)
            .toList();

        return DraggableScrollableSheet(
          initialChildSize: 0.88,
          minChildSize: 0.55,
          maxChildSize: 0.96,
          expand: false,
          builder: (context, controller) {
            return Container(
              decoration: BoxDecoration(
                color: tokens.canvas,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.hero)),
                border: Border.all(color: tokens.glassBorder),
              ),
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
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
                  const SizedBox(height: Space.lg),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _PassportAvatar(
                        initials: learner.initials,
                        bytes: photo,
                        photoUrl: learner.photoUrl,
                        size: 72,
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              learner.name,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              sw
                                  ? '${learner.id} · ${learner.className} · ${learner.type} · ${extra.conductPoints} pointi'
                                  : '${learner.id} · ${learner.className} · ${learner.type} · ${extra.conductPoints} PTS',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: Space.xs,
                              runSpacing: Space.xs,
                              children: [
                                if (access.canViewAcademics)
                                  StatusPill(
                                    label: result.division,
                                    background: tokens.blueWash,
                                    foreground: tokens.blueInk,
                                  ),
                                StatusPill(
                                  label: attendance,
                                  background: attendance == 'Present'
                                      ? tokens.success.withValues(alpha: 0.14)
                                      : attendance == 'Absent'
                                          ? tokens.danger.withValues(alpha: 0.14)
                                          : tokens.warning.withValues(alpha: 0.16),
                                  foreground: attendance == 'Present'
                                      ? tokens.success
                                      : attendance == 'Absent'
                                          ? tokens.danger
                                          : tokens.warning,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (!access.canManageStaff) ...[
                    const SizedBox(height: Space.md),
                    Notice(
                      tone: NoticeTone.info,
                      title: sw ? '${staff.label} — mtazamo mdhabiti' : '${staff.label} restricted view',
                      body: access.summary,
                    ),
                  ],
                  const SizedBox(height: Space.md),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _pickPhoto(learner, fromCamera: false),
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: Text(sw ? 'Picha ya Ghala' : 'Gallery photo'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickPhoto(learner, fromCamera: true),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: Text(sw ? 'Piga Picha' : 'Take photo'),
                      ),
                    ],
                  ),
                  if (_statusNote != null) ...[
                    const SizedBox(height: Space.md),
                    Notice(
                      tone: NoticeTone.done,
                      title: sw ? 'Imesasishwa' : 'Updated',
                      body: _statusNote!,
                    ),
                  ],
                  if (access.canPrintReportCards ||
                      access.canPrintFeeDocs ||
                      access.canPrintIdCards) ...[
                    const SizedBox(height: Space.lg),
                    SectionHead(title: sw ? 'Chapisha vyeti rasmi' : 'Print official documents', trailing: 'PDF'),
                    const SizedBox(height: Space.sm),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [
                        if (access.canPrintReportCards)
                          FilledButton.icon(
                            onPressed: () => _printReportCard(learner),
                            icon: const Icon(Icons.print_rounded, size: 18),
                            label: Text(sw ? 'Kitabu cha Matokeo' : 'Report card'),
                          ),
                        if (access.canPrintFeeDocs)
                          OutlinedButton.icon(
                            onPressed: () => _printFeeStatement(learner),
                            icon: const Icon(Icons.receipt_long_rounded, size: 18),
                            label: Text(sw ? 'Taarifa ya ada' : 'Fee statement'),
                          ),
                        if (access.canPrintIdCards)
                          OutlinedButton.icon(
                            onPressed: () => _printIdCard(learner),
                            icon: const Icon(Icons.badge_outlined, size: 18),
                            label: Text(sw ? 'Kitambulisho cha Mwanafunzi' : 'Student ID'),
                          ),
                      ],
                    ),
                  ],
                  if (access.canViewAcademics ||
                      access.canViewHostels ||
                      access.canViewTransport) ...[
                    const SizedBox(height: Space.lg),
                    ShuleGlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(sw ? 'Mahudhurio ya Leo' : 'Today\'s attendance', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: Space.sm),
                          Wrap(
                            spacing: Space.sm,
                            children: [
                              for (final status in const ['Present', 'Late', 'Absent'])
                                ChoicePill(
                                  label: sw
                                      ? switch (status) {
                                          'Present' => 'Yupo',
                                          'Late' => 'Amchelewa',
                                          'Absent' => 'Hayupo',
                                          _ => status,
                                        }
                                      : status,
                                  compact: true,
                                  selected: attendance == status,
                                  onSelected: () => widget.workspace.setAttendance(learner.id, status),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (access.canViewFinance) ...[
                    const SizedBox(height: Space.md),
                    ShuleGlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(sw ? 'Akaunti ya Ada' : 'Fee account', style: Theme.of(context).textTheme.titleMedium),
                              ),
                              TextButton.icon(
                                onPressed: () => _openPaymentDialog(learner),
                                icon: const Icon(Icons.add_card_rounded, size: 18),
                                label: Text(sw ? 'Rekodi Malipo' : 'Record payment'),
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.xs),
                          FactRow(label: sw ? 'Ada ya Mwaka' : 'Annual fee', value: formatTzs(annual)),
                          if (extra.arrears > 0)
                            FactRow(label: sw ? 'Deni la Awali' : 'Prior arrears', value: formatTzs(extra.arrears)),
                          FactRow(label: sw ? 'Kilicholipwa' : 'Paid to date', value: formatTzs(paid)),
                          FactRow(
                            label: sw ? 'Salio la Kulipwa' : 'Balance due',
                            value: (learner.balance ?? 0) == 0
                                ? (sw ? 'Wamelipa' : 'Cleared')
                                : formatTzs(learner.balance),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (access.canViewCanteen && !access.canManageStaff) ...[
                    const SizedBox(height: Space.md),
                    ShuleGlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(sw ? 'Shughuli za Kadi ya Canteen Hivi Karibuni' : 'Recent canteen card activity', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: Space.xs),
                          if (canteenOrders.isEmpty)
                            Text(
                              sw
                                  ? 'Hakununuzi za hivi karibuni za kadi hii ya mwanafunzi.'
                                  : 'No recent canteen purchases on this student card.',
                              style: Theme.of(context).textTheme.bodySmall,
                            )
                          else
                            for (final order in canteenOrders)
                              FactRow(label: '${order.item} (${order.timeLabel})', value: formatTzs(order.amount)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: Space.md),
                  ShuleGlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sw ? 'Mlezi na Shule' : 'Guardian & campus', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: Space.xs),
                        FactRow(label: sw ? 'Mlezi' : 'Guardian', value: learner.guardianName),
                        FactRow(label: sw ? 'Simu' : 'Phone', value: learner.guardianPhone),
                        if (access.canViewAcademics || access.canViewFinance)
                          FactRow(label: sw ? 'Barua pepe' : 'Email', value: learner.guardianEmail),
                        if (extra.hostel.isNotEmpty &&
                            (access.canViewHostels || access.canViewAcademics))
                          FactRow(label: sw ? 'Bweni' : 'Hostel wing', value: extra.hostel),
                        if (extra.route.isNotEmpty &&
                            (access.canViewTransport || access.canViewAcademics))
                          FactRow(label: sw ? 'Njia ya Basi' : 'Bus route', value: extra.route),
                      ],
                    ),
                  ),
                  // Strict RBAC: ONLY Admin & Teacher see NECTA academic scores!
                  if (access.canViewAcademics) ...[
                    const SizedBox(height: Space.md),
                    ShuleGlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  sw ? 'Masomo ya O-Level ya NECTA' : 'NECTA O-Level subjects',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              StatusPill(
                                label: sw ? '${result.average.toStringAsFixed(1)}% · ${result.points} pointi' : '${result.average.toStringAsFixed(1)}% · ${result.points} pts',
                                background: tokens.blueWash,
                                foreground: tokens.blueInk,
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.sm),
                          for (final entry in scores.entries)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      entry.key,
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),
                                  Text(
                                    '${entry.value}%',
                                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                  ),
                                  const SizedBox(width: Space.sm),
                                  Container(
                                    width: 28,
                                    height: 28,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: tokens.blueWash,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      NectaGrading.gradeLetter(entry.value),
                                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                            color: tokens.blueInk,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  // 4-Department Auto Student Clearance (Admin, Bursar & Academic Teachers)
                  if (access.canViewAcademics || access.canViewFinance) ...[
                    const SizedBox(height: Space.md),
                    Builder(
                      builder: (context) {
                        final clearance = widget.workspace.clearanceFor(learner);
                        return ShuleGlassCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      sw ? 'Utoaji wa Idara 4 Kiotomatiki' : '4-Dept Auto Clearance',
                                      style: Theme.of(context).textTheme.titleMedium,
                                    ),
                                  ),
                                  StatusPill(
                                    label: clearance.allCleared
                                        ? (sw ? 'ZIMEFANIKIWA' : 'CLEARED')
                                        : (sw ? 'ZINASUBIRI' : 'PENDING'),
                                    background: (clearance.allCleared ? tokens.success : tokens.warning)
                                        .withValues(alpha: 0.16),
                                    foreground: clearance.allCleared ? tokens.success : tokens.warning,
                                  ),
                                ],
                              ),
                              const SizedBox(height: Space.xs),
                              FactRow(
                                label: sw ? '1. Mhasibu / Ada' : '1. Bursar / Fees',
                                value: clearance.feesCleared
                                    ? (sw ? 'Zimekwamilika' : 'Cleared')
                                    : (access.canViewFinance
                                        ? (sw
                                            ? 'Inasubiri (${formatTzs(clearance.feeBalance)})'
                                            : 'Pending (${formatTzs(clearance.feeBalance)})')
                                        : (sw ? 'Inasubiri kuchunguzwa' : 'Pending review')),
                              ),
                              FactRow(
                                label: sw ? '2. Maktaba (Vitabu vya TIE)' : '2. Library (TIE Books)',
                                value: clearance.libraryCleared
                                    ? (sw ? 'Zimekwamilika' : 'Cleared')
                                    : (sw
                                        ? '${clearance.unreturnedBookCount} hazijarudishwa'
                                        : '${clearance.unreturnedBookCount} unreturned'),
                              ),
                              FactRow(
                                label: sw ? '3. Kibali cha Geti / Shule' : '3. Gate Pass / Campus',
                                value: clearance.gateCleared
                                    ? (sw ? 'Zimekwamilika' : 'Cleared')
                                    : (sw ? 'Nje kwa Exeat' : 'Out on Exeat'),
                              ),
                              FactRow(
                                label: sw ? '4. Pointi za Tabia' : '4. Conduct Score',
                                value: '${clearance.conductPoints}/100 (${clearance.conductCleared ? (sw ? 'Zimekwamilika' : 'Cleared') : (sw ? 'Zinahitaji Kuchunguzwa' : 'Review')})',
                              ),
                              if (access.canPrintReportCards || access.canPrintFeeDocs) ...[
                                const SizedBox(height: Space.sm),
                                OutlinedButton.icon(
                                  onPressed: () => showShulePdfActionSheet(
                                    context: context,
                                    title: sw ? 'Cheti cha Kufunga Akaunti ya Mwanafunzi' : 'Student Clearance Certificate',
                                    subtitle: sw ? '${learner.name} · Fomu ya Idara 4' : '${learner.name} · 4-Department Clearance Form',
                                    onShare: () => ShulePdfService.shareDocument(
                                      name: 'Clearance_${learner.id}.pdf',
                                      build: () => ShulePdfService.buildClearanceCertificatePdf(
                                        learner: learner,
                                        clearance: clearance,
                                      ),
                                    ),
                                    onPrint: () => ShulePdfService.printDocument(
                                      name: 'Clearance_${learner.id}.pdf',
                                      build: () => ShulePdfService.buildClearanceCertificatePdf(
                                        learner: learner,
                                        clearance: clearance,
                                      ),
                                    ),
                                  ),
                                  icon: const Icon(Icons.verified_outlined, size: 18),
                                  label: Text(sw ? 'Shiriki / Chapisha PDF ya Utoaji' : 'Share / Print Clearance PDF'),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _PassportAvatar extends StatelessWidget {
  const _PassportAvatar({
    required this.initials,
    required this.bytes,
    this.photoUrl = '',
    required this.size,
  });

  final String initials;
  final Uint8List? bytes;
  final String photoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final photoBytes = bytes;
    final hasRemotePhoto = photoUrl.startsWith('http://') || photoUrl.startsWith('https://');
    final displayPhotoUrl = hasRemotePhoto
        ? SchoolFirebaseConfig.cloudinaryThumb(photoUrl, size: 200)
        : '';
    final fallback = Text(
      initials,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: tokens.onGradient,
            fontWeight: FontWeight.w800,
          ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: tokens.blueHeroGradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tokens.glassBorder, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: photoBytes != null
          ? Image.memory(photoBytes, width: size, height: size, fit: BoxFit.cover)
          : hasRemotePhoto
              ? Image.network(
                  displayPhotoUrl,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Center(child: fallback),
                )
              : fallback,
    );
  }
}
