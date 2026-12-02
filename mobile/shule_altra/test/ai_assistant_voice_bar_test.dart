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

  testWidgets('opening the field starts dictation, or says why it cannot', (tester) async {
    await openAssistant(tester);
    await tester.tap(find.bySemanticsLabel('Start voice'));
    // The refusal comes back through a platform-channel round trip, so it takes
    // a few frames — but the field animates, so pumpAndSettle would hang.
    for (var frame = 0; frame < 6; frame += 1) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.bySemanticsLabel('Mute microphone'), findsOneWidget);
    expect(find.bySemanticsLabel('Close voice mode'), findsOneWidget);
    // A widget test is not a phone: the screen must say so in words rather
    // than open a wave that will never move.
    expect(
      find.textContaining(VoiceDictationUnavailable.notOnThisPlatform.message),
      findsOneWidget,
      reason: 'dictation is unavailable here and the field says so',
    );

    await tester.tap(find.bySemanticsLabel('Close voice mode'));
    // The closing beat folds the field back over ~460ms, then it settles.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Start voice'), findsOneWidget);
    expect(
      find.textContaining(VoiceDictationUnavailable.notOnThisPlatform.message),
      findsNothing,
    );
  });

  testWidgets('muting swaps the control and stops the meter', (tester) async {
    await openAssistant(tester);
    await tester.tap(find.bySemanticsLabel('Start voice'));
    for (var frame = 0; frame < 6; frame += 1) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.tap(find.bySemanticsLabel('Mute microphone'));
    for (var frame = 0; frame < 3; frame += 1) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.bySemanticsLabel('Unmute microphone'), findsOneWidget);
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
