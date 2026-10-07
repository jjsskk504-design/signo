import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/domain/romanizer.dart';

void main() {
  const r = Romanizer();

  void expectRoman(Map<String, String> cases) {
    cases.forEach((ko, roman) => expect(r.romanize(ko), roman, reason: ko));
  }

  test('basic syllables and representative finals', () {
    expectRoman({
      '김밥': 'gimbap',
      '약국': 'yakguk',
      '출구': 'chulgu',
      '입구': 'ipgu',
      '꽃': 'kkot',
      '닭': 'dak',
      '부엌': 'bueok',
      '라면': 'ramyeon',
      '커피': 'keopi',
    });
  });

  test('all vowels', () {
    expectRoman({
      '아애야얘어에여예': 'aaeyayaeeoeyeoye',
      '오와왜외요우워웨위유으의이': 'owawaeoeyouwowewiyueuuii',
    });
  });

  test('liaison (연음) carries a final consonant onto a following vowel', () {
    expectRoman({
      '편의점': 'pyeonuijeom',
      '금연': 'geumyeon',
      '떡볶이': 'tteokbokki',
      '꽃이': 'kkochi',
      '읽어': 'ilgeo',
      '갈아타는': 'garataneun',
      '병원': 'byeongwon',
      '출입': 'churip',
    });
  });

  test('palatalization (구개음화)', () {
    expectRoman({
      '해돋이': 'haedoji',
      '같이': 'gachi',
      '굳이': 'guji',
    });
  });

  test('nasalization (비음화)', () {
    expectRoman({
      '백마': 'baengma',
      '국물': 'gungmul',
      '앞문': 'ammun',
      '맏며느리': 'manmyeoneuri',
    });
  });

  test('ㄹ assimilation (유음화, ㄹ 비음화)', () {
    expectRoman({
      '신라': 'silla',
      '종로': 'jongno',
      '설날': 'seollal',
      '별내': 'byeollae',
      '왕십리': 'wangsimni',
      '정류장': 'jeongnyujang',
      '백리': 'baengni',
      '심리': 'simni',
    });
  });

  test('ㅎ aspiration, but ㅎ is kept after ㄱ/ㄷ/ㅂ in nouns', () {
    expectRoman({
      '좋고': 'joko',
      '놓다': 'nota',
      '많다': 'manta',
      '좋아': 'joa',
      '싫어': 'sireo',
      '묵호': 'mukho',
      '집현전': 'jiphyeonjeon',
      '은행': 'eunhaeng',
    });
  });

  test('tensification is not written', () {
    expectRoman({'맛집': 'matjip', '국밥': 'gukbap', '삼겹살': 'samgyeopsal'});
  });

  test('spaces split words and non-Hangul passes through', () {
    expectRoman({
      '버스 정류장': 'beoseu jeongnyujang',
      '타는 곳': 'taneun got',
      'PC방': 'PCbang',
      '2번 출구': '2beon chulgu',
      '': '',
    });
  });

  test('no assimilation across a space', () {
    expect(r.romanize('국 물'), 'guk mul');
  });
}
