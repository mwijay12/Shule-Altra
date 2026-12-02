/// Typing a command into the composer must execute it.
///
/// The composer is a VoiceBar now, and the path from keystroke to executed
/// command crosses three owners: the field (the bar), the state machine (the
/// bar), and the command engine (the screen). This pins the whole path for the
/// one command an administrator uses most — scheduling a lesson — and reports
/// what the screen actually said when it fails, because a missing bubble and a
/// refused command look identical from the outside.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/data/demo_school_store.dart';
import 'package:shule_altra_mobile/design/theme.dart';
import 'package:shule_altra_mobile/screens/ai_assistant.dart';
import 'package:shule_altra_mobile/screens/campus_care.dart';
import 'package:shule_altra_mobile/screens/modules.dart';

/// Every string the screen is currently drawing, so a failure says what was on
/// screen instead of only what was missing.
String visibleText(WidgetTester tester) {
  final texts = tester
      .widgetList<Text>(find.byType(Text))
      .map((widget) => widget.data)
      .whereType<String>()
      .where((text) => text.trim().isNotEmpty)
      .toList();
  return texts.isEmpty ? '<nothing drawn>' : texts.join(' | ');
}

Future<void> openAssistant(WidgetTester tester, SchoolWorkspace workspace) async {
  // Deliberately the default 800x600 surface: the composer has to remain usable
  // on a short window, not only on a tall one.
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.light),
      home: AiAssistantScreen(workspace: workspace, embedded: true),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a typed lesson command is executed and answered in words', (tester) async {
    final workspace = SchoolWorkspace();
    // Exactly what the shipped command-flow test does first: render two other
    // screens in the same test, replacing the whole app each time.
    for (final screen in <Widget>[
      CampusCareScreen(workspace: workspace),
      InventoryScreen(workspace: workspace),
    ]) {
      await tester.pumpWidget(
        MaterialApp(theme: buildTheme(Brightness.light), home: screen),
      );
      await tester.pumpAndSettle();
    }
    await openAssistant(tester, workspace);

    // Same sequence the shipped command-flow test uses: tap the chip first,
    // which leaves a question and a long timetable answer in the transcript.
    await tester.tap(find.text('Monday Timetable'));
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('DIAG after chip -> ${visibleText(tester)}');

    await tester.enterText(find.byType(TextField), 'Add Physics on Monday at 15:15');
    await tester.pump();
    // ignore: avoid_print
    print('DIAG field before tap -> ${tester.widget<TextField>(find.byType(TextField)).controller?.text}');
    // ignore: avoid_print
    print('DIAG send rect -> ${tester.getRect(find.byIcon(Icons.send_rounded))}');
    // ignore: avoid_print
    print('DIAG focus -> ${tester.binding.focusManager.primaryFocus}');

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    // ignore: avoid_print
    print('DIAG after send -> ${visibleText(tester)}');

    expect(
      find.textContaining('Added "Physics" to Monday timetable at 15:15'),
      findsOneWidget,
      reason: 'the lesson must be scheduled and said so; screen showed: ${visibleText(tester)}',
    );
    expect(
      workspace.lessonsForDay('Monday').any((lesson) => lesson.time == '15:15'),
      isTrue,
      reason: 'the portfolio changed, not only the conversation',
    );
  });

  testWidgets('a refusal is spoken, not swallowed', (tester) async {
    final workspace = SchoolWorkspace();
    // A warden has no academic access, and must still get a sentence back
    // rather than the command disappearing.
    workspace.setActiveStaff(
      SchoolProfile.demoRoles.firstWhere((role) => role.role == 'HOSTEL'),
    );
    await openAssistant(tester, workspace);

    await tester.enterText(find.byType(TextField), 'Add Biology on Tuesday at 15:00');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(
      workspace.lessonsForDay('Tuesday').any((lesson) => lesson.time == '15:00'),
      isFalse,
      reason: 'a warden cannot edit the timetable',
    );
    expect(
      find.textContaining('restricted'),
      findsOneWidget,
      reason: 'and is told why; screen showed: ${visibleText(tester)}',
    );
  });
}
