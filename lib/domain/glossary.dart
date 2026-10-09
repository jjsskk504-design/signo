import '../models/sign_card.dart';
import 'romanizer.dart';

/// Word-by-word meanings for any Korean text (a photo area, a My Signs
/// card), built from the official cards: whole signs (출입금지) and the
/// pieces their breakdowns name (출입, 금지, 관계자 ...).
///
/// [split] matches the longest known word at each position, so 관계자 외
/// 출입금지 becomes 관계자 · 외 · 출입금지; unknown stretches (a shop name
/// like 누리) stay as one piece without a meaning.
class Glossary {
  /// [words] adds everyday sign words (assets/content/words.json); card
  /// words win where both have an entry.
  Glossary(Iterable<SignCard> cards, {Map<String, Map<String, String>> words = const {}}) {
    words.forEach(_add);
    for (final c in cards) {
      // Morphemes first, so a whole-sign entry with the same spelling wins.
      for (final m in c.breakdown) {
        _add(m.ko, m.gloss);
      }
    }
    for (final c in cards) {
      _add(c.textKo, {for (final e in c.meaning.entries) e.key: _short(e.value)});
    }
  }

  final _words = <String, Map<String, String>>{};
  int _longest = 0;

  static const _romanizer = Romanizer();
  static final _hangul = RegExp(r'[가-힣]');

  void _add(String ko, Map<String, String> gloss) {
    final key = ko.replaceAll(' ', '');
    if (key.isEmpty || gloss.isEmpty) return;
    _words[key] = gloss;
    if (key.length > _longest) _longest = key.length;
  }

  /// "Gimbap — rice and fillings…" → "Gimbap": the headword of a meaning.
  static String _short(String meaning) => meaning.split(' — ').first.trim();

  bool get isEmpty => _words.isEmpty;

  /// The pieces of [text] (spaces and other characters dropped) with their
  /// meaning where known.
  List<Morpheme> split(String text) {
    final out = <Morpheme>[];
    var unknown = StringBuffer();
    void flushUnknown() {
      if (unknown.isEmpty) return;
      final ko = unknown.toString();
      out.add(Morpheme(ko: ko, roman: _romanizer.romanize(ko), gloss: const {}));
      unknown = StringBuffer();
    }

    for (final run in text.split(RegExp('[^가-힣]+'))) {
      var i = 0;
      while (i < run.length) {
        String? hit;
        for (var len = _longest < run.length - i ? _longest : run.length - i; len >= 1; len--) {
          final w = run.substring(i, i + len);
          // A single syllable only counts when it stands alone or is a known
          // suffix-like word (외, 역, 점); it must not split a longer name.
          if (_words.containsKey(w) && (len > 1 || _standsAlone(run, i))) {
            hit = w;
            break;
          }
        }
        if (hit == null) {
          unknown.write(run[i]);
          i++;
          continue;
        }
        flushUnknown();
        out.add(Morpheme(ko: hit, roman: _romanizer.romanize(hit), gloss: _words[hit]!));
        i += hit.length;
      }
      flushUnknown();
    }
    return out;
  }

  /// Whether a one-syllable word at [i] is a word of its own: the whole run,
  /// or right after a known word (관계자|외).
  bool _standsAlone(String run, int i) {
    if (run.length == 1) return true;
    if (i == 0) return false;
    for (var len = 1; len <= i && len <= _longest; len++) {
      if (_words.containsKey(run.substring(i - len, i)) && len > 1) return true;
    }
    return false;
  }

  /// True when [text] has Korean letters and at least one known word — then
  /// a breakdown is worth showing.
  bool explains(String text) => _hangul.hasMatch(text) && split(text).any((m) => m.gloss.isNotEmpty);
}
