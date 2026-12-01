import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/design/theme.dart';
import 'package:shule_altra_mobile/design/voice_bar.dart';

/// The same contract the web build checks in
/// `scripts/demo-smoke/voice-bar.ts`, so both platforms draw one lattice.
void main() {
  test('the Bayer matrix is a permutation of 0..63 and tiles', () {
    expect(bayer8.length, 64);
    expect(bayer8.toSet().length, 64);
    expect(bayer8.reduce((a, b) => a < b ? a : b), 0);
    expect(bayer8.reduce((a, b) => a > b ? a : b), 63);

    final thresholds = <String>{};
    for (var y = 0; y < 8; y += 1) {
      for (var x = 0; x < 8; x += 1) {
        thresholds.add(bayer(x, y).toStringAsFixed(4));
      }
    }
    expect(thresholds.length, 64, reason: 'every cell in a tile has its own threshold');
    expect(bayer(8, 0), bayer(0, 0), reason: 'the lattice tiles');
    expect(bayer(-1, -1), bayer(7, 7), reason: 'negative indices wrap');
  });

  test('cells are a whole number of device pixels at 1x, 2x and 3x', () {
    for (final ratio in <double>[1, 1.5, 2, 3]) {
      for (final requested in <double>[2, 2.5, 3, 4.4, 6, 99]) {
        final cell = snapCell(requested, ratio);
        final device = cell * ratio;
        expect(device, device.roundToDouble(), reason: 'cell $cell at dpr $ratio stays whole');
        expect(device, inInclusiveRange(2, 6));
      }
    }

    final field = fieldGeometry(320, 48, 2, 2.5);
    expect(field.cellDevice, 5);
    expect(field.cols, 128);
    expect(field.rows, 19);
    expect(fieldGeometry(0, 0, 2, 2.5).cols, 0, reason: 'an unmeasured surface draws nothing');
  });

  test('each state has its own crest, bounded and reachable', () {
    for (final state in VoiceBarState.values) {
      for (final t in <double>[0, 0.7, 3.3]) {
        for (final u in <double>[0, 0.5, 1]) {
          final value = crest(state, u, t);
          expect(value, inInclusiveRange(0, 1), reason: '$state crest in range');
        }
      }
    }

    expect(crest(VoiceBarState.idle, 0.5, 4), 0, reason: 'idle paints nothing');
    expect(crest(VoiceBarState.listening, 0.4, 1.2), greaterThan(0.02));
    expect(crest(VoiceBarState.listening, 0.4, 1.2, muted: true), lessThan(0.16),
        reason: 'muting folds the wave into one dotted row');
    expect(
      crest(VoiceBarState.speaking, 0.5, 1.5),
      greaterThan(crest(VoiceBarState.speaking, 0.02, 1.5)),
      reason: 'speaking is centre weighted',
    );

    var scannerPeak = 0.0;
    for (var i = 0; i < 64; i += 1) {
      final value = crest(VoiceBarState.thinking, i / 63, 2.2);
      if (value > scannerPeak) scannerPeak = value;
    }
    expect(scannerPeak, greaterThan(0.8), reason: 'the scanner packs its cells where it works');
  });

  test('real bands drive the wave when there is a spectrum', () {
    final spectrum = List<double>.generate(8, (index) => index == 3 ? 1 : 0);
    expect(
      crest(VoiceBarState.listening, 0.5, 0, spectrum: spectrum),
      greaterThan(crest(VoiceBarState.listening, 0, 0, spectrum: spectrum)),
      reason: 'the loud band raises the crest',
    );
    expect(sampleSpectrum(null, 0.5), isNull);
    expect(sampleSpectrum(<double>[], 0.5), isNull);
  });

  test('a word condenses, holds, then dissolves', () {
    expect(condenseAlpha(0, 0), 0);
    expect(condenseAlpha(0.2, 0), greaterThan(0.9));
    expect(condenseAlpha(0.75, 0), lessThan(condenseAlpha(0.6, 0)));
    expect(condenseAlpha(1.2, 0), 0);

    final field = fieldGeometry(320, 48, 2, 2.5);
    final cells = wordCells(const Rect.fromLTWH(8, 6, 40, 12), field, maxCells: 32);
    expect(cells, isNotEmpty);
    expect(cells.length, lessThanOrEqualTo(32));
    for (final cell in cells) {
      expect(cell.dx, inInclusiveRange(0, field.cols - 1));
      expect(cell.dy, inInclusiveRange(0, field.rows - 1));
    }
    expect(wordCells(Rect.zero, field), isEmpty, reason: 'an unmeasured word draws nothing');
  });

  testWidgets('the bar sends on the keyboard and keeps a failed prompt', (tester) async {
    var value = '';
    String? sent;
    String? failure;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => VoiceBar(
              value: value,
              onChanged: (next) => setState(() => value = next),
              onSubmit: (text) async {
                sent = text;
                final reason = failure;
                if (reason != null) throw reason;
              },
            ),
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Start voice'), findsOneWidget);
    expect(find.bySemanticsLabel('Send'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'How do I mark attendance?');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(sent, 'How do I mark attendance?', reason: 'Enter sends once');

    value = '';
    await tester.pump();
    failure = 'Online AI is unavailable in demo mode.';
    await tester.enterText(find.byType(TextField), 'fees');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(value, 'fees', reason: 'a failed send restores the prompt');
    expect(find.textContaining('unavailable'), findsOneWidget, reason: 'and says why');
  });

  testWidgets('the waveform opens into Mute and Close', (tester) async {
    var started = 0;
    var muted = false;
    // The page owns the state when it passes one; a test does the same.
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => VoiceBar(
              value: '',
              onChanged: (_) {},
              state: VoiceBarState.listening,
              onVoiceStart: () => started += 1,
              muted: muted,
              onMutedChange: (next) => setState(() => muted = next),
            ),
          ),
        ),
      ),
    );

    expect(started, 0);
    await tester.tap(find.bySemanticsLabel('Mute microphone'));
    await tester.pump();
    expect(muted, isTrue, reason: 'the control reports the new state');
    expect(find.bySemanticsLabel('Unmute microphone'), findsOneWidget);
    expect(find.bySemanticsLabel('Close voice mode'), findsOneWidget);
  });

  testWidgets('the closed bar opens when the page switches it to listening', (tester) async {
    var state = VoiceBarState.idle;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                VoiceBar(
                  value: '',
                  onChanged: (_) {},
                  state: state,
                  onStateChange: (next) => setState(() => state = next),
                ),
                TextButton(
                  onPressed: () => setState(() => state = VoiceBarState.listening),
                  child: const Text('Open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Start voice'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(find.bySemanticsLabel('Mute microphone'), findsOneWidget);
    expect(find.bySemanticsLabel('Close voice mode'), findsOneWidget);
    expect(find.bySemanticsLabel('Start voice'), findsNothing);
  });
}
