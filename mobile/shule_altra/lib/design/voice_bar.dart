/// Voice bar: one hairline composer for typing, listening and thinking, drawn
/// on an 8x8 Bayer dither lattice.
///
/// The Flutter counterpart of `src/components/ai/voice-bar` on the web: the
/// same matrix, the same crest per state, the same rules (the prompt grows to
/// six lines, Enter sends, one circle opens into Mute and Close, muting folds
/// the wave into one dotted row that breathes, thinking cools into a scanner,
/// and reduced motion paints one still crest).
///
/// Differences from the web build, on purpose:
///  * No new package. The field is painted with canvas rectangles, so it needs
///    no image decoding and no plugins; `getLevel` / `getSpectrum` let a
///    caller feed it real microphone bands once an audio plugin is added.
///  * Live dictation is not wired: the web build uses the browser's own speech
///    recognition, which Flutter does not have. Pass `transcript` in and each
///    new word condenses out of the wave the same way.
///  * The crest runs cobalt to azure, never violet: this app's identity is one
///    brand hue, and `test/palette_parity_test.dart` holds every colour in the
///    app to it.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import 'tokens.dart';

/// Canonical 8x8 ordered dither matrix, values 0..63.
const List<int> bayer8 = <int>[
  0, 32, 8, 40, 2, 34, 10, 42, //
  48, 16, 56, 24, 50, 18, 58, 26, //
  12, 44, 4, 36, 14, 46, 6, 38, //
  60, 28, 52, 20, 62, 30, 54, 22, //
  3, 35, 11, 43, 1, 33, 9, 41, //
  51, 19, 59, 27, 49, 17, 57, 25, //
  15, 47, 7, 39, 13, 45, 5, 37, //
  63, 31, 55, 23, 61, 29, 53, 21, //
];

/// Threshold in 0..1 for a lattice position. Tiles forever in both axes.
double bayer(int x, int y) => (bayer8[((y % 8) + 8) % 8 * 8 + ((x % 8) + 8) % 8] + 0.5) / 64.0;

const double minCellDevice = 2;
const double maxCellDevice = 6;
const double defaultCellCss = 2.5;

/// Rounds a requested cell size to whole device pixels so every cell covers
/// exactly the same pixels at 1x, 2x and 3x, and the lattice never shimmers.
double snapCell(double cssSize, double devicePixelRatio) {
  final ratio = devicePixelRatio > 0 ? devicePixelRatio : 1.0;
  final device = (cssSize * ratio).roundToDouble().clamp(minCellDevice, maxCellDevice);
  return device / ratio;
}

enum VoiceBarState { idle, listening, thinking, speaking }

/// Muting is a flag on the bar, but it paints its own fold, so the crest takes it.
extension VoiceBarStateX on VoiceBarState {
  bool get isActive => this != VoiceBarState.idle;
}

double _clamp01(double value) => value < 0 ? 0 : (value > 1 ? 1 : value);

/// Linear read of an audio band list at a normalised x position.
double? sampleSpectrum(List<double>? spectrum, double u) {
  if (spectrum == null || spectrum.isEmpty) return null;
  final position = _clamp01(u) * (spectrum.length - 1);
  final index = position.floor();
  final next = math.min(spectrum.length - 1, index + 1);
  final mix = position - index;
  return _clamp01(spectrum[index] * (1 - mix) + spectrum[next] * mix);
}

/// Height of the dither crest at a normalised x position, in 0..1.
double crest(
  VoiceBarState state,
  double u,
  double timeSeconds, {
  List<double>? spectrum,
  bool muted = false,
}) {
  final x = _clamp01(u);
  final t = timeSeconds.isFinite ? timeSeconds : 0.0;
  const tau = math.pi * 2;

  if (state == VoiceBarState.idle) return 0;

  if (muted && state == VoiceBarState.listening) {
    // One dotted row that breathes: about every other cell, quietly.
    final breath = 0.6 + 0.4 * math.sin(t * 1.15);
    final dotted = (x * 34) % 1 < 0.5 ? 1.0 : 0.18;
    return _clamp01((0.07 + 0.055 * breath) * dotted);
  }

  switch (state) {
    case VoiceBarState.thinking:
      // A scanner glides edge to edge with a trailing wake, densest where it works.
      final travel = (t * 0.28) % 2;
      final path = travel <= 1 ? travel : 2 - travel;
      final distance = (x - path).abs();
      final wake = math.exp(-distance * 6.5);
      final core = math.exp(-distance * 26);
      return _clamp01(0.05 + wake * 0.62 + core * 0.34);

    case VoiceBarState.speaking:
      // A centre-weighted dome that pulses while the reply streams.
      final dome = math.pow(math.sin(math.pi * x), 1.4).toDouble();
      final pulse = 0.5 + 0.5 * math.sin(t * 2.3 - x * 2.2);
      return _clamp01(dome * (0.34 + 0.5 * pulse));

    case VoiceBarState.listening:
      final measured = sampleSpectrum(spectrum, x);
      if (measured != null) {
        // Real bands read low; lift them so the crest still opens checkerboards.
        final lifted = math.pow(measured, 0.72).toDouble();
        return _clamp01(0.08 + lifted * 0.92);
      }
      final a = math.sin(tau * x * 1.7 + t * 1.25);
      final b = math.sin(tau * x * 3.3 - t * 2.05);
      final c = math.sin(tau * x * 5.9 + t * 3.3) * 0.45;
      final blend = 0.5 + 0.5 * (a * 0.46 + b * 0.34 + c * 0.2);
      final syllable = 0.62 + 0.38 * math.sin(t * 1.9);
      return _clamp01(0.05 + blend * 0.86 * syllable);

    case VoiceBarState.idle:
      return 0;
  }
}

/// One onset ring travelling out from where a sound started.
class CrestRipple {
  const CrestRipple(this.x, this.born);

  final double x;
  final double born;
}

/// A crest plus any travelling onset ripples, still in 0..1.
double crestWithRipples(double base, double u, List<CrestRipple> ripples, double now) {
  if (ripples.isEmpty) return base;
  var total = base;
  for (final ripple in ripples) {
    final age = now - ripple.born;
    if (age < 0 || age > 0.9) continue;
    final radius = age * 0.85;
    final offset = ((u - ripple.x).abs() - radius) * 22;
    final ring = math.exp(-offset * offset);
    total += ring * 0.32 * (1 - age / 0.9);
  }
  return _clamp01(total);
}

class _WordFlight {
  _WordFlight(this.rect, this.born);
  final Rect rect;
  final double born;
}

/// Whole-device-pixel lattice geometry, mirroring the web build.
class FieldGeometry {
  const FieldGeometry({
    required this.cell,
    required this.cellDevice,
    required this.cols,
    required this.rows,
  });

  final double cell;
  final double cellDevice;
  final int cols;
  final int rows;
}

FieldGeometry fieldGeometry(double width, double height, double devicePixelRatio, double requestedCell) {
  final ratio = devicePixelRatio > 0 ? devicePixelRatio : 1.0;
  final cell = snapCell(requestedCell, ratio);
  final cellDevice = math.max(1.0, (cell * ratio).roundToDouble());
  final cols = math.max(0, ((width * ratio) / cellDevice).round());
  final rows = math.max(0, ((height * ratio) / cellDevice).round());
  return FieldGeometry(cell: cell, cellDevice: cellDevice, cols: cols, rows: rows);
}

/// Picks the lattice cells that cover a word's box, jittered by the dither
/// matrix so the shape reads as grains rather than a solid slab.
List<Offset> wordCells(Rect rect, FieldGeometry field, {int maxCells = 64}) {
  if (rect.width <= 0 || rect.height <= 0 || field.cell <= 0) return const <Offset>[];
  final cells = <Offset>[];
  final startCol = math.max(0, (rect.left / field.cell).floor());
  final endCol = math.min(field.cols - 1, (rect.right / field.cell).ceil());
  final startRow = math.max(0, (rect.top / field.cell).floor());
  final endRow = math.min(field.rows - 1, (rect.bottom / field.cell).ceil());
  for (var y = startRow; y <= endRow; y += 1) {
    for (var x = startCol; x <= endCol; x += 1) {
      if (bayer(x, y) < 0.22) continue;
      cells.add(Offset(x.toDouble(), y.toDouble()));
    }
  }
  if (cells.length <= maxCells) return cells;
  final step = cells.length / maxCells;
  return List<Offset>.generate(maxCells, (index) => cells[(index * step).floor()]);
}

/// Opacity of a condensing word's cells at a given age in seconds.
double condenseAlpha(double age, double delay) {
  final local = age - delay;
  if (local <= 0) return 0;
  if (local < 0.42) return _clamp01(local / 0.12);
  if (local < 0.58) return 1;
  if (local < 0.92) return 1 - (local - 0.58) / 0.34;
  return 0;
}

/// Palette stops: cobalt into azure, all within the app's one brand hue
/// (`195` to `235` degrees). The crest shifts in lightness and saturation rather than in
/// hue, which is what keeps it reading as this product rather than a gradient.
const List<Color> spectralStops = <Color>[
  Color(0xFF1D4ED8),
  Color(0xFF2563EB),
  Color(0xFF3B82F6),
  Color(0xFF60A5FA),
  Color(0xFF93C5FD),
  Color(0xFFBFDBFE),
];

/// Thinking cools the same hue: deeper cobalt, a steadier scanner.
const List<Color> thinkingStops = <Color>[
  Color(0xFF1E3A8A),
  Color(0xFF1D4ED8),
  Color(0xFF2563EB),
  Color(0xFF3B82F6),
];

Color _sampleStops(List<Color> stops, double t) {
  if (stops.isEmpty) return spectralStops.first;
  if (stops.length == 1) return stops.first;
  final position = _clamp01(t) * (stops.length - 1);
  final index = position.floor();
  final next = math.min(stops.length - 1, index + 1);
  return Color.lerp(stops[index], stops[next], position - index) ?? stops[index];
}

/// The app's own tokens, used when a caller does not pass one through.
const Color defaultInk = Color(0xFF1D4ED8);
const Color defaultBorder = Color(0xFFE2E8F0);
const Color defaultMutedText = Color(0xFF475569);

/// One hairline composer: type, or open the microphone, and watch speech turn
/// into words on the dither lattice.
class VoiceBar extends StatefulWidget {
  const VoiceBar({
    super.key,
    // Optional: the bar owns its field. A caller only passes `value` when it
    // wants to put text in from outside (a chip, a deep link).
    this.value = '',
    this.onChanged,
    this.onSubmit,
    this.state,
    this.onStateChange,
    this.onVoiceStart,
    this.onCancel,
    this.muted = false,
    this.onMutedChange,
    this.transcript = '',
    this.error,
    this.getLevel,
    this.getSpectrum,
    this.placeholder = 'Ask about learners, fees, attendance or results...',
    this.cellSize = defaultCellCss,
    this.ink,
    this.border,
    this.mutedText,
    this.showAttach = false,
    this.onAttach,
    this.maxLength,
    this.focusNode,
    this.voiceHint,
  });

  /// Text to seed or replace the field with. The field is the bar's own; this
  /// prop is a command from the caller, never a mirror of what was typed.
  final String value;
  final ValueChanged<String>? onChanged;
  /// Called on Enter or Send. A Future holds the thinking scanner until it settles.
  final Future<void> Function(String value)? onSubmit;
  final VoiceBarState? state;
  final ValueChanged<VoiceBarState>? onStateChange;
  final VoidCallback? onVoiceStart;
  final VoidCallback? onCancel;
  final bool muted;
  final ValueChanged<bool>? onMutedChange;
  final String transcript;
  final String? error;
  /// Zero-render loudness reader (0..1), from a microphone plugin.
  final double Function()? getLevel;
  /// Zero-render band reader (0..1 per band), from a microphone plugin.
  final List<double> Function()? getSpectrum;
  final String placeholder;
  final double cellSize;
  /// Defaults come from the app's own tokens, so the bar follows the theme.
  final Color? ink;
  final Color? border;
  final Color? mutedText;
  final bool showAttach;
  final VoidCallback? onAttach;
  final int? maxLength;
  final FocusNode? focusNode;

  /// Shown while the field is open and no words have arrived, because this app
  /// does not capture the microphone. Required honesty, not decoration.
  final String? voiceHint;

  @override
  State<VoiceBar> createState() => _VoiceBarState();
}

class _VoiceBarState extends State<VoiceBar> with SingleTickerProviderStateMixin {
  static const int _maxLines = 6;

  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  late final Ticker _ticker;
  final _RepaintClock _clock = _RepaintClock();
  final List<CrestRipple> _ripples = <CrestRipple>[];
  final List<_WordFlight> _flights = <_WordFlight>[];

  VoiceBarState _innerState = VoiceBarState.idle;
  bool _pending = false;
  bool _closing = false;
  String? _submitError;
  String _lastTranscript = '';

  VoiceBarState get _state => widget.state ?? _innerState;
  bool get _active => _state.isActive;

  /// The app's tokens, resolved once per frame, with explicit overrides for
  /// the surfaces that want a different one.
  ShuleTokens get _tokens => ShuleTokens.of(context);
  Color get _ink => widget.ink ?? _tokens.primary;
  Color get _border => widget.border ?? _tokens.border;
  Color get _mutedText => widget.mutedText ?? _tokens.inkMuted;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode = widget.focusNode ?? FocusNode();
    _ticker = createTicker(_onTick);
    // A bar that is already open on its first build (a rebuilt screen, a
    // restored state) still needs its clock running.
    _syncTicker();
  }

  @override
  void didUpdateWidget(VoiceBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow the prop only when the parent actually changed it. Comparing
    // against `_controller.text` alone meant any rebuild — a keystroke, a
    // scanner state change — saw "(parent's) '' != (typed) 'Add Physics...'"
    // and wiped what was being typed. The caller's value is a command, not a
    // live mirror of the field.
    if (widget.value != oldWidget.value && widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
    if (widget.transcript != _lastTranscript) {
      final fresh = widget.transcript.startsWith(_lastTranscript)
          ? widget.transcript.substring(_lastTranscript.length)
          : widget.transcript;
      _lastTranscript = widget.transcript;
      _condenseWords(fresh);
    }
    _syncTicker();
  }

  @override
  void dispose() {
    if (_ticker.isActive) _ticker.stop();
    _ticker.dispose();
    _clock.dispose();
    if (widget.focusNode == null) _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Read in didChangeDependencies, never mid-build, and kept here so the
  /// ticker can be started or stopped without touching an inherited widget.
  bool _disableAnimations = false;

  bool get _reduceMotion => _disableAnimations;

  void _onTick(Duration elapsed) {
    // The clock drives the painter; the flight list is only pruned once the
    // words are gone, so a frame never rebuilds the widget tree.
    _clock.advance(elapsed);
    _clock.notify();
    if (_flights.isNotEmpty && _flights.first.born + 1.1 < _clock.value) {
      _flights.removeWhere((flight) => _clock.value - flight.born > 1.1);
    }
    while (_ripples.length > 8) {
      _ripples.removeAt(0);
    }
  }

  void _syncTicker() {
    final shouldRun = _active && !_reduceMotion;
    if (shouldRun && !_ticker.isActive) {
      _clock.reset();
      // Start after the frame, never during it. A Ticker started from inside a
      // build or a layout callback gets handed a frame timestamp that precedes
      // the one it just used, and Flutter's own assertion
      // (`elapsedInSeconds >= 0.0`) fails the test run rather than the screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // 12 frames at 60Hz: far enough past the frame that scheduled this
        // callback that its timestamp cannot precede the one the ticker would
        // start from (Flutter asserts elapsedInSeconds >= 0.0 otherwise), and
        // soon enough that a person opening the field sees motion immediately.
        Future<void>.delayed(const Duration(milliseconds: 200), () {
          if (!mounted) return;
          if (_active && !_reduceMotion && !_ticker.isActive) _ticker.start();
        });
      });
      WidgetsBinding.instance.scheduleFrame();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
      _clock.notify();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    _syncTicker();
  }

  void _setState(VoiceBarState next) {
    if (widget.state == null) setState(() => _innerState = next);
    widget.onStateChange?.call(next);
    _syncTicker();
  }

  void _pulse() {
    _ripples
      ..add(CrestRipple(0.12, _clock.value))
      ..add(CrestRipple(0.5, _clock.value + 0.05));
    _clock.notify();
  }

  /// Each transcribed word lifts out of the wave into its own shape.
  void _condenseWords(String fresh) {
    final words = fresh.trim().split(RegExp(r'\s+')).where((word) => word.isNotEmpty).take(8).toList();
    if (words.isEmpty) return;
    final box = context.size;
    if (box == null || box.width <= 0) return;
    final fieldHeight = math.min(56.0, box.height * 0.45);
    final span = box.width / words.length;
    for (var index = 0; index < words.length; index += 1) {
      _flights.add(
        _WordFlight(
          Rect.fromLTWH(index * span + span * 0.1, 6, span * 0.8, fieldHeight - 12),
          _clock.value + index * 0.07,
        ),
      );
    }
    while (_flights.length > 6) {
      _flights.removeAt(0);
    }
  }

  Future<void> _submit() async {
    final onSubmit = widget.onSubmit;
    final text = _controller.text.trim();
    if (onSubmit == null || _pending || text.isEmpty) return;
    _pulse();
    setState(() {
      _pending = true;
      _submitError = null;
    });
    _setState(VoiceBarState.thinking);
    // Deliberately not awaited. The assistant answers local commands without
    // awaiting anything, so parking the field behind its Future meant a prompt
    // typed while the first was in flight was silently swallowed. The assistant
    // guards its own in-flight state (`_sending`), so overlap is already safe.
    Future<void>.sync(() => onSubmit(text)).then(
      (_) {
        if (!mounted) return;
        setState(() {
          _pending = false;
          // The prompt moved into the conversation, so the field empties. Only
          // on success: a failed send restores what was typed.
          if (_controller.text.trim() == text) _controller.clear();
        });
        widget.onChanged?.call('');
        _setState(VoiceBarState.idle);
      },
      onError: (Object failure) {
        // The prompt is kept; the bar says what happened rather than failing silently.
        if (!mounted) return;
        setState(() {
          _pending = false;
          _submitError = failure is String ? failure : failure.toString();
        });
        _setState(VoiceBarState.idle);
      },
    );
  }

  void _enterVoice() {
    if (_active) return;
    setState(() => _closing = false);
    _setState(VoiceBarState.listening);
    widget.onVoiceStart?.call();
  }

  void _leaveVoice() {
    if (!_active || _closing) return;
    setState(() => _closing = true);
    widget.onCancel?.call();
    Future<void>.delayed(Duration(milliseconds: _reduceMotion ? 0 : 460), () {
      if (!mounted) return;
      _setState(VoiceBarState.idle);
      setState(() => _closing = false);
      _focusNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final showError = widget.error ?? _submitError;
    final muted = widget.muted;
    final status = switch (_state) {
      // A muted field is still open, but it is not reading the room; saying
      // "Listening" there would be the one lie the bar cannot afford.
      VoiceBarState.listening =>
        muted ? 'Listening, microphone muted' : 'Listening, your words are being transcribed',
      VoiceBarState.thinking => 'Thinking',
      VoiceBarState.speaking => 'Speaking',
      VoiceBarState.idle => '',
    };

    return Semantics(
      container: true,
      label: 'Ask Shule Altra AI',
      liveRegion: true,
      value: status.isEmpty ? null : status,
      child: Container(
        decoration: BoxDecoration(
          color: _tokens.surface,
          borderRadius: BorderRadius.circular(Corners.card),
          border: Border.all(color: _border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (_active)
              SizedBox(
                height: 56,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.card)),
                  child: _VoiceField(
                    state: _state,
                    muted: muted,
                    clock: _clock,
                    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                    ripples: _ripples,
                    flights: _flights,
                    ink: _ink,
                    cellSize: widget.cellSize,
                    getLevel: widget.getLevel,
                    getSpectrum: widget.getSpectrum,
                    still: _reduceMotion,
                  ),
                ),
              ),
            if (widget.voiceHint != null && _active && widget.transcript.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Text(
                  widget.voiceHint!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, height: 1.35, color: _mutedText),
                ),
              ),
            if (widget.transcript.isNotEmpty && _active)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 13, height: 1.35, color: _mutedText),
                    children: <InlineSpan>[
                      for (final word in widget.transcript
                          .split(RegExp(r'\s+'))
                          .where((word) => word.isNotEmpty))
                        TextSpan(text: '$word '),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  if (widget.showAttach)
                    Padding(
                      padding: const EdgeInsets.only(right: 6, bottom: 2),
                      child: _CircleButton(
                        label: 'Add a note',
                        icon: Icons.add,
                        border: _border,
                        onTap: () {
                          _pulse();
                          widget.onAttach?.call();
                        },
                      ),
                    ),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      minLines: 1,
                      maxLines: _maxLines,
                      maxLength: widget.maxLength,
                      textInputAction: TextInputAction.send,
                      onChanged: (value) {
                        widget.onChanged?.call(value);
                        setState(() => _submitError = null);
                      },
                      onSubmitted: (_) => _submit(),
                      style: const TextStyle(fontSize: 14, height: 1.35),
                      decoration: InputDecoration(
                        isDense: true,
                        counterText: '',
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                        hintText: widget.placeholder,
                        hintStyle: TextStyle(fontSize: 14, color: _mutedText),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (_active && !_closing) ...<Widget>[
                    _CircleButton(
                      label: muted ? 'Unmute microphone' : 'Mute microphone',
                      icon: muted ? Icons.mic_off_outlined : Icons.mic_none_rounded,
                      border: _border,
                      onTap: () => widget.onMutedChange?.call(!muted),
                    ),
                    const SizedBox(width: 6),
                    _CircleButton(
                      label: 'Close voice mode',
                      icon: Icons.close_rounded,
                      border: _border,
                      onTap: _leaveVoice,
                    ),
                  ] else if (_active) ...<Widget>[
                    // The closing beat of an open field. This used to be a
                    // button that did nothing, so tapping the mic a second time
                    // — the obvious way to stop — left the wave running and
                    // looked like a dead microphone.
                    _CircleButton(
                      label: 'Close voice mode',
                      icon: Icons.mic_none_rounded,
                      border: _border,
                      onTap: _leaveVoice,
                    ),
                  ] else ...<Widget>[
                    _CircleButton(
                      label: 'Start voice',
                      icon: Icons.mic_none_rounded,
                      border: _border,
                      onTap: _enterVoice,
                    ),
                    const SizedBox(width: 6),
                    Semantics(
                      button: true,
                      label: 'Send',
                      container: true,
                      child: SizedBox(
                        height: kMinTapTarget,
                        width: kMinTapTarget,
                        child: Material(
                          color: _controller.text.trim().isEmpty
                              ? _tokens.mutedSurface
                              : _ink,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            // Always tappable: the field's text reaches `_submit`
                            // before the frame that would enable the button, so
                            // gating the tap on the last build made a quick tap
                            // after typing do nothing at all. `_submit` refuses
                            // an empty prompt itself.
                            onTap: _submit,
                            child: Icon(
                              // The same glyph the assistant used before the bar
                              // existed, so a person (and a test) that looks for
                              // the send button finds the one that sends.
                              Icons.send_rounded,
                              size: 18,
                              color: _controller.text.trim().isEmpty
                                  ? _tokens.inkMuted
                                  : _tokens.onBrand,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (showError != null)
              Container(
                width: double.infinity,
                decoration: BoxDecoration(border: Border(top: BorderSide(color: _border))),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Text(
                  showError,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.red.shade700),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Wall clock the painter reads, so a frame does not rebuild the widget tree.
class _RepaintClock extends ChangeNotifier {
  double _value = 0;
  double _last = 0;

  /// Seconds since the current active state began.
  double get value => _value;

  void advance(Duration elapsed) {
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final delta = _last == 0 ? 0.016 : math.min(0.05, seconds - _last);
    _last = seconds;
    _value += delta;
  }

  void reset() {
    _value = 0;
    _last = 0;
  }

  void notify() => notifyListeners();
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.label,
    required this.icon,
    required this.border,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      container: true,
      child: SizedBox(
        height: kMinTapTarget,
        width: kMinTapTarget,
        child: Material(
          color: Colors.white,
          shape: CircleBorder(side: BorderSide(color: border)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Icon(icon, size: 20, color: const Color(0xFF0F172A)),
          ),
        ),
      ),
    );
  }
}

/// The lattice itself. Reads the clock, so an active bar repaints every frame
/// and an idle one paints nothing at all.
class _VoiceField extends StatelessWidget {
  const _VoiceField({
    required this.state,
    required this.muted,
    required this.clock,
    required this.devicePixelRatio,
    required this.ripples,
    required this.flights,
    required this.ink,
    required this.cellSize,
    required this.getLevel,
    required this.getSpectrum,
    required this.still,
  });

  final VoiceBarState state;
  final bool muted;
  final _RepaintClock clock;
  final double devicePixelRatio;
  final List<CrestRipple> ripples;
  final List<_WordFlight> flights;
  final Color ink;
  final double cellSize;
  final double Function()? getLevel;
  final List<double> Function()? getSpectrum;
  final bool still;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _FieldPainter(
        state: state,
        muted: muted,
        clock: clock,
        devicePixelRatio: devicePixelRatio,
        ripples: ripples,
        flights: flights,
        ink: ink,
        cellSize: cellSize,
        getLevel: getLevel,
        getSpectrum: getSpectrum,
        still: still,
        brightness: Theme.of(context).brightness,
      ),
      size: Size.infinite,
    );
  }
}

class _FieldPainter extends CustomPainter {
  _FieldPainter({
    required this.state,
    required this.muted,
    required this.clock,
    required this.devicePixelRatio,
    required this.ripples,
    required this.flights,
    required this.ink,
    required this.cellSize,
    required this.getLevel,
    required this.getSpectrum,
    required this.still,
    required this.brightness,
  }) : super(repaint: clock);

  final VoiceBarState state;
  final bool muted;
  final _RepaintClock clock;
  final double devicePixelRatio;
  final List<CrestRipple> ripples;
  final List<_WordFlight> flights;
  final Color ink;
  final double cellSize;
  final double Function()? getLevel;
  final List<double> Function()? getSpectrum;
  final bool still;
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    final field = fieldGeometry(size.width, size.height, devicePixelRatio, cellSize);
    final cell = field.cell;
    final cols = field.cols;
    final rows = field.rows;
    if (cols < 2 || rows < 2) return;

    final time = still ? 0.0 : clock.value;
    final spectrum = getSpectrum?.call();
    final level = getLevel?.call();
    final dark = brightness == Brightness.dark;
    final stops = state == VoiceBarState.thinking ? thinkingStops : spectralStops;
    final paint = Paint()..style = PaintingStyle.fill;
    final topInk = dark ? const Color(0xFFFCFDFF) : const Color(0xFF0F1A2E);
    final bodyInk = dark ? const Color(0xFFFFFFFF) : const Color(0xFF1E2D48);

    for (var x = 0; x < cols; x += 1) {
      final u = x / (cols - 1);
      var height = crest(state, u, time, spectrum: spectrum, muted: muted);
      if (level != null) height = math.min(1, height * (0.72 + 0.5 * level));
      if (!still) height = crestWithRipples(height, u, ripples, time);
      final color = _sampleStops(stops, u);
      final crestRow = ((1 - height) * (rows - 1)).round();

      for (var y = crestRow; y < rows; y += 1) {
        // Fuse white-hot along the base, open into checkerboards through the
        // middle, and hold single grains at the crest.
        final fromBase = rows - 1 - y;
        final local = fromBase / math.max(1, rows - crestRow);
        final threshold = bayer(x, y);
        final density = 1 - local * 0.92;
        final lit = threshold > density;
        if (!lit && local > 0.15) continue;

        final hot = local < 0.12;
        paint.color = hot
            ? topInk
            : (y == crestRow ? color : Color.lerp(color, bodyInk, dark ? 0.18 : 0.52) ?? bodyInk);
        canvas.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell, cell),
          paint,
        );
      }
    }

    // A word at a new position: its cells rise, land, then dissolve in Bayer order.
    if (!still) {
      for (final flight in flights) {
        final age = time - flight.born;
        if (age < 0 || age > 1.1) continue;
        final startCol = (flight.rect.left / cell).floor();
        final endCol = (flight.rect.right / cell).ceil();
        final startRow = (flight.rect.top / cell).floor();
        final endRow = (flight.rect.bottom / cell).ceil();
        final span = math.max(1, endCol - startCol);
        for (var x = startCol; x < endCol; x += 1) {
          for (var y = startRow; y < endRow; y += 1) {
            if (x < 0 || x >= cols || y < 0 || y >= rows) continue;
            final threshold = bayer(x, y);
            if (threshold < 0.22) continue;
            final delay = ((x - startCol) / span) * 0.16;
            final life = condenseAlpha(age, delay);
            if (life <= 0) continue;
            if (life < 1 && threshold > life) continue;
            final base = _sampleStops(stops, x / (cols - 1));
            paint.color = base.withValues(alpha: math.min(1, life * 1.6));
            canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), paint);
          }
        }
      }
    }

    // A 1px hairline rim keeps the field inside its surface.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = dark ? const Color(0x14FFFFFF) : const Color(0x1A0F1A2E),
    );
  }

  @override
  bool shouldRepaint(_FieldPainter old) =>
      old.state != state ||
      old.muted != muted ||
      old.still != still ||
      old.cellSize != cellSize ||
      old.brightness != brightness ||
      old.devicePixelRatio != devicePixelRatio ||
      !identical(old.flights, flights) ||
      old.flights.length != flights.length;
}
