import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

/// The teacher's voice for play lessons. It picks an Indian English voice
/// when the device has one, and when the device can't speak at all it still
/// keeps time, so captions and pictures move on as if she spoke.
class Narrator {
  Narrator({this.rate = 0.47});

  /// 0.5 is about normal speed on Android.
  double rate;
  bool muted = false;

  FlutterTts? _tts;
  bool _ready = false;
  bool _works = true;
  Completer<void>? _done;
  Timer? _timer;
  int _token = 0;

  Future<void> _setUp() async {
    if (_ready) return;
    _ready = true;
    try {
      final tts = _tts = FlutterTts();
      tts.setCompletionHandler(_finish);
      tts.setCancelHandler(_finish);
      tts.setErrorHandler((_) => _finish());
      await tts.awaitSpeakCompletion(true);
      var lang = 'en-US';
      try {
        final voices = await tts.getVoices;
        if (voices is List) {
          final indian = voices.whereType<Map>().where((v) {
            final l = '${v['locale'] ?? v['language'] ?? ''}'.toLowerCase().replaceAll('_', '-');
            return l == 'en-in';
          }).toList();
          if (indian.isNotEmpty) {
            lang = 'en-IN';
            // Prefer a voice the device marks as network-free and high quality.
            final pick = indian.firstWhere(
                (v) => '${v['name']}'.toLowerCase().contains('local'),
                orElse: () => indian.first);
            try {
              await tts.setVoice({'name': '${pick['name']}', 'locale': '${pick['locale']}'});
            } catch (_) {}
          }
        }
      } catch (_) {}
      try {
        await tts.setLanguage(lang);
      } catch (_) {}
    } catch (_) {
      _works = false;
    }
  }

  void _finish() {
    final d = _done;
    _done = null;
    if (d != null && !d.isCompleted) d.complete();
  }

  /// How long a line takes to read aloud, for captions when there's no voice.
  static Duration estimate(String text, double rate) {
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final perWord = (430 * (0.47 / rate.clamp(0.2, 1.0))).round();
    return Duration(milliseconds: (900 + words * perWord).clamp(1500, 20000));
  }

  /// Speaks [text] and completes when it has been said (or stopped).
  Future<void> say(String text) async {
    await stop();
    final my = ++_token;
    final done = _done = Completer<void>();
    final guess = estimate(text, rate);
    if (!muted) await _setUp();
    if (my != _token) return;
    if (muted || !_works || _tts == null) {
      _timer = Timer(guess, _finish);
      return done.future;
    }
    // If the voice never reports that it finished, move on anyway.
    _timer = Timer(guess * 2 + const Duration(seconds: 4), _finish);
    try {
      await _tts!.setSpeechRate(rate);
      final r = await _tts!.speak(text);
      if (r is int && r != 1) {
        // The device refused to speak: keep time instead.
        _timer?.cancel();
        _timer = Timer(guess, _finish);
      }
    } catch (_) {
      _works = false;
      _timer?.cancel();
      _timer = Timer(guess, _finish);
    }
    return done.future;
  }

  Future<void> stop() async {
    _token++;
    _timer?.cancel();
    _timer = null;
    _finish();
    try {
      if (_tts != null && _works) await _tts!.stop();
    } catch (_) {}
  }

  void dispose() {
    _timer?.cancel();
    _finish();
    try {
      _tts?.stop();
    } catch (_) {}
  }
}
