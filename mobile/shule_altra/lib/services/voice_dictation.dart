/// Real microphone dictation, through the platform's own speech recogniser.
///
/// There is no package here on purpose. Android and iOS both ship a speech
/// recogniser, and both are reachable from a screen through a method channel,
/// so the six-hour risk of adding `speech_to_text` (a new Android plugin, a new
/// Gradle dependency, a pub resolve on a network that already failed once) buys
/// nothing that forty lines of platform code does not.
///
/// What this is not: it is not a promise that the phone will dictate. A phone
/// with no recogniser, English-only language packs, or a microphone permission
/// the learner refuses all answer [VoiceDictationUnavailable] — with a reason
/// the screen can print, never an empty success.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Why dictation is not running. Every value is something the screen can say.
enum VoiceDictationUnavailable {
  /// Web, a desktop build, or a test — the channel exists only on a phone.
  notOnThisPlatform('Dictation runs on the phone app only.'),

  /// The platform has no recogniser or the language pack is missing.
  notAvailable('This phone has no speech recogniser for that language.'),

  /// The learner or the school switched the microphone off.
  permissionDenied('Microphone permission is off for Shule Altra.'),

  /// Any other platform error, reported with its own text.
  failed('The microphone could not start.');

  const VoiceDictationUnavailable(this.message);

  final String message;
}

/// Raised when dictation cannot start. Carries the reason, never a bare failure.
class VoiceDictationException implements Exception {
  const VoiceDictationException(this.reason, [this.detail = '']);

  final VoiceDictationUnavailable reason;

  /// The platform's own words, when it gave any.
  final String detail;

  String get message => detail.isEmpty ? reason.message : '${reason.message} ($detail)';

  @override
  String toString() => 'VoiceDictationException(${reason.name}): $message';
}

/// One dictation session: start it, take words as they arrive, stop it.
///
/// Deliberately a plain class with a channel, so a widget test can hand in a
/// fake and prove the screen's behaviour without a microphone.
class VoiceDictation {
  VoiceDictation({MethodChannel? channel, TargetPlatform? platform})
      : _channel = channel ?? const MethodChannel(_channelName),
        _platform = platform ?? defaultTargetPlatform;

  static const String _channelName = 'shule_altra/dictation';

  /// Called with each recognised phrase. A recogniser may revise its guess, so
  /// the screen treats these as the phrase so far, not as appended words.
  ValueChanged<String>? onWords;

  /// Called once when the session ends, with the best final phrase (may be '').
  ValueChanged<String>? onDone;

  /// Called with a reason when the session could not start or died mid-way.
  ValueChanged<VoiceDictationException>? onError;

  /// 0..1 loudness, if the platform reports it. Never invented: stays 0 until
  /// the first level arrives, so a still wave means a silent room.
  double get level => _level;
  double _level = 0;

  final MethodChannel _channel;
  final TargetPlatform _platform;
  bool _listening = false;

  bool get isListening => _listening;

  /// Whether the platform could plausibly dictate at all, without asking the
  /// microphone. Used to decide whether to offer the control.
  bool get isSupported => _platform == TargetPlatform.android || _platform == TargetPlatform.iOS;

  Future<void> start({String localeId = ''}) async {
    if (!isSupported) {
      throw VoiceDictationException(VoiceDictationUnavailable.notOnThisPlatform);
    }
    if (_listening) return;
    // Registered before the call: a recogniser on a fast phone can emit its
    // first level or even its first word before `start` returns, and a channel
    // with no handler drops those frames silently.
    _channel.setMethodCallHandler(_handle);
    try {
      await _channel.invokeMethod<void>('start', <String, Object?>{'localeId': localeId});
      _listening = true;
    } on PlatformException catch (error) {
      _channel.setMethodCallHandler(null);
      throw VoiceDictationException(_reasonFor(error.code), error.message ?? '');
    } on MissingPluginException {
      _channel.setMethodCallHandler(null);
      throw VoiceDictationException(
        VoiceDictationUnavailable.notAvailable,
        'this build has no dictation bridge',
      );
    }
  }

  Future<void> stop() async {
    // Always tell the platform, even after it reported its own end: the Kotlin
    // bridge releases the recogniser and the microphone on this call.
    _listening = false;
    _level = 0;
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException catch (_) {
      // Stopping a session the platform already ended is not a failure; the
      // meter is cleared so a stale reading cannot keep the wave moving.
      _level = 0;
    } on MissingPluginException catch (_) {
      // No bridge in this build: nothing to release, and the next start will
      // report the missing recogniser by name.
      _level = 0;
    } finally {
      _channel.setMethodCallHandler(null);
    }
  }

  Future<void> _handle(MethodCall call) async {
    final args = call.arguments is Map ? Map<String, Object?>.from(call.arguments as Map) : const <String, Object?>{};
    switch (call.method) {
      case 'words':
        final text = (args['text'] as String? ?? '').trim();
        if (text.isNotEmpty) onWords?.call(text);
      case 'level':
        final raw = args['level'];
        final value = raw is num ? raw.toDouble() : 0.0;
        _level = value.clamp(0.0, 1.0).toDouble();
      case 'done':
        _listening = false;
        _level = 0;
        onDone?.call((args['text'] as String? ?? '').trim());
      case 'error':
        _listening = false;
        _level = 0;
        onError?.call(VoiceDictationException(
          _reasonFor(args['code'] as String? ?? ''),
          args['message'] as String? ?? '',
        ));
    }
  }

  static VoiceDictationUnavailable _reasonFor(String code) {
    switch (code) {
      case 'permission_denied':
      case 'insufficient_permissions':
        return VoiceDictationUnavailable.permissionDenied;
      case 'not_available':
      case 'language_not_supported':
        return VoiceDictationUnavailable.notAvailable;
      default:
        return VoiceDictationUnavailable.failed;
    }
  }
}
