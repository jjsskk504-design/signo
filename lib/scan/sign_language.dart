import 'quality/frame_analyzer.dart' show NRect;

/// Writing systems ML Kit text recognition can read (Latin is read by every
/// recognizer; the others each need their own model).
enum OcrScript { korean, japanese, chinese }

/// Character counts per writing system in a piece of text.
class ScriptCounts {
  const ScriptCounts({this.hangul = 0, this.kana = 0, this.han = 0, this.latin = 0, this.devanagari = 0, this.other = 0});

  factory ScriptCounts.of(String text) {
    var hangul = 0, kana = 0, han = 0, latin = 0, deva = 0, other = 0;
    for (final r in text.runes) {
      if ((r >= 0xAC00 && r <= 0xD7A3) || (r >= 0x1100 && r <= 0x11FF) || (r >= 0x3130 && r <= 0x318F)) {
        hangul++;
      } else if ((r >= 0x3040 && r <= 0x30FF) || (r >= 0x31F0 && r <= 0x31FF) || (r >= 0xFF66 && r <= 0xFF9D)) {
        kana++;
      } else if ((r >= 0x4E00 && r <= 0x9FFF) || (r >= 0x3400 && r <= 0x4DBF) || (r >= 0xF900 && r <= 0xFAFF)) {
        han++;
      } else if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A) || (r >= 0xC0 && r <= 0x24F) || (r >= 0x1E00 && r <= 0x1EFF)) {
        latin++; // includes Vietnamese and other accented letters
      } else if (r >= 0x0900 && r <= 0x097F) {
        deva++;
      } else if (_isLetter(r)) {
        other++;
      }
    }
    return ScriptCounts(hangul: hangul, kana: kana, han: han, latin: latin, devanagari: deva, other: other);
  }

  final int hangul, kana, han, latin, devanagari, other;

  int get letters => hangul + kana + han + latin + devanagari + other;

  /// Characters this recognizer is built for; text from the wrong recognizer
  /// (e.g. the Korean model guessing at Chinese) scores low.
  int nativeFor(OcrScript s) => switch (s) {
        OcrScript.korean => hangul * 2 + latin,
        OcrScript.japanese => kana * 2 + han,
        OcrScript.chinese => han * 2 - kana * 2,
      };

  // Letters in scripts ML Kit can't read are still counted as "other" so a
  // line is not mistaken for a number. Rough ranges: Greek, Cyrillic,
  // Arabic, Hebrew, Thai.
  static bool _isLetter(int r) =>
      (r >= 0x370 && r <= 0x3FF) || (r >= 0x400 && r <= 0x4FF) || (r >= 0x590 && r <= 0x6FF) || (r >= 0xE00 && r <= 0xE7F);
}

/// A recognized line before languages are decided.
class OcrLine {
  const OcrLine(this.text, this.box, this.script);

  final String text;
  final NRect box;

  /// The recognizer that produced it.
  final OcrScript script;
}

/// Overlap as a share of the smaller box.
double overlap(NRect a, NRect b) {
  final w = (a.left + a.width < b.left + b.width ? a.left + a.width : b.left + b.width) - (a.left > b.left ? a.left : b.left);
  final h = (a.top + a.height < b.top + b.height ? a.top + a.height : b.top + b.height) - (a.top > b.top ? a.top : b.top);
  if (w <= 0 || h <= 0) return 0;
  final small = a.area < b.area ? a.area : b.area;
  return small <= 0 ? 0 : w * h / small;
}

/// Combines what each recognizer read from the same photo. Every line is
/// scored by how much of it is in its recognizer's own script; where lines
/// overlap the higher score wins, so a Japanese line comes from the Japanese
/// model and a Korean line from the Korean one. Lines with no letters
/// (phone numbers, prices) are kept only from the Korean pass.
List<OcrLine> mergeOcr(List<OcrLine> candidates) {
  final scored = <(OcrLine, int)>[];
  for (final l in candidates) {
    final c = ScriptCounts.of(l.text);
    if (l.text.trim().isEmpty) continue;
    if (c.letters == 0) {
      if (l.script == OcrScript.korean) scored.add((l, 0));
      continue;
    }
    final s = c.nativeFor(l.script);
    if (s > 0) scored.add((l, s));
  }
  scored.sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : a.$1.script.index.compareTo(b.$1.script.index));
  final kept = <OcrLine>[];
  for (final (l, _) in scored) {
    if (kept.every((k) => overlap(k.box, l.box) < .5)) kept.add(l);
  }
  kept.sort((a, b) => (a.box.top - b.box.top).abs() > .02 ? a.box.top.compareTo(b.box.top) : a.box.left.compareTo(b.box.left));
  return kept;
}

/// Language of a line decided from its letters alone (BCP-47), or null when
/// it needs language identification (Latin and other scripts). Lines of
/// only Chinese characters count as Japanese when the photo has kana.
String? languageFromScript(String text, {bool photoHasKana = false}) {
  final c = ScriptCounts.of(text);
  if (c.letters == 0) return null;
  if (c.hangul > 0 && c.hangul >= c.kana + c.han) return 'ko';
  if (c.kana > 0) return 'ja';
  if (c.han > 0) return photoHasKana ? 'ja' : 'zh';
  if (c.devanagari > c.latin) return 'hi';
  return null;
}

/// Maps a language-ID result to a language code, or null when undetermined.
/// Romanized Chinese/Japanese etc. (`zh-Latn`) can't be translated as such.
String? normalizeIdentified(String tag) {
  if (tag == 'und' || tag.isEmpty || tag.contains('-Latn')) return null;
  return tag.split('-').first;
}

/// The translation language code for an app language setting.
String targetLanguageFor(String uiLanguage) => uiLanguage.split('-').first; // zh-Hans → zh

/// Display names for the languages a visitor is most likely to meet.
const languageNames = {
  'ko': 'Korean',
  'en': 'English',
  'ja': 'Japanese',
  'zh': 'Chinese',
  'vi': 'Vietnamese',
  'th': 'Thai',
  'id': 'Indonesian',
  'ms': 'Malay',
  'tl': 'Tagalog',
  'hi': 'Hindi',
  'ru': 'Russian',
  'fr': 'French',
  'de': 'German',
  'es': 'Spanish',
  'it': 'Italian',
  'pt': 'Portuguese',
  'ar': 'Arabic',
  'tr': 'Turkish',
};

String languageName(String code) => languageNames[code] ?? code.toUpperCase();
