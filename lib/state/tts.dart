import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'providers.dart';
import 'web_audio_stub.dart' if (dart.library.js_interop) 'web_audio_web.dart';

/// Korean pronunciation (FR-CARD-05): the recorded file for text that has
/// one (Typecast voice, made by `tool/generate_tts.mjs`), the device's
/// speech engine for anything else, such as My Signs and scanned text.
class Pronouncer {
  Pronouncer(this._ref) {
    _loadRecordings();
  }

  final Ref _ref;
  FlutterTts? _tts;
  bool _available = true;
  AudioPlayer? _player;

  /// Recorded files by text, from assets/audio/manifest.json; empty until
  /// loaded or when the app ships without recordings.
  Map<String, String> _recordings = const {};

  static const manifestAsset = 'assets/audio/manifest.json';

  Future<void> _loadRecordings() async {
    try {
      final manifest = jsonDecode(await rootBundle.loadString(manifestAsset)) as Map<String, dynamic>;
      _recordings = (manifest['files'] as Map<String, dynamic>).cast<String, String>();
    } catch (e) {
      debugPrint('No recorded pronunciations: $e');
    }
  }

  /// The recording for [text] (spaces at the ends ignored), as an asset
  /// path relative to assets/, or null.
  String? recordingFor(String text) {
    final file = _recordings[text.trim()];
    return file == null ? null : 'audio/$file';
  }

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
    final rate = _ref.read(settingsProvider).speechRate;
    final recording = recordingFor(text);
    // Web: start right inside the tap, or phone browsers stay silent.
    if (kIsWeb) {
      if (recording != null && webPlayAsset('assets/$recording', rate)) return;
      if (webSpeak(text, rate)) return;
    }
    if (recording != null && await _playRecording(recording, rate)) return;
    final tts = await _engine();
    if (tts == null) return;
    // Mobile engines treat 0.5 as normal speed; the web engine uses 1.0.
    final base = kIsWeb ? 1.0 : 0.5;
    try {
      await tts.stop();
      await tts.setSpeechRate(base * rate);
      await tts.speak(text);
    } catch (e) {
      debugPrint('TTS failed: $e');
    }
  }

  Future<bool> _playRecording(String asset, double rate) async {
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.setPlaybackRate(rate);
      await player.play(AssetSource(asset));
      return true;
    } catch (e) {
      debugPrint('Recording failed, using the speech engine: $e');
      return false;
    }
  }

  void dispose() => _player?.dispose();
}

final pronouncerProvider = Provider<Pronouncer>((ref) {
  final p = Pronouncer(ref);
  ref.onDispose(p.dispose);
  return p;
});
