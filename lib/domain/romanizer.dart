/// Revised Romanization of Korean (국립국어원 로마자 표기법), used for
/// user-made cards (FR-OCR-05). Official cards ship reviewed romanization.
///
/// Implemented sound changes across syllable boundaries:
/// liaison (연음), palatalization (구개음화), nasalization (비음화),
/// lateralization (유음화), and ㅎ aspiration (격음화). Following the
/// standard, tensification (된소리) is not marked and ㅎ after ㄱ/ㄷ/ㅂ is
/// kept as `h` (nouns). ㄴ-insertion (e.g. 서울역) is not handled.
class Romanizer {
  const Romanizer();

  static const _base = 0xAC00;
  static const _last = 0xD7A3;

  static const _initials = [
    'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', 'ss', '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h', //
  ];

  static const _vowels = [
    'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae', 'oe', 'yo', //
    'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
  ];

  // Final consonant indices (0 = none).
  static const _jG = 1, _jGG = 2, _jGS = 3, _jN = 4, _jNJ = 5, _jNH = 6, _jD = 7;
  static const _jL = 8, _jLG = 9, _jLM = 10, _jLB = 11, _jLS = 12, _jLT = 13;
  static const _jLP = 14, _jLH = 15, _jM = 16, _jB = 17, _jBS = 18, _jS = 19;
  static const _jSS = 20, _jNG = 21, _jJ = 22, _jCH = 23, _jK = 24, _jT = 25;
  static const _jP = 26, _jH = 27;

  // Initial consonant indices.
  static const _cG = 0, _cN = 2, _cD = 3, _cR = 5, _cM = 6, _cS = 9;
  static const _cSilent = 11, _cJ = 12, _cH = 18;

  static const _vI = 20;

  /// Word-final (representative) pronunciation of each final consonant.
  static const _finalRoman = [
    '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'k', 'm', 'l', 'l', 'l', //
    'p', 'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't', 'k', 't', 'p', 't',
  ];

  static const _kClass = {_jG, _jGG, _jGS, _jLG, _jK};
  static const _tClass = {_jD, _jS, _jSS, _jJ, _jCH, _jT, _jH};
  static const _pClass = {_jB, _jBS, _jLP, _jP};
  static const _lClass = {_jL, _jLB, _jLS, _jLT, _jLH};

  /// Final consonant that moves to the next syllable before a vowel:
  /// (part kept as final, romanized onset of next syllable).
  static const _liaison = <int, (String, String)>{
    _jG: ('', 'g'), _jGG: ('', 'kk'), _jGS: ('k', 's'), _jN: ('', 'n'),
    _jNJ: ('n', 'j'), _jNH: ('', 'n'), _jD: ('', 'd'), _jL: ('', 'r'),
    _jLG: ('l', 'g'), _jLM: ('l', 'm'), _jLB: ('l', 'b'), _jLS: ('l', 's'),
    _jLT: ('l', 't'), _jLP: ('l', 'p'), _jLH: ('', 'r'), _jM: ('', 'm'),
    _jB: ('', 'b'), _jBS: ('p', 's'), _jS: ('', 's'), _jSS: ('', 'ss'),
    _jNG: ('ng', ''), _jJ: ('', 'j'), _jCH: ('', 'ch'), _jK: ('', 'k'),
    _jT: ('', 't'), _jP: ('', 'p'), _jH: ('', ''),
  };

  String romanize(String text) {
    final out = StringBuffer();
    final runes = text.runes.toList();
    for (var i = 0; i < runes.length; i++) {
      final s = _decompose(runes[i]);
      if (s == null) {
        out.writeCharCode(runes[i]);
        continue;
      }
      final prev = i > 0 ? _decompose(runes[i - 1]) : null;
      final next = i + 1 < runes.length ? _decompose(runes[i + 1]) : null;

      final onset = prev == null ? _initials[s.cho] : _join(prev.jong, s.cho, s.jung).$2;
      final coda = next == null ? _finalRoman[s.jong] : _join(s.jong, next.cho, next.jung).$1;
      out
        ..write(onset)
        ..write(_vowels[s.jung])
        ..write(coda);
    }
    return out.toString();
  }

  /// Romanizes the boundary between a syllable ending in [jong] and one
  /// starting with [cho]+[jung]. Returns (coda of first, onset of second).
  (String, String) _join(int jong, int cho, int jung) {
    final plainOnset = _initials[cho];
    if (jong == 0) return ('', plainOnset);

    // Liaison before a vowel, with palatalization of ㄷ/ㅌ before ㅣ.
    if (cho == _cSilent) {
      if (jung == _vI && jong == _jD) return ('', 'j');
      if (jung == _vI && (jong == _jT || jong == _jLT)) {
        return (jong == _jLT ? 'l' : '', 'ch');
      }
      return _liaison[jong]!;
    }

    // ㅎ final (incl. ㄶ, ㅀ) merges with the next consonant.
    if (jong == _jH || jong == _jNH || jong == _jLH) {
      final keep = jong == _jNH ? 'n' : (jong == _jLH ? 'l' : '');
      if (cho == _cG) return (keep, 'k');
      if (cho == _cD) return (keep, 't');
      if (cho == _cJ) return (keep, 'ch');
      if (cho == _cN) return jong == _jLH ? ('l', 'l') : ('n', 'n');
      if (cho == _cS) return (keep, 's');
      if (cho == _cH) return (keep, 'h');
    }

    // Nasalization: obstruent finals before ㄴ/ㅁ.
    if (cho == _cN || cho == _cM) {
      if (_kClass.contains(jong)) return ('ng', plainOnset);
      if (_tClass.contains(jong)) return ('n', plainOnset);
      if (_pClass.contains(jong)) return ('m', plainOnset);
      if (cho == _cN && _lClass.contains(jong)) return ('l', 'l');
    }

    // ㄹ onset after a consonant.
    if (cho == _cR) {
      if (jong == _jL || jong == _jN) return ('l', 'l');
      if (jong == _jM || jong == _jLM) return ('m', 'n');
      if (jong == _jNG) return ('ng', 'n');
      if (_kClass.contains(jong)) return ('ng', 'n');
      if (_pClass.contains(jong)) return ('m', 'n');
      if (_tClass.contains(jong)) return ('n', 'n');
    }

    return (_finalRoman[jong], plainOnset);
  }

  static ({int cho, int jung, int jong})? _decompose(int rune) {
    if (rune < _base || rune > _last) return null;
    final idx = rune - _base;
    return (cho: idx ~/ 588, jung: (idx % 588) ~/ 28, jong: idx % 28);
  }
}
