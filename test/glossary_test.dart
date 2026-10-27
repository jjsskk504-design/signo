import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/data/content_repository.dart';
import 'package:sign_swipe/domain/glossary.dart';

void main() {
  final cards = ContentRepository.parseDecks(File(ContentRepository.assetPath).readAsStringSync())
      .expand((d) => d.cards)
      .toList();
  final g = Glossary(cards, words: ContentRepository.parseWords(File(ContentRepository.wordsPath).readAsStringSync()));

  List<String> words(String text) => g.split(text).map((m) => m.ko).toList();
  String? en(String text, String ko) => g.split(text).firstWhere((m) => m.ko == ko).gloss['en'];

  test('whole signs are found inside longer text', () {
    expect(words('대사관 앞 환전'), ['대사관', '앞', '환전']);
    expect(en('대사관 앞 환전', '환전'), 'Currency exchange');
    expect(en('대사관 앞 환전', '앞'), 'in front of');
    expect(en('이 건물 출입금지', '출입금지'), 'No entry, keep out');
  });

  test('a shop name stays one unknown piece next to a known word', () {
    final parts = g.split('누리약국');
    expect(parts.map((m) => m.ko), ['누리', '약국']);
    expect(parts.first.gloss, isEmpty);
    expect(parts.last.gloss['en'], 'Pharmacy');
    expect(parts.last.roman, 'yakguk');
  });

  test('meanings come in every app language and are headwords', () {
    final p = g.split('김밥천국').first;
    expect(p.ko, '김밥');
    expect(p.gloss['en'], 'Gimbap');
    expect(p.gloss['ja'], isNotEmpty);
    expect(p.gloss['vi'], isNotEmpty);
  });

  test('numbers and Latin letters are skipped; nothing known means nothing to explain', () {
    expect(words('24시 OPEN'), isNot(contains('OPEN')));
    expect(g.explains('COEX EXIT 5'), isFalse);
    expect(g.explains('누리'), isFalse);
  });

  test('everyday words fill the gaps between card words', () {
    expect(words('서울권역 응급의료센터'), ['서울', '권역', '응급', '의료', '센터']);
    expect(en('서울권역 응급의료센터', '센터'), 'center');
    expect(words('국제우편 스마트접수'), ['국제', '우편', '스마트', '접수']);
    expect(g.explains('서울대학교병원'), isTrue);
  });

  test('a known two-syllable word is not cut into single syllables', () {
    // 미 alone is "push" (미세요); inside 미소 it must stay "smile".
    expect(words('서울미소치과'), ['서울', '미소', '치과']);
    expect(en('서울미소치과', '미소'), 'smile');
    expect(words('치과의원'), ['치과', '의원']);
    expect(words('소아치과'), ['소아', '치과']);
    expect(words('교정치료'), ['교정', '치료']);
  });
}
