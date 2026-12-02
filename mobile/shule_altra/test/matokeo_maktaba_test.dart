import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_altra_mobile/app/session.dart';
import 'package:shule_altra_mobile/data/demo_school_store.dart';
import 'package:shule_altra_mobile/data/sample_gateway.dart';
import 'package:shule_altra_mobile/design/theme.dart';
import 'package:shule_altra_mobile/design/widgets.dart';
import 'package:shule_altra_mobile/screens/ai_assistant.dart';
import 'package:shule_altra_mobile/screens/campus_care.dart';
import 'package:shule_altra_mobile/screens/modules.dart';
import 'package:shule_altra_mobile/screens/school_day.dart';
import 'package:shule_altra_mobile/services/device_services.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Two-Way Matokeo Exam Engine', () {
    test('computes 4-decimal NECTA class GPA, division counts, and subject averages', () {
      final ws = SchoolWorkspace();
      final gpa = ws.classGpaFor('Form 4');
      expect(gpa, inInclusiveRange(1.0, 5.0));

      final divs = ws.divisionCountsFor('Form 4');
      final totalCandidates = divs.values.fold<int>(0, (a, b) => a + b);
      final form4Count = ws.learners.where((l) => l.className == 'Form 4').length;
      expect(totalCandidates, form4Count);

      final subjects = ws.subjectPerformanceFor('Form 4');
      expect(subjects, isNotEmpty);
      for (var i = 1; i < subjects.length; i++) {
        expect(subjects[i - 1].average, greaterThanOrEqualTo(subjects[i].average));
      }
    });

    test('supports switching active exam window, publishing, locking, and reopening', () {
      final ws = SchoolWorkspace();
      expect(ws.activeTerm, 'Term 2');
      expect(ws.activeExamType, 'Annual');
      expect(ws.activeExamSession.status, 'open_entry');

      ws.setActiveExam(term: 'Term 3', examType: 'Mock');
      expect(ws.activeTerm, 'Term 3');
      expect(ws.activeExamType, 'Mock');
      expect(ws.activeExamSession.id, '2026_term3_mock');

      ws.publishActiveExamSession();
      expect(ws.activeExamSession.status, 'published');
      expect(ws.isActiveExamLocked, isFalse);

      ws.publishActiveExamSession(lock: true);
      expect(ws.activeExamSession.status, 'locked');
      expect(ws.isActiveExamLocked, isTrue);

      ws.reopenActiveExamSession();
      expect(ws.activeExamSession.status, 'open_entry');
      expect(ws.isActiveExamLocked, isFalse);
    });

    test('non-admin cannot overwrite marks when exam session is locked', () {
      final ws = SchoolWorkspace();
      final learner = ws.learners.first;
      ws.updateScore(learner.id, 'Physics', 81);
      expect(ws.scoresFor(learner.id)['Physics'], 81);

      ws.publishActiveExamSession(lock: true);
      final teacher = SchoolProfile.demoRoles.firstWhere((r) => r.role == 'TEACHER');
      ws.setActiveStaff(teacher);

      ws.updateScore(learner.id, 'Physics', 40);
      expect(ws.scoresFor(learner.id)['Physics'], 81);
    });
  });

  group('Maktaba ya Shule & AI Paper Context', () {
    testWidgets('renders Maktaba tab, filters items, and pins paper context into AI', (tester) async {
      final ws = SchoolWorkspace();
      final session = AppSession(SampleGateway());
      var openedAi = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SchoolDayScreen(
              session: session,
              workspace: ws,
              initialTab: SchoolDayTab.library,
              onOpenAi: () => openedAi = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Maktaba ya Shule'), findsOneWidget);
      expect(find.text('CSEE 2025: Physics Paper 1 (031/1)'), findsOneWidget);

      final askAiBtn = find.text('Uliza AI').first;
      await tester.ensureVisible(askAiBtn);
      await tester.pumpAndSettle();
      await tester.tap(askAiBtn);
      await tester.pumpAndSettle();

      expect(openedAi, isTrue);
      expect(ws.aiPaperContext, isNotNull);
      expect(ws.aiPaperContext!.title, contains('Physics Paper 1'));

      // Render AI Assistant and verify active paper context pill + study levels appear.
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: AiAssistantScreen(workspace: ws, embedded: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Regarding: CSEE 2025: Physics Paper 1'), findsOneWidget);
      expect(find.text('Form 1–4'), findsOneWidget);
      expect(find.text('Form 5–6'), findsOneWidget);

      // Dismiss paper context pill.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(ws.aiPaperContext, isNull);
    });
  });

  group('Google Sandbox, 5-Min Pitch Studio & Teacher Duties', () {
    test('enters local-only Google Sandbox and customizes White-Label PDF identity', () async {
      final ws = SchoolWorkspace();
      await ws.enterGoogleSandbox(
        name: 'Mwl. Juma Hassan',
        email: 'juma@stfrancis.ac.tz',
        notifyLeadHub: false,
      );
      expect(ws.isSandboxTester, isTrue);
      expect(ws.isLive, isFalse);
      expect(ws.canPreviewRoles, isTrue);
      expect(ws.sandboxVisitorEmail, 'juma@stfrancis.ac.tz');

      ws.customizePitchIdentity(
        name: 'St. Francis High School',
        district: 'Tegeta',
        region: 'Dar es Salaam',
        centerId: 'S0184',
      );
      expect(ws.isPitchCustomized, isTrue);
      expect(ws.identity.name, 'ST. FRANCIS HIGH SCHOOL');
      expect(ShulePdfService.activeIdentity.name, 'ST. FRANCIS HIGH SCHOOL');

      ws.resetPitchIdentity();
      expect(ws.isPitchCustomized, isFalse);
      expect(ShulePdfService.activeIdentity.name, SchoolIdentity.fallback.name);
    });

    test('supports Class Teacher remarks, Conduct points, Clubs patron & TOD logbook', () {
      final ws = SchoolWorkspace();
      final learner = ws.learners.first;
      final beforePts = ws.extraFor(learner.id).conductPoints;

      ws.setClassTeacherRemark(learner.id, 'Strong Form 4 science captain.');
      expect(ws.classTeacherRemarkFor(learner.id), 'Strong Form 4 science captain.');

      ws.addConductNote(
        learner: learner,
        pointsDelta: -5,
        category: 'Attendance',
        note: 'Arrived 10 minutes late to evening prep.',
      );
      expect(ws.extraFor(learner.id).conductPoints, (beforePts - 5).clamp(0, 100));
      expect(ws.conductNotes.first.note, contains('evening prep'));

      final club = ws.clubs.first;
      ws.logClubSession(clubId: club.id, note: 'Completed regional robotics prototype.');
      expect(ws.clubs.first.latestNote, 'Completed regional robotics prototype.');

      ws.addTodLog(
        slot: 'Gate & Discipline',
        note: 'All day scholars cleared cleanly at 16:30.',
        status: 'Normal',
      );
      expect(ws.todLogs.first.slot, 'Gate & Discipline');
    });

    testWidgets('renders Teacher Duties tab with Class Teacher, Subjects, Clubs & TOD', (tester) async {
      final ws = SchoolWorkspace();
      final session = AppSession(SampleGateway());

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SchoolDayScreen(
              session: session,
              workspace: ws,
              initialTab: SchoolDayTab.duties,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Subject Teacher Loads'), findsOneWidget);
      expect(find.text('Clubs & Co-Curricular Patron'), findsOneWidget);
      expect(find.text('Science & Robotics Club'), findsOneWidget);
    });
  });

  group('Food & Kitchen, Logo Branding, Subject Scope, Transport & AI Commands', () {
    test('enforces Subject Teacher scope vs Academic Master & bulk score import', () {
      final ws = SchoolWorkspace();
      final teacher = SchoolProfile.demoRoles.firstWhere((r) => r.role == 'TEACHER');
      ws.setActiveStaff(teacher);

      expect(ws.isAcademicMaster, isFalse);
      expect(ws.canEditSubjectFor('Form 4', 'Physics'), isTrue);
      expect(ws.canEditSubjectFor('Form 4', 'History'), isFalse);

      final form4 = ws.learners.where((l) => l.className == 'Form 4').take(3).toList();
      final blocked = ws.bulkUpdateScores(
        subject: 'History',
        scoresByLearnerId: {for (final l in form4) l.id: 88},
      );
      expect(blocked, 0);

      final saved = ws.bulkUpdateScores(
        subject: 'Physics',
        scoresByLearnerId: {for (final l in form4) l.id: 89},
      );
      expect(saved, 3);
      expect(ws.scoresFor(form4.first.id)['Physics'], 89);

      ws.setTeacherAcademicMasterMode(true);
      expect(ws.canEditSubjectFor('Form 4', 'History'), isTrue);
    });

    test('tracks Food & Kitchen dry store, gas/mkaa, suppliers, meals & logo sync', () {
      final ws = SchoolWorkspace();
      final rice = ws.foodStock.firstWhere((s) => s.id == 'stk-rice');
      final initialQty = rice.quantity;
      ws.issueFoodStock(stockId: rice.id, amount: 20, mealLabel: 'Lunch');
      expect(ws.foodStock.firstWhere((s) => s.id == 'stk-rice').quantity, initialQty - 20);

      ws.recordFoodDelivery(
        supplierName: 'Kariakoo Millers',
        supplierPhone: '+255 712 000 111',
        itemName: 'Mchele',
        quantity: 100,
        unit: 'kg',
        totalCostTzs: 250000,
        status: 'Pending Invoice',
      );
      expect(ws.foodStock.firstWhere((s) => s.id == 'stk-rice').quantity, initialQty + 80);

      final dummyLogo = Uint8List.fromList(<int>[137, 80, 78, 71]);
      ws.customizePitchIdentity(name: 'Marian Girls High', logoBytes: dummyLogo);
      expect(ShulePdfService.activeLogoBytes, dummyLogo);
      expect(ShuleLogoMark.customLogoBytes, dummyLogo);
      ws.resetPitchIdentity();
      expect(ShulePdfService.activeLogoBytes, isNull);
      expect(ShuleLogoMark.customLogoBytes, isNull);

      ws.addTimetableLesson(
        'Monday',
        (time: '15:00', subject: 'Physics Lab', teacher: 'MWL. NEEMA'),
      );
      expect(ws.lessonsForDay('Monday').last.subject, 'Physics Lab');
    });

    testWidgets('AI executes live school commands and Role Analytics adapts per role', (tester) async {
      final ws = SchoolWorkspace();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: AiAssistantScreen(workspace: ws, embedded: true),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kitchen Stock'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Food & Kitchen Store'), findsOneWidget);

      // Role-scoped analytics for Teacher must NOT show Tuition / Fee Collection
      final teacher = SchoolProfile.demoRoles.firstWhere((r) => r.role == 'TEACHER');
      ws.setActiveStaff(teacher);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: AnalyticsScreen(workspace: ws),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('ACADEMIC ANALYTICS · TEACHER SCOPE'), findsOneWidget);
      expect(find.text('Fee Collection'), findsNothing);
    });
  });

  group('v0.7.0 Physical Library, Facilities, Campus Care, Rations, Clearance & Expanded AI', () {
    test('registers physical TIE books, borrows/returns/marks lost, and updates 4-dept Clearance & PDFs', () async {
      final ws = SchoolWorkspace();
      final learner = ws.learners.firstWhere(
        (l) => (l.balance ?? 0) == 0 && ws.unreturnedBooksFor(l.id).isEmpty,
      );
      final initialCount = ws.physicalBooks.length;

      final book = ws.registerPhysicalBook(
        title: 'TIE Biology Form 4',
        subject: 'Biology',
        formLevel: 'Form 4',
        code: 'TIE-BIO-F4',
        shelf: 'B2',
        totalCopies: 30,
        replacementCostTzs: 20000,
      );
      expect(ws.physicalBooks.length, initialCount + 1);
      expect(book.availableCopies, 30);

      final borrowed = ws.borrowPhysicalBook(
        bookId: book.id,
        learner: learner,
        copyCode: 'TIE-BIO-F4-01',
        dueDateLabel: 'End of Term',
      );
      expect(borrowed, isTrue);
      expect(ws.physicalBooks.first.availableCopies, 29);

      final blockedClearance = ws.clearanceFor(learner);
      expect(blockedClearance.libraryCleared, isFalse);
      expect(blockedClearance.unreturnedBookCount, greaterThanOrEqualTo(1));
      expect(blockedClearance.allCleared, isFalse);

      final loan = ws.bookLoans.first;
      ws.markBookLost(loan.id);
      expect(ws.unpaidBookFinesFor(learner.id), 20000);

      final pdfBytes = await ShulePdfService.buildClearanceCertificatePdf(
        learner: learner,
        clearance: ws.clearanceFor(learner),
      );
      expect(pdfBytes.length, greaterThan(500));

      ws.returnPhysicalBook(loan.id);
      expect(ws.physicalBooks.first.availableCopies, 30);
      expect(ws.unreturnedBooksFor(learner.id), isEmpty);

      final foodPdf = await ShulePdfService.buildFoodKitchenReportPdf(workspace: ws);
      expect(foodPdf.length, greaterThan(500));
    });

    test('manages Food rations/weekly menu, Facilities/Maintenance faults, and Sick Bay/Gate Pass', () {
      final ws = SchoolWorkspace();
      final rice = ws.foodStock.firstWhere((s) => s.id == 'stk-rice');
      expect(ws.daysRemainingFor(rice), greaterThan(0));
      ws.issueFoodStock(stockId: rice.id, amount: 15, mealLabel: 'Dinner');
      expect(ws.foodIssues.first.mealLabel, 'Dinner');

      ws.updateMenuDay(
        day: 'Monday',
        breakfast: 'Uji wa ulezi & Mandazi',
        lunch: 'Wali & Maharage',
        dinner: 'Ugali & Dagaa',
      );
      expect(ws.weeklyMenu.firstWhere((m) => m.day == 'Monday').dinner, 'Ugali & Dagaa');

      final openBefore = ws.openMaintenanceCount;
      ws.reportMaintenanceTicket(
        facilityName: 'Physics Lab',
        issue: 'Two gas taps leaking on bench 3',
        priority: 'Urgent',
        assignedFundi: 'Fundi Juma',
        estimatedCostTzs: 65000,
      );
      expect(ws.openMaintenanceCount, openBefore + 1);
      final ticket = ws.maintenanceTickets.first;
      ws.updateMaintenanceStatus(ticket.id, 'Fixed');
      expect(ws.openMaintenanceCount, openBefore);

      final student = ws.learners[2];
      ws.recordSickBayVisit(
        learner: student,
        symptoms: 'Headache & mild fever',
        treatment: 'Paracetamol + rest',
        disposition: 'Resting',
      );
      expect(ws.sickBayVisits.first.learnerId, student.id);
      ws.updateSickBayDisposition(ws.sickBayVisits.first.id, 'Returned to Class');

      ws.issueGatePass(
        learner: student,
        reason: 'Dental appointment',
        escortName: 'Parent',
        escortPhone: '+255712000222',
      );
      final pass = ws.gatePasses.first;
      ws.updateGatePassStatus(pass.id, 'Checked Out');
      expect(ws.clearanceFor(student).gateCleared, isFalse);
      ws.updateGatePassStatus(pass.id, 'Returned');
      expect(ws.clearanceFor(student).gateCleared, isTrue);
    });

    testWidgets('renders CampusCareScreen, InventoryScreen (Facilities) & AI executes new commands', (tester) async {
      final ws = SchoolWorkspace();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: CampusCareScreen(workspace: ws),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sick Bay & Gate Pass'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: InventoryScreen(workspace: ws),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Facilities & Maintenance'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: AiAssistantScreen(workspace: ws, embedded: true),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Monday Timetable'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Monday Timetable'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Add Physics on Monday at 15:15');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Added "Physics" to Monday timetable at 15:15'), findsOneWidget);
      expect(ws.lessonsForDay('Monday').any((l) => l.time == '15:15'), isTrue);

      await tester.enterText(find.byType(TextField), 'Who owes physical books?');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Physical TIE Library'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Open maintenance faults');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Facilities & Labs'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Show sick bay and gate pass');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Campus Care Live Desk'), findsOneWidget);
    });
  });

  group('v0.8.0 Multi-Session Truancy, Streams Timetable PDF, Hostels, Demo Toggle & Specialty AI', () {
    test('detects multi-session truants (Mkwepa Vipindi), transfers hostels, and wipes/restores demo data', () async {
      final ws = SchoolWorkspace();
      expect(ws.truantCount, greaterThanOrEqualTo(3));

      final learner = ws.learners.firstWhere((l) => !ws.isTruant(l.id));
      ws.setAttendance(learner.id, 'Present', session: 'Morning 07:30');
      ws.setAttendance(learner.id, 'Absent', session: 'Afternoon 14:00');
      expect(ws.isTruant(learner.id), isTrue);
      expect(ws.attendanceFor(learner.id, session: 'Morning 07:30'), 'Present');
      expect(ws.attendanceFor(learner.id, session: 'Afternoon 14:00'), 'Absent');

      // Hostel wing transfer & dorm inspection
      final boarder = ws.learners.firstWhere((l) => l.type == 'Boarder');
      ws.transferBoarderHostel(
        learnerId: boarder.id,
        targetHostel: 'Ruaha Wing',
        roomNumber: 'Room 11 · Bed 3',
      );
      expect(ws.extraFor(boarder.id).hostel, 'Ruaha Wing');
      expect(ws.boarderRoomFor(boarder.id), 'Room 11 · Bed 3');
      ws.recordDormInspection(
        wingName: 'Ruaha Wing',
        cleanliness: 'Excellent',
        note: 'Beds made & floor spotless.',
      );
      expect(ws.dormInspections.first.wingName, 'Ruaha Wing');

      // Multi-class/stream timetable editing + Whole-School Master Landscape PDF
      ws.updateTimetableLesson(
        className: 'Form 2',
        stream: 'B',
        day: 'Tuesday',
        index: 0,
        updated: (time: '08:00 - 08:40', subject: 'Kiswahili', teacher: 'MWL. BARAKA MSUYA'),
      );
      expect(
        ws.lessonsForDay('Tuesday', className: 'Form 2', stream: 'B').first.subject,
        'Kiswahili',
      );
      final singlePdf = await ShulePdfService.buildTimetablePdf(
        className: 'Form 2',
        stream: 'B',
        workspace: ws,
      );
      final masterPdf = await ShulePdfService.buildWholeSchoolTimetablePdf(workspace: ws);
      expect(singlePdf.length, greaterThan(1200));
      expect(masterPdf.length, greaterThan(5000));

      // Operational Demo Data wipe & restore toggle
      expect(ws.demoModulesEnabled, isTrue);
      expect(ws.foodStock, isNotEmpty);
      ws.wipeOperationalDemoData();
      expect(ws.demoModulesEnabled, isFalse);
      expect(ws.foodStock, isEmpty);
      ws.restoreOperationalDemoData();
      expect(ws.demoModulesEnabled, isTrue);
      expect(ws.foodStock, isNotEmpty);
    });

    testWidgets('AI adapts headline & prompts to Kiswahili Teacher specialty and answers Truancy', (tester) async {
      final ws = SchoolWorkspace();
      ws.setAiSubjectSpecialty('Kiswahili');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: AiAssistantScreen(workspace: ws, embedded: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Msaidizi wa Mwalimu wa Kiswahili'), findsOneWidget);
      await tester.tap(find.text('Mkwepa (Truants)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Smart Truancy Watch'), findsOneWidget);
    });
  });
}
