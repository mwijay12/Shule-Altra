import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shule_altra_mobile/app/session.dart';
import 'package:shule_altra_mobile/data/demo_school_store.dart';
import 'package:shule_altra_mobile/data/sample_gateway.dart';
import 'package:shule_altra_mobile/design/theme.dart';
import 'package:shule_altra_mobile/screens/ai_assistant.dart';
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
}
