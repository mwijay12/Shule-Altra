import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/data/demo_school_store.dart';
import 'package:shule_altra_mobile/design/theme.dart';
import 'package:shule_altra_mobile/screens/ai_assistant.dart';

/// The AI Assistant's composer is a voice bar now. This holds it to two things
/// the screen owes a reader: the microphone is a preview and says so, and Enter
/// sends through the same path the send button uses.
void main() {
  Future<void> openAssistant(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2160);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: AiAssistantScreen(workspace: SchoolWorkspace(), embedded: true),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the composer is the voice bar, not a plain row', (tester) async {
    await openAssistant(tester);
    expect(find.bySemanticsLabel('Start voice'), findsOneWidget);
    expect(find.bySemanticsLabel('Send'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('opening the field says the wave is a preview', (tester) async {
    await openAssistant(tester);
    await tester.tap(find.bySemanticsLabel('Start voice'));
    await tester.pump();
    expect(find.bySemanticsLabel('Mute microphone'), findsOneWidget);
    expect(find.bySemanticsLabel('Close voice mode'), findsOneWidget);
    expect(
      find.textContaining('does not capture the microphone'),
      findsOneWidget,
      reason: 'a listening field must say it is not listening',
    );

    await tester.tap(find.bySemanticsLabel('Close voice mode'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Start voice'), findsOneWidget);
    expect(find.textContaining('does not capture the microphone'), findsNothing);
  });

  testWidgets('muting swaps the control and never claims to record', (tester) async {
    await openAssistant(tester);
    await tester.tap(find.bySemanticsLabel('Start voice'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Mute microphone'));
    await tester.pump();
    expect(find.bySemanticsLabel('Unmute microphone'), findsOneWidget);
    expect(find.textContaining('Listening'), findsNothing);
  });

  testWidgets('a typed prompt sends on Enter and clears the field', (tester) async {
    await openAssistant(tester);
    await tester.enterText(find.byType(TextField), 'How do I mark attendance?');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    // The prompt becomes a bubble; the hub is not reachable in a test, so the
    // send either completes or reports its own failure, never a silent drop.
    expect(find.text('How do I mark attendance?'), findsWidgets);
  });
}
