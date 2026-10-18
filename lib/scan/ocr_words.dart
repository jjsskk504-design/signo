/// Cleaning up what the browser's text reader (Tesseract) finds in a sign
/// photo: it reads stray strokes and patterns as short junk words, and often
/// splits Korean into single syllables.
library;

import 'quality/frame_analyzer.dart' show NRect;
import 'sign_language.dart' show ScriptCounts, overlap;

/// A line read in one pass, with how sure the reader was of its words.
class ReadLine {
  const ReadLine(this.text, this.box, this.confidence);

  final String text;
  final NRect box;

  /// Mean confidence of the kept words, 0–100.
  final double confidence;

  /// Korean counts double: the reader is here for Korean signs.
  double get score {
    final c = ScriptCounts.of(text);
    return (c.hangul * 2 + c.latin) * confidence / 100;
  }
}

/// Combines the lines several passes over the same photo read: where lines
/// overlap the best scored one wins; the rest come back in reading order.
List<ReadLine> mergePasses(Iterable<ReadLine> lines) {
  final ranked = lines.toList()..sort((a, b) => b.score.compareTo(a.score));
  final kept = <ReadLine>[];
  for (final l in ranked) {
    if (kept.every((k) => overlap(k.box, l.box) < .5)) kept.add(l);
  }
  kept.sort((a, b) => (a.box.top - b.box.top).abs() > .02 ? a.box.top.compareTo(b.box.top) : a.box.left.compareTo(b.box.left));
  return kept;
}

/// Words read less surely than this are left out.
const minHangulConfidence = 60.0, minLatinConfidence = 80.0;

final _edges = RegExp(r'^[^가-힣A-Za-z0-9]+|[^가-힣A-Za-z0-9]+$');
final _hangul = RegExp('[가-힣]');

/// [word] without punctuation around it.
String cleanWord(String word) => word.replaceAll(_edges, '');

/// Whether a (cleaned) word is likely real: Korean read fairly surely, or
/// Latin letters and numbers read surely.
bool keepWord(String word, double confidence) {
  if (word.isEmpty) return false;
  if (_hangul.hasMatch(word)) return confidence >= minHangulConfidence;
  return confidence >= minLatinConfidence && (word.length >= 2 || RegExp(r'^\d+$').hasMatch(word));
}

/// Whether a line is worth showing: some Korean, or a real Latin word.
bool keepLine(String text) => _hangul.hasMatch(text) || RegExp('[A-Za-z]{3}').hasMatch(text);

/// Joins a line's words, running single Korean syllables (마 스 크) together.
String joinWords(List<String> words) {
  bool single(String s) => s.length == 1 && _hangul.hasMatch(s);
  final out = StringBuffer();
  for (var i = 0; i < words.length; i++) {
    if (i > 0 && !(single(words[i]) && single(words[i - 1]))) out.write(' ');
    out.write(words[i]);
  }
  return out.toString();
}
