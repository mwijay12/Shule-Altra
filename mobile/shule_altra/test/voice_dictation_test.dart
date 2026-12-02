import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shule_altra_mobile/design/theme.dart';
import 'package:shule_altra_mobile/design/voice_bar.dart';
import 'package:shule_altra_mobile/services/voice_dictation.dart';

/// The microphone, without a microphone.
///
/// Two things have to be true before a person taps the mic and believes what
/// they see: the words the recogniser produces must reach the field, and a
/// recogniser that is missing must say so rather than opening a wave that never
/// moves. A fake channel proves both; a real device proves neither on CI.
class _FakeDictationChannel {
  _FakeDictationChannel() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, _handle);
  }

  static const MethodChannel _channel = MethodChannel('shule_altra/dictation');

  final List<String> calls = <String>[];
  Object? startError;

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call.method);
    if (call.method == 'start' && startError != null) throw startError!;
    return null;
  }

  /// Push a platform-to-Dart call, exactly as the Kotlin bridge would.
  Future<void> emit(String method, Map<String, Object?> args) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(MethodCall(method, args)),
      (_) {},
    );
  }

  void dispose() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VoiceDictation', () {
    late _FakeDictationChannel platform;

    setUp(() => platform = _FakeDictationChannel());
    tearDown(() => platform.dispose());

    test('words, loudness and the final phrase reach the caller', () async {
      final dictation = VoiceDictation(platform: TargetPlatform.android);
      final words = <String>[];
      String? done;
      dictation
        ..onWords = words.add
        ..onDone = (text) => done = text;

      await dictation.start();
      expect(platform.calls, contains('start'));
      expect(dictation.isListening, isTrue);

      await platform.emit('level', {'level': 0.7});
      await platform.emit('words', {'text': 'how many learners'});
      expect(dictation.level, 0.7, reason: 'the wave follows the room, not a timer');
      expect(words, ['how many learners']);

      await platform.emit('done', {'text': 'how many learners are boarding'});
      expect(done, 'how many learners are boarding');
      expect(dictation.isListening, isFalse);

      // Stopping after the recogniser already finished must still tell the
      // phone to release the microphone, or the next session finds it busy.
      await dictation.stop();
      expect(platform.calls.where((call) => call == 'stop'), isNotEmpty);
    });

    test('a missing recogniser is reported, never a silent open', () async {
      final dictation = VoiceDictation(platform: TargetPlatform.android);
      VoiceDictationException? error;
      dictation.onError = (failure) => error = failure;
      platform.startError = PlatformException(code: 'not_available', message: 'no recogniser');

      await expectLater(dictation.start(), throwsA(isA<VoiceDictationException>()));
      expect(dictation.isListening, isFalse);

      // The same reason the platform reports mid-session becomes words.
      platform.startError = null;
      await dictation.start();
      await platform.emit('error', {'code': 'permission_denied', 'message': 'denied by user'});
      expect(error?.reason, VoiceDictationUnavailable.permissionDenied);
      expect(error?.message, contains('Microphone permission'));
    });

    test('a permission refusal carries the platform reason', () async {
      final dictation = VoiceDictation(platform: TargetPlatform.android);
      platform.startError = PlatformException(code: 'permission_denied', message: 'nope');
      try {
        await dictation.start();
        fail('expected a refusal');
      } on VoiceDictationException catch (failure) {
        expect(failure.reason, VoiceDictationUnavailable.permissionDenied);
        expect(failure.message, contains('nope'));
      }
    });

    test('a desktop or a test has no microphone and says so', () async {
      final dictation = VoiceDictation(platform: TargetPlatform.linux);
      expect(dictation.isSupported, isFalse);
      await expectLater(
        dictation.start(),
        throwsA(isA<VoiceDictationException>().having(
          (failure) => failure.reason,
          'reason',
          VoiceDictationUnavailable.notOnThisPlatform,
        )),
      );
    });
  });

  /// The field, held still. Opening a live one starts a ticker, and a ticker
  /// under the test binding is a scheduling artifact rather than a behaviour;
  /// the app itself paints one still crest when the phone asks for less motion,
  /// so that is the contract worth holding here.
  Future<void> pumpStillBar(WidgetTester tester, String hint) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(body: VoiceBar(voiceHint: hint, onSubmit: (_) async {})),
        ),
      ),
    );
  }

  testWidgets('an open field shows the hint it was given', (tester) async {
    await pumpStillBar(tester, VoiceDictationUnavailable.notOnThisPlatform.message);
    await tester.tap(find.bySemanticsLabel('Start voice'));
    await tester.pumpAndSettle();
    expect(find.textContaining('phone app only'), findsOneWidget);
    expect(find.bySemanticsLabel('Close voice mode'), findsOneWidget);
  });

  testWidgets('tapping the mic again closes the field, it does not hang', (tester) async {
    await pumpStillBar(tester, VoiceDictationUnavailable.notOnThisPlatform.message);
    await tester.tap(find.bySemanticsLabel('Start voice'));
    await tester.pumpAndSettle();
    // The second tap is the obvious way to stop; it used to call an empty
    // closure and leave the wave running for ever.
    await tester.tap(find.bySemanticsLabel('Close voice mode'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Start voice'), findsOneWidget);
    expect(find.bySemanticsLabel('Close voice mode'), findsNothing);
  });
}
