import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'providers.dart';
import 'web_audio_stub.dart' if (dart.library.js_interop) 'web_audio_web.dart';

/// Korean pronunciation via the device TTS engine (FR-CARD-05).
/// Official cards will switch to recorded audio files in M3.
class Pronouncer {
  Pronouncer(this._ref);

  final Ref _ref;
  FlutterTts? _tts;
  bool _available = true;

  Future<FlutterTts?> _engine() async {
    if (!_available) return null;
    if (_tts != null) return _tts;
    try {
      final tts = FlutterTts();
      await tts.setLanguage('ko-KR');
      return _tts = tts;
    } catch (e) {
      debugPrint('TTS unavailable: $e');
      _available = false;
      return null;
    }
  }

  Future<void> speak(String text) async {
    // Web: speak right inside the tap, or phone browsers stay silent.
    if (kIsWeb && webSpeak(text, _ref.read(settingsProvider).speechRate)) return;
    final tts = await _engine();
    if (tts == null) return;
    // Mobile engines treat 0.5 as normal speed; the web engine uses 1.0.
    final base = kIsWeb ? 1.0 : 0.5;
    try {
      await tts.stop();
      await tts.setSpeechRate(base * _ref.read(settingsProvider).speechRate);
      await tts.speak(text);
    } catch (e) {
      debugPrint('TTS failed: $e');
    }
  }
}

final pronouncerProvider = Provider<Pronouncer>((ref) => Pronouncer(ref));
