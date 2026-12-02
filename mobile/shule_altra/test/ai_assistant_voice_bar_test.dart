import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/data/demo_school_store.dart';
import 'package:shule_altra_mobile/design/theme.dart';
import 'package:shule_altra_mobile/screens/ai_assistant.dart';
import 'package:shule_altra_mobile/services/voice_dictation.dart';

/// The AI Assistant's composer is a voice bar. This holds it to what the screen
/// owes the person holding the phone: the microphone is real and says what it
/// is doing (or why it cannot), muting is silent rather than hidden, and Enter
/// sends through the same path the send button uses.
///
/// The recogniser itself is played by `voice_dictation_test.dart`; a widget test
/// has no microphone, which is exactly the case the screen must survive.
void main() {
  /// A tall surface, so the composer and the field are both on screen.
  Future<void> openAssistant(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        // The bar respects reduce-motion by painting one still crest, so this
        // suite holds the screen still: a running ticker under the test binding
        // is a timing artifact, not a behaviour anyone can see on a phone.
        home: MediaQuery(
          data: const MediaQueryData(size: Size(1080, 2400), disableAnimations: true),
          child: AiAssistantScreen(workspace: SchoolWorkspace(), embedded: true),
        ),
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

  testWidgets('opening the field either listens or names the reason', (tester) async {
    await openAssistant(tester);
    await tester.tap(find.bySemanticsLabel('Start voice'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Mute microphone'), findsOneWidget);
    expect(find.bySemanticsLabel('Close voice mode'), findsOneWidget);
    // On a phone there is a recogniser and the field says it is listening. In a
    // widget test there is none, and the screen must say that instead. Either
    // way the field never opens silently and never claims a room it cannot hear.
    final listening = find.textContaining('your words are being transcribed').evaluate().isNotEmpty;
    final refused = VoiceDictationUnavailable.values
        .any((reason) => find.textContaining(reason.message).evaluate().isNotEmpty);
    expect(listening || refused, isTrue, reason: 'the field says what it is doing');

    await tester.tap(find.bySemanticsLabel('Close voice mode'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Start voice'), findsOneWidget);
  });

  testWidgets('muting stops the meter without hiding the field', (tester) async {
    await openAssistant(tester);
    await tester.tap(find.bySemanticsLabel('Start voice'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Mute microphone'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Unmute microphone'), findsOneWidget);
    expect(find.bySemanticsLabel('Close voice mode'), findsOneWidget);
    // The state line is spoken, not painted: it is the Semantics value, and it
    // must say the room is no longer being read.
    final semantics = tester.getSemantics(find.bySemanticsLabel('Ask Shule Altra AI'));
    expect(semantics.value, contains('muted'));
  });

  testWidgets('a typed prompt leaves the composer on Enter', (tester) async {
    await openAssistant(tester);
    await tester.enterText(find.byType(TextField), 'How do I mark attendance?');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    // The prompt moves into the conversation and the composer empties. The hub
    // is unreachable in a test, so where it goes from there is the service's
    // business, not this assertion's.
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, isEmpty);
    expect(find.textContaining('Send'), findsNothing);
  });
}
