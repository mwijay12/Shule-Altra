/// Role-Scoped Reports & Native Android Printing Center — builds full-bleed
/// website-exact Shule Altra vector PDFs filtered strictly by `RoleAccess`.
library;

import 'package:flutter/material.dart';

import '../app/locale_controller.dart';
import '../data/demo_school_store.dart';
import '../design/glass.dart';
import '../design/tokens.dart';
import '../design/widgets.dart';
import '../services/device_services.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key, required this.workspace});

  final SchoolWorkspace workspace;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(sw ? 'Ripoti na Uchapishaji' : 'Reports & Printing')),
      body: ShuleBackdrop(
        child: ListenableBuilder(
          listenable: workspace,
          builder: (context, _) {
            final access = workspace.access;
            final topLearner = workspace.learners.isNotEmpty ? workspace.learners.first : null;
            final defaulters =
                workspace.learners.where((l) => (l.balance ?? 0) > 0).toList();
            final boarders =
                workspace.learners.where((l) => l.type == 'Boarder').toList();
            final riders =
                workspace.learners.where((l) => l.type != 'Boarder').toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
              children: [
                Notice(
                  tone: NoticeTone.info,
                  title: sw ? 'Shiriki, Pakua au Chapisha PDF Rasmi' : 'Share, Download or Print Official PDFs',
                  body: sw
                      ? 'Karatasi na nembo kamili ya ${workspace.identity.shortName}. Gusa Shiriki kutuma moja kwa moja kwa WhatsApp au kuhifadhi kwenye simu, au Gusa Chapisha kwa uchapishaji wa Android.'
                      : 'Full-bleed ${workspace.identity.shortName} letterhead & logo. Tap Share to send directly via WhatsApp / save to phone, or tap Print for native Android printing.',
                ),
                const SizedBox(height: Space.lg),
                SectionHead(title: sw ? 'PDF za Taasisi' : 'Institutional PDFs', trailing: sw ? 'Shiriki · Chapisha' : 'Share · Print'),
                const SizedBox(height: Space.sm),
                if (access.canPrintFeeDocs) ...[
                  _PrintTile(
                    icon: Icons.account_balance_wallet_rounded,
                    title: sw ? 'Daftari la Ukusanyaji wa Ada' : 'Fee Collection Ledger',
                    subtitle: sw ? '${workspace.transactions.length} risiti za ClickPesa na benki zilizorekodiwa' : '${workspace.transactions.length} captured ClickPesa & bank receipts',
                    onShare: () => ShulePdfService.shareDocument(
                      name: 'ShuleAltra_Fee_Collection_Ledger.pdf',
                      build: () => ShulePdfService.buildFeeLedgerPdf(
                        transactions: workspace.transactions,
                        cohortSize: workspace.learners.length,
                      ),
                    ),
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Fee_Collection_Ledger.pdf',
                      build: () => ShulePdfService.buildFeeLedgerPdf(
                        transactions: workspace.transactions,
                        cohortSize: workspace.learners.length,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  _PrintTile(
                    icon: Icons.receipt_long_rounded,
                    title: sw ? 'Salio Linasubiri & Wadaiwa' : 'Pending Balances & Defaulters',
                    subtitle: sw ? '${defaulters.length} wanafunzi wenye salio la TZS wazi' : '${defaulters.length} learners with open TZS balances',
                    onShare: () => ShulePdfService.shareDocument(
                      name: 'ShuleAltra_Fee_Defaulters.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: sw ? 'Sajili ya Ukusanyaji wa Ada na Wadaiwa' : 'Fee Collection & Defaulters Register',
                        learners: defaulters,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: true,
                      ),
                    ),
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Fee_Defaulters.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: sw ? 'Sajili ya Ukusanyaji wa Ada na Wadaiwa' : 'Fee Collection & Defaulters Register',
                        learners: defaulters,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                if (access.canViewCanteen) ...[
                  _PrintTile(
                    icon: Icons.soup_kitchen_rounded,
                    title: sw ? 'Ripoti ya Ukaguzi wa Chakula, Mafuta & Wasambazaji' : 'Food, Fuel & Suppliers Audit Report',
                    subtitle: sw ? '${workspace.foodStock.length} chakula cha msingi na mafuta · ${workspace.foodDeliveries.length} mizigo ya wasambazaji' : '${workspace.foodStock.length} staples & fuel · ${workspace.foodDeliveries.length} supplier deliveries',
                    onShare: () => ShulePdfService.shareDocument(
                      name: 'ShuleAltra_Food_Kitchen_Audit.pdf',
                      build: () => ShulePdfService.buildFoodKitchenReportPdf(workspace: workspace),
                    ),
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Food_Kitchen_Audit.pdf',
                      build: () => ShulePdfService.buildFoodKitchenReportPdf(workspace: workspace),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                if (access.canViewHostels) ...[
                  _PrintTile(
                    icon: Icons.bed_rounded,
                    title: sw ? 'Sajili ya Bweni' : 'Boarding Hostels Register',
                    subtitle: sw ? '${boarders.length} walezi katika bweni ${workspace.hostels.length} (mawasiliano ya dharura, bila ada)' : '${boarders.length} boarders across ${workspace.hostels.length} wings (emergency contacts, no fees)',
                    onShare: () => ShulePdfService.shareDocument(
                      name: 'ShuleAltra_Boarding_Register.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: sw ? 'Sajili ya Bweni' : 'Boarding Hostels Register',
                        learners: boarders,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: false,
                      ),
                    ),
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Boarding_Register.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: sw ? 'Sajili ya Bweni' : 'Boarding Hostels Register',
                        learners: boarders,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: false,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                if (access.canViewTransport) ...[
                  _PrintTile(
                    icon: Icons.directions_bus_rounded,
                    title: sw ? 'Orodha ya Abiria wa Usafiri' : 'Transport Riders Manifest',
                    subtitle: sw ? '${riders.length} abiria wa mchana katika njia ${workspace.routes.length} za basi (mawasiliano ya kuchukua pekee)' : '${riders.length} day riders across ${workspace.routes.length} bus routes (pickup contacts only)',
                    onShare: () => ShulePdfService.shareDocument(
                      name: 'ShuleAltra_Transport_Manifest.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: sw ? 'Orodha Rasmi ya Abiria wa Usafiri wa Shule' : 'School Transport Riders Manifest',
                        learners: riders,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: false,
                      ),
                    ),
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Transport_Manifest.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: sw ? 'Orodha Rasmi ya Abiria wa Usafiri wa Shule' : 'School Transport Riders Manifest',
                        learners: riders,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: false,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                if (access.canViewAcademics || access.canManageStaff) ...[
                  _PrintTile(
                    icon: Icons.groups_rounded,
                    title: sw ? 'Sajili Rasmi ya Wanafunzi & Uhamaji' : 'Official Learners & Attendance Register',
                    subtitle: sw
                        ? '${workspace.learners.length} wanafunzi · ${workspace.presentCount} wapo · ${workspace.absentCount} hawapo'
                        : '${workspace.learners.length} learners · ${workspace.presentCount} present · ${workspace.absentCount} absent',
                    onShare: () => ShulePdfService.shareDocument(
                      name: 'ShuleAltra_Learners_Register.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: sw ? 'Sajili Rasmi ya Wanafunzi & Uhamaji' : 'Official Learners & Attendance Register',
                        learners: workspace.learners,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: access.canViewFinance,
                      ),
                    ),
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Learners_Register.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: sw ? 'Sajili Rasmi ya Wanafunzi & Uhamaji' : 'Official Learners & Attendance Register',
                        learners: workspace.learners,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: access.canViewFinance,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                if (access.canPrintReportCards) ...[
                  _PrintTile(
                    icon: Icons.table_chart_rounded,
                    title: sw ? 'Ratiba Kuu ya Shule Yote (Mlalo)' : 'Whole-School Master Timetable (Landscape)',
                    subtitle: sw ? 'Darasa 1–4 zote × Mikondo A–C + Jedwali la Ugawaji wa Walimu' : 'All Forms 1–4 × Streams A–C + Subject Teacher Allocation Matrix',
                    onShare: () => ShulePdfService.shareDocument(
                      name: 'ShuleAltra_WholeSchool_Master_Timetable.pdf',
                      build: () => ShulePdfService.buildWholeSchoolTimetablePdf(workspace: workspace),
                    ),
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_WholeSchool_Master_Timetable.pdf',
                      build: () => ShulePdfService.buildWholeSchoolTimetablePdf(workspace: workspace),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  _PrintTile(
                    icon: Icons.calendar_view_week_rounded,
                    title: sw ? 'Ratiba ya Darasa 4 Mkondo A (Mlalo)' : 'Form 4 Stream A Timetable (Landscape)',
                    subtitle: sw ? 'Ratiba ya ukurasa mmoja Jumatatu–Ijumaa yenye mapumziko na walimu' : 'Single-page Mon–Fri full-width schedule with breaks & teachers',
                    onShare: () => ShulePdfService.shareDocument(
                      name: 'ShuleAltra_Form4A_Timetable.pdf',
                      build: () => ShulePdfService.buildTimetablePdf(
                        className: 'Form 4',
                        stream: 'A',
                        workspace: workspace,
                      ),
                    ),
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Form4A_Timetable.pdf',
                      build: () => ShulePdfService.buildTimetablePdf(
                        className: 'Form 4',
                        stream: 'A',
                        workspace: workspace,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                if (topLearner != null) ...[
                  const SizedBox(height: Space.md),
                  SectionHead(title: sw ? 'Mfano wa vyeti vya wanafunzi' : 'Sample student documents'),
                  const SizedBox(height: Space.sm),
                  if (access.canPrintReportCards) ...[
                    _PrintTile(
                      icon: Icons.workspace_premium_rounded,
                      title: sw ? 'Kitabu cha Matokeo cha NECTA (${topLearner.name})' : 'NECTA Report Card (${topLearner.name})',
                      subtitle: sw ? 'Alama za masomo, madaraja A–F, Ngazi na saini' : 'Subject scores, grades A–F, Division & signature block',
                      onShare: () => ShulePdfService.shareDocument(
                        name: 'ReportCard_${topLearner.id}.pdf',
                        build: () => ShulePdfService.buildReportCardPdf(
                          learner: topLearner,
                          scores: workspace.scoresFor(topLearner.id),
                          result: workspace.resultFor(topLearner.id),
                        ),
                      ),
                      onPrint: () => ShulePdfService.printDocument(
                        name: 'ReportCard_${topLearner.id}.pdf',
                        build: () => ShulePdfService.buildReportCardPdf(
                          learner: topLearner,
                          scores: workspace.scoresFor(topLearner.id),
                          result: workspace.resultFor(topLearner.id),
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                  if (access.canPrintFeeDocs) ...[
                    _PrintTile(
                      icon: Icons.payments_rounded,
                      title: sw ? 'Taarifa ya Ada ya Mwanafunzi (${topLearner.name})' : 'Student Fee Statement (${topLearner.name})',
                      subtitle: sw ? 'Ada ya mwaka, jumla iliyolipwa, salio na risiti' : 'Annual billed, total paid, balance due & receipts',
                      onShare: () => ShulePdfService.shareDocument(
                        name: 'FeeStatement_${topLearner.id}.pdf',
                        build: () => ShulePdfService.buildFeeStatementPdf(
                          learner: topLearner,
                          annualFee: workspace.annualFeeFor(topLearner),
                          paid: workspace.paidFor(topLearner),
                          transactions: workspace.transactions,
                        ),
                      ),
                      onPrint: () => ShulePdfService.printDocument(
                        name: 'FeeStatement_${topLearner.id}.pdf',
                        build: () => ShulePdfService.buildFeeStatementPdf(
                          learner: topLearner,
                          annualFee: workspace.annualFeeFor(topLearner),
                          paid: workspace.paidFor(topLearner),
                          transactions: workspace.transactions,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                  if (access.canPrintIdCards)
                    _PrintTile(
                      icon: Icons.badge_rounded,
                      title: sw ? 'Kiti cha Kitambulisho cha Mwanafunzi (${topLearner.name})' : 'Student ID Card (${topLearner.name})',
                      subtitle: sw ? 'Karata ya kuchapisha ISO ID-1 yenye picha ya pasipoti na simu ya dharura' : 'ISO ID-1 print sheet with passport photo & emergency phone',
                      onShare: () => ShulePdfService.shareDocument(
                        name: 'StudentID_${topLearner.id}.pdf',
                        build: () => ShulePdfService.buildStudentIdCardPdf(
                          learner: topLearner,
                          photoBytes: workspace.photoFor(topLearner.id),
                        ),
                      ),
                      onPrint: () => ShulePdfService.printDocument(
                        name: 'StudentID_${topLearner.id}.pdf',
                        build: () => ShulePdfService.buildStudentIdCardPdf(
                          learner: topLearner,
                          photoBytes: workspace.photoFor(topLearner.id),
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PrintTile extends StatelessWidget {
  const _PrintTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onShare,
    required this.onPrint,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onShare;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    final sw = ShuleLocaleScope.isSwahiliOf(context);
    return ShuleGlassCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: () => showShulePdfActionSheet(
        context: context,
        title: title,
        subtitle: subtitle,
        onShare: onShare,
        onPrint: onPrint,
      ),
      child: Row(
        children: [
          ShuleGlyph(icon: icon, size: 44),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15)),
                const SizedBox(height: 2),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          IconButton(
            tooltip: sw ? 'Shiriki au pakua PDF' : 'Share or download PDF',
            onPressed: onShare,
            icon: Icon(Icons.share_rounded, color: tokens.primary, size: 20),
          ),
          IconButton(
            tooltip: sw ? 'Chapisha PDF' : 'Print PDF',
            onPressed: onPrint,
            icon: Icon(Icons.print_rounded, color: tokens.blueInk, size: 20),
          ),
        ],
      ),
    );
  }
}
