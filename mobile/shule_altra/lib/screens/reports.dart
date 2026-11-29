/// Role-Scoped Reports & Native Android Printing Center — builds full-bleed
/// website-exact Shule Altra vector PDFs filtered strictly by `RoleAccess`.
library;

import 'package:flutter/material.dart';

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
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: const Text('Reports & Printing')),
      body: ShuleBackdrop(
        child: ListenableBuilder(
          listenable: workspace,
          builder: (context, _) {
            final access = workspace.access;
            final topLearner = workspace.learners.first;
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
                  title: 'Website-Exact Vector PDFs Ready',
                  body:
                      'Full-bleed ${SchoolProfile.schoolName} letterhead, vector crest, structured summary bands, and clean zebra tables — filtered to ${workspace.activeStaff.label} permissions.',
                ),
                const SizedBox(height: Space.lg),
                const SectionHead(title: 'Institutional PDFs', trailing: 'Vector A4'),
                const SizedBox(height: Space.sm),
                if (access.canPrintFeeDocs) ...[
                  _PrintTile(
                    icon: Icons.account_balance_wallet_rounded,
                    title: 'Fee Collection Ledger',
                    subtitle: '${workspace.transactions.length} captured ClickPesa & bank receipts',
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
                    title: 'Pending Balances & Defaulters',
                    subtitle: '${defaulters.length} learners with open TZS balances',
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Fee_Defaulters.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: 'Fee Collection & Defaulters Register',
                        learners: defaulters,
                        attendanceOf: workspace.attendanceFor,
                        includeBalances: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                if (access.canViewHostels) ...[
                  _PrintTile(
                    icon: Icons.bed_rounded,
                    title: 'Boarding Hostels Register',
                    subtitle: '${boarders.length} boarders across 5 wings (emergency contacts, no fees)',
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
                  const SizedBox(height: Space.sm),
                ],
                if (access.canViewTransport) ...[
                  _PrintTile(
                    icon: Icons.directions_bus_rounded,
                    title: 'Transport Riders Manifest',
                    subtitle: '${riders.length} day riders across 5 bus routes (pickup contacts only)',
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Transport_Manifest.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: 'School Transport Riders Manifest',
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
                    title: 'Official Learners & Attendance Register',
                    subtitle:
                        '${workspace.learners.length} learners · ${workspace.presentCount} present · ${workspace.absentCount} absent',
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Learners_Register.pdf',
                      build: () => ShulePdfService.buildClassRegisterPdf(
                        title: 'Official Learners & Attendance Register',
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
                    icon: Icons.calendar_view_week_rounded,
                    title: 'Weekly Class Timetable (Landscape)',
                    subtitle: 'Form 4 Stream A · Monday – Friday schedule',
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'ShuleAltra_Form4A_Timetable.pdf',
                      build: () => ShulePdfService.buildTimetablePdf(
                        className: 'Form 4',
                        stream: 'A',
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                ],
                const SizedBox(height: Space.md),
                const SectionHead(title: 'Sample student documents'),
                const SizedBox(height: Space.sm),
                if (access.canPrintReportCards) ...[
                  _PrintTile(
                    icon: Icons.workspace_premium_rounded,
                    title: 'NECTA Report Card (${topLearner.name})',
                    subtitle: 'Subject scores, grades A–F, Division & signature block',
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
                    title: 'Student Fee Statement (${topLearner.name})',
                    subtitle: 'Annual billed, total paid, balance due & receipts',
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
                    title: 'Student ID Card (${topLearner.name})',
                    subtitle: 'ISO ID-1 print sheet with passport photo & emergency phone',
                    onPrint: () => ShulePdfService.printDocument(
                      name: 'StudentID_${topLearner.id}.pdf',
                      build: () => ShulePdfService.buildStudentIdCardPdf(
                        learner: topLearner,
                        photoBytes: workspace.photoFor(topLearner.id),
                      ),
                    ),
                  ),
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
    required this.onPrint,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuleTokens.of(context);
    return ShuleGlassCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: onPrint,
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
          Icon(Icons.print_rounded, color: tokens.blueInk),
        ],
      ),
    );
  }
}
