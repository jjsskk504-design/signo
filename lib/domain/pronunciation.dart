/// Standard pronunciation of a Korean word (표준 발음법), for the
/// "Pronunciation" line of a sign: 맛집 → 맏찝, 국물 → 궁물, 같이 → 가치.
///
/// Covers the regular sound changes at each syllable boundary: linking a
/// final consonant to a following vowel, the seven final sounds, tensing
/// after ㄱ·ㄷ·ㅂ, nasalizing, lateralizing, aspirating and dropping ㅎ, and
/// palatalizing. Changes that depend on the word's make-up (사이시옷 tensing
/// as in 김밥 [김빱], ㄴ insertion as in 솜이불 [솜니불]) are not rules here;
/// a card gives those itself. Each word of a phrase is pronounced on its
/// own and anything that is not Hangul passes through.
class Pronunciation {
  const Pronunciation();

  // Onsets (초성) by index.
  static const _g = 0, _gg = 1, _n = 2, _d = 3, _dd = 4, _r = 5, _m = 6, _b = 7, _bb = 8, _s = 9, _ss = 10;
  static const _ng = 11, _j = 12, _jj = 13, _ch = 14, _k = 15, _t = 16, _p = 17, _h = 18;

  // Finals (종성) by index.
  static const _fNone = 0, _fG = 1, _fGG = 2, _fGS = 3, _fN = 4, _fNJ = 5, _fNH = 6, _fD = 7, _fL = 8;
  static const _fLG = 9, _fLM = 10, _fLB = 11, _fLS = 12, _fLT = 13, _fLP = 14, _fLH = 15, _fM = 16, _fB = 17;
  static const _fBS = 18, _fS = 19, _fSS = 20, _fNG = 21, _fJ = 22, _fCH = 23, _fK = 24, _fT = 25, _fP = 26, _fH = 27;

  /// The vowel ㅣ (and ㅑㅕㅛㅠ start like it, but only ㅣ palatalizes).
  static const _vI = 20;

  /// Final → (final left behind, onset that moves on) when a vowel follows.
  static const _split = {
    _fG: (_fNone, _g), _fGG: (_fNone, _gg), _fGS: (_fG, _ss), _fN: (_fNone, _n), _fNJ: (_fN, _j),
    _fD: (_fNone, _d), _fL: (_fNone, _r), _fLG: (_fL, _g), _fLM: (_fL, _m), _fLB: (_fL, _b),
    _fLS: (_fL, _ss), _fLT: (_fL, _t), _fLP: (_fL, _p), _fM: (_fNone, _m), _fB: (_fNone, _b),
    _fBS: (_fB, _ss), _fS: (_fNone, _s), _fSS: (_fNone, _ss), _fJ: (_fNone, _j), _fCH: (_fNone, _ch),
    _fK: (_fNone, _k), _fT: (_fNone, _t), _fP: (_fNone, _p),
  };

  /// The seven final sounds a final is heard as (제8~11항).
  static const _sound = {
    _fG: _fG, _fGG: _fG, _fK: _fG, _fGS: _fG, _fLG: _fG,
    _fN: _fN, _fNJ: _fN, _fNH: _fN,
    _fD: _fD, _fS: _fD, _fSS: _fD, _fJ: _fD, _fCH: _fD, _fT: _fD, _fH: _fD,
    _fL: _fL, _fLB: _fL, _fLS: _fL, _fLT: _fL, _fLH: _fL,
    _fM: _fM, _fLM: _fM,
    _fB: _fB, _fP: _fB, _fBS: _fB, _fLP: _fB,
    _fNG: _fNG,
  };

  static const _tense = {_g: _gg, _d: _dd, _b: _bb, _s: _ss, _j: _jj};
  static const _aspirate = {_g: _k, _d: _t, _b: _p, _j: _ch};
  static const _nasal = {_fG: _fNG, _fD: _fN, _fB: _fM};

  /// Finals that turn a following ㅎ into an aspirate, with what stays
  /// behind: 축하 [추카], 입학 [이팍], 못하다 [모타다], 밝히다 [발키다].
  static const _beforeH = {
    _fG: (_fNone, _k), _fGG: (_fNone, _k), _fK: (_fNone, _k), _fLG: (_fL, _k),
    _fD: (_fNone, _t), _fS: (_fNone, _t), _fSS: (_fNone, _t), _fT: (_fNone, _t), _fCH: (_fNone, _ch), _fJ: (_fNone, _ch),
    _fB: (_fNone, _p), _fP: (_fNone, _p), _fLB: (_fL, _p),
    _fNJ: (_fN, _ch),
  };

  String of(String text) => text.split(' ').map(_word).join(' ');

  String _word(String word) {
    // Runs of Hangul syllables change together; anything else splits them.
    final out = StringBuffer();
    final run = <List<int>>[];
    void flush() {
      _apply(run);
      for (final s in run) {
        out.writeCharCode(0xAC00 + (s[0] * 21 + s[1]) * 28 + s[2]);
      }
      run.clear();
    }

    for (final c in word.runes) {
      if (c >= 0xAC00 && c <= 0xD7A3) {
        final i = c - 0xAC00;
        run.add([i ~/ 588, (i % 588) ~/ 28, i % 28]);
      } else {
        flush();
        out.writeCharCode(c);
      }
    }
    flush();
    return out.toString();
  }

  void _apply(List<List<int>> s) {
    for (var i = 0; i + 1 < s.length; i++) {
      final a = s[i], b = s[i + 1];
      final f = a[2], o = b[0];
      if (f == _fNone) continue;

      if (o == _ng) {
        // ㅎ falls silent before a vowel: 좋아 [조아], 않아 [아나], 싫어 [시러].
        if (f == _fH) {
          a[2] = _fNone;
        } else if (f == _fNH || f == _fLH) {
          a[2] = _fNone;
          b[0] = f == _fNH ? _n : _r;
        } else if (f != _fNG) {
          final (left, moved) = _split[f]!;
          a[2] = left;
          // ㄷ·ㅌ before 이 become ㅈ·ㅊ (같이 [가치]).
          b[0] = b[1] == _vI && moved == _d ? _j : (b[1] == _vI && moved == _t ? _ch : moved);
        }
        continue;
      }

      if (o == _h && _beforeH.containsKey(f)) {
        final (left, onset) = _beforeH[f]!;
        a[2] = left;
        b[0] = onset == _t && b[1] == _vI ? _ch : onset; // 닫히다 [다치다]
        continue;
      }

      if (f == _fH || f == _fNH || f == _fLH) {
        final left = f == _fH ? _fNone : (f == _fNH ? _fN : _fL);
        if (_aspirate.containsKey(o)) {
          a[2] = left; // 많다 [만타], 놓고 [노코]
          b[0] = _aspirate[o]!;
        } else if (o == _s) {
          a[2] = left; // 놓소 [노쏘]
          b[0] = _ss;
        } else if (o == _n) {
          a[2] = f == _fLH ? _fL : _fN; // 놓는 [논는], 뚫는 [뚤른]
          if (f == _fLH) b[0] = _r;
        } else {
          a[2] = left == _fNone ? _fD : left;
        }
        continue;
      }

      var sound = _sound[f]!;
      var onset = o;
      if (onset == _r) {
        if (sound == _fN && f == _fN) {
          sound = _fL; // 신라 [실라]
        } else if (sound != _fL) {
          onset = _n; // 종로 [종노], 독립 [독닙] → [동닙]
        }
      } else if (onset == _n && sound == _fL) {
        onset = _r; // 설날 [설랄]
      }
      if (_nasal.containsKey(sound) && (onset == _n || onset == _m)) {
        sound = _nasal[sound]!; // 국물 [궁물]
      } else if (_nasal.containsKey(sound) && _tense.containsKey(onset)) {
        onset = _tense[onset]!; // 맛집 [맏찝]
      }
      a[2] = sound;
      b[0] = onset;
    }
    final last = s.isEmpty ? null : s.last;
    if (last != null && last[2] != _fNone) last[2] = _sound[last[2]]!;
  }
}
