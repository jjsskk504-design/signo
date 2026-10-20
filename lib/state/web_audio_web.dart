import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

/// Sound for the web build. Phone browsers only allow audio that starts in
/// the same moment as a tap, so everything here runs synchronously from the
/// gesture: no plugin round trips, no awaits before play().

final _swipe = <bool, web.HTMLAudioElement>{};
bool _unlocked = false;

web.HTMLAudioElement _element(bool known) => _swipe[known] ??= web.HTMLAudioElement()
  ..src = ui_web.assetManager.getAssetUrl(known ? 'assets/sounds/swipe_known.wav' : 'assets/sounds/swipe_unknown.wav')
  ..preload = 'auto';

/// Call from the first touch: iOS Safari only lets an audio element play
/// later if it was started once inside a gesture, so each one is played
/// silently and stopped here.
void webUnlockAudio() {
  if (_unlocked) return;
  _unlocked = true;
  for (final known in [true, false]) {
    final a = _element(known)..muted = true;
    a.play().toDart.then((_) {
      a
        ..pause()
        ..currentTime = 0
        ..muted = false;
    }, onError: (Object _) {
      a.muted = false;
    });
  }
  // Voices load lazily on some phones; asking early fills the list.
  web.window.speechSynthesis.getVoices();
}

/// Plays the swipe sound now; true when the web handled it.
bool webPlaySwipe(bool known) {
  final a = _element(known)
    ..muted = false
    ..currentTime = 0;
  a.play().toDart.catchError((Object _) => null);
  return true;
}

web.HTMLAudioElement? _voice;

/// Plays a recorded pronunciation ([asset] as in pubspec, e.g.
/// assets/audio/x.mp3) now, at [rate] (1.0 = normal); true when started.
bool webPlayAsset(String asset, double rate) {
  web.window.speechSynthesis.cancel();
  final a = _voice ??= web.HTMLAudioElement()..preload = 'auto';
  a
    ..pause()
    ..src = ui_web.assetManager.getAssetUrl(asset)
    ..playbackRate = rate
    ..muted = false;
  a.play().toDart.catchError((Object _) => null);
  return true;
}

/// Speaks Korean now with the browser's speech engine; [rate] 1.0 = normal.
/// Returns false when the browser has no speech synthesis.
bool webSpeak(String text, double rate) {
  final synth = web.window.speechSynthesis;
  final u = web.SpeechSynthesisUtterance(text)
    ..lang = 'ko-KR'
    ..rate = rate;
  final voices = synth.getVoices().toDart;
  for (final v in voices) {
    if (v.lang.toLowerCase().startsWith('ko')) {
      u.voice = v;
      break;
    }
  }
  synth
    ..cancel()
    ..speak(u);
  return true;
}

/// Whether this browser has any Korean voice (voices may still be loading).
bool webHasKoreanVoice() =>
    web.window.speechSynthesis.getVoices().toDart.any((v) => v.lang.toLowerCase().startsWith('ko'));
