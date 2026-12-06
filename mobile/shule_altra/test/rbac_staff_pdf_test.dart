import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/app/session.dart';
import 'package:shule_altra_mobile/data/demo_school_store.dart';
import 'package:shule_altra_mobile/design/theme.dart';
import 'package:shule_altra_mobile/design/widgets.dart';
import 'package:shule_altra_mobile/screens/campus.dart';
import 'package:shule_altra_mobile/screens/learner_detail.dart';
import 'package:shule_altra_mobile/screens/register.dart';
import 'package:shule_altra_mobile/services/device_services.dart';

import 'fake_gateway.dart';

void main() {
  group('Strict Role-Based Access Control (RBAC)', () {
    test('non-academic roles cannot access academics or print report cards', () {
      for (final role in const ['HOSTEL', 'TRANSPORT', 'BURSAR', 'CANTEEN']) {
        final access = RoleAccess.forRole(role);
        expect(access.canViewAcademics, isFalse, reason: '$role must not see academic grades');
        expect(access.canPrintReportCards, isFalse, reason: '$role must not print report cards');
      }
    });

    test('non-finance roles cannot access tuition balances or fee statements', () {
      for (final role in const ['HOSTEL', 'TRANSPORT', 'TEACHER', 'CANTEEN']) {
        final access = RoleAccess.forRole(role);
        expect(access.canViewFinance, isFalse, reason: '$role must not see tuition balances');
        expect(access.canPrintFeeDocs, isFalse, reason: '$role must not print fee statements');
      }
    });

    test('only ADMIN can manage staff accounts and enrol learners', () {
      expect(RoleAccess.forRole('ADMIN').canManageStaff, isTrue);
      expect(RoleAccess.forRole('ADMIN').canEnrolLearners, isTrue);
      for (final role in const ['TEACHER', 'BURSAR', 'HOSTEL', 'TRANSPORT', 'CANTEEN']) {
        final access = RoleAccess.forRole(role);
        expect(access.canManageStaff, isFalse, reason: '$role must not manage staff');
        expect(access.canEnrolLearners, isFalse, reason: '$role must not enrol learners');
      }
    });

    testWidgets('Hostel Warden learner dossier hides NECTA grades and tuition fees', (tester) async {
      final workspace = SchoolWorkspace();
      workspace.setActiveStaff(
        SchoolProfile.demoRoles.firstWhere((r) => r.role == 'HOSTEL'),
      );
      final boarder = workspace.learners.firstWhere((l) => l.type == 'Boarder');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showLearnerDetail(
                  context: context,
                  workspace: workspace,
                  learnerId: boarder.id,
                ),
                child: const Text('Open dossier'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open dossier'));
      await tester.pumpAndSettle();

      expect(find.text('Hostel Warden restricted view'), findsOneWidget);
      expect(find.text('NECTA O-Level subjects'), findsNothing);
      expect(find.text('Report card'), findsNothing);
      expect(find.text('Fee account'), findsNothing);
      expect(find.text('Fee statement'), findsNothing);
      expect(find.text('Record payment'), findsNothing);
      expect(find.text('Student ID'), findsOneWidget);
    });
  });

  group('Admin Staff & Access Management', () {
    test('staff roster uses Shule Altra domain and supports add, role change & suspend', () {
      final workspace = SchoolWorkspace();
      expect(
        workspace.staffRoster.every((s) => s.email.endsWith('@shule.pro') || s.email.endsWith('@shulealtra.ac.tz')),
        isTrue,
        reason: 'Every demo staff address should use a Shule Altra demo domain',
      );

      final initialCount = workspace.staffRoster.length;
      final added = workspace.addStaffMember(
        fullName: 'Mwl. Neema Omari',
        role: 'HOSTEL',
        department: 'Boarding & Hostels',
        title: 'Assistant Girls Warden',
        email: 'neema.omari@shulealtra.ac.tz',
        phone: '+255 715 442 190',
      );
      expect(workspace.staffRoster.length, initialCount + 1);
      expect(added.role, 'HOSTEL');
      expect(added.active, isTrue);

      workspace.updateStaffRole(
        staffId: added.id,
        role: 'TRANSPORT',
        department: 'Campus Transport',
        title: 'Fleet Supervisor',
      );
      final updated = workspace.staffRoster.firstWhere((s) => s.id == added.id);
      expect(updated.role, 'TRANSPORT');
      expect(updated.department, 'Campus Transport');

      workspace.toggleStaffStatus(added.id);
      expect(workspace.staffRoster.firstWhere((s) => s.id == added.id).active, isFalse);
      expect(workspace.auditTrail.first.action, 'Suspended staff account');
    });

    testWidgets('CampusScreen renders Admin People & Role Governance controls', (tester) async {
      final workspace = SchoolWorkspace();
      workspace.setActiveStaff(
        SchoolProfile.demoRoles.firstWhere((r) => r.role == 'ADMIN'),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: CampusScreen(workspace: workspace),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('People & Role Governance'), findsOneWidget);
      expect(find.text('Add staff'), findsOneWidget);
      expect(find.text('Staff directory'), findsOneWidget);
    });
  });

  group('No white-on-white FilterChips on Learners Register', () {
    testWidgets('RegisterScreen uses high-contrast ChoicePills instead of FilterChip', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final workspace = SchoolWorkspace();
      final session = AppSession(FakeGateway());
      await session.start();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: RegisterScreen(
              session: session,
              workspace: workspace,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FilterChip), findsNothing);
      expect(find.byType(ChoicePill), findsWidgets);
      expect(find.text('Boarder'), findsWidgets);
      expect(find.text('Owes fees'), findsOneWidget);
    });
  });

  group('Website-Exact Vector PDF Generation', () {
    test('all official Shule Altra PDF builders return valid PDF byte streams', () async {
      final workspace = SchoolWorkspace();
      final learner = workspace.learners.first;

      final ledger = await ShulePdfService.buildFeeLedgerPdf(
        transactions: workspace.transactions,
        cohortSize: workspace.learners.length,
      );
      final reportCard = await ShulePdfService.buildReportCardPdf(
        learner: learner,
        scores: workspace.scoresFor(learner.id),
        result: workspace.resultFor(learner.id),
      );
      final feeStatement = await ShulePdfService.buildFeeStatementPdf(
        learner: learner,
        annualFee: workspace.annualFeeFor(learner),
        paid: workspace.paidFor(learner),
        transactions: workspace.transactions,
      );
      final idCard = await ShulePdfService.buildStudentIdCardPdf(learner: learner);
      final hostelRegister = await ShulePdfService.buildClassRegisterPdf(
        title: 'Boarding Hostels Register',
        learners: workspace.learners.take(15).toList(),
        attendanceOf: workspace.attendanceFor,
        includeBalances: false,
      );
      final timetable = await ShulePdfService.buildTimetablePdf(
        className: 'Form 4',
        stream: 'A',
      );

      for (final bytes in [ledger, reportCard, feeStatement, idCard, hostelRegister, timetable]) {
        expect(bytes.length, greaterThan(1500));
        expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
      }
    });
  });
}
