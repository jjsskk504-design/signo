import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

/// On-device translation of sign text with ML Kit (FR-OCR-12). Each
/// language needs a ~30 MB pack, downloaded once; English is built in.
/// After that, translation works offline.
class SignTranslator {
  final _models = OnDeviceTranslatorModelManager();
  final _open = <String, OnDeviceTranslator>{};

  /// Whether ML Kit can translate this language at all.
  static bool supports(String code) => BCP47Code.fromRawValue(code) != null;

  /// Languages whose pack still has to be downloaded for [from] → [to].
  Future<List<String>> missingPacks(String from, String to) async {
    final missing = <String>[];
    for (final code in {from, to}) {
      if (code == TranslateLanguage.english.bcpCode) continue;
      if (!await _models.isModelDownloaded(code)) missing.add(code);
    }
    return missing;
  }

  /// Downloads the packs; works on mobile data too, since the user asked.
  Future<void> download(List<String> codes) async {
    for (final code in codes) {
      final ok = await _models.downloadModel(code, isWifiRequired: false);
      if (!ok) throw StateError('Download of $code failed');
    }
  }

  Future<String> translate(String text, {required String from, required String to}) {
    final key = '$from>$to';
    final t = _open[key] ??= OnDeviceTranslator(
      sourceLanguage: BCP47Code.fromRawValue(from)!,
      targetLanguage: BCP47Code.fromRawValue(to)!,
    );
    return t.translateText(text);
  }

  void dispose() {
    for (final t in _open.values) {
      t.close().catchError((Object e) => debugPrint('Translator close: $e'));
    }
    _open.clear();
  }
}

final signTranslatorProvider = Provider<SignTranslator>((ref) {
  final t = SignTranslator();
  ref.onDispose(t.dispose);
  return t;
});
