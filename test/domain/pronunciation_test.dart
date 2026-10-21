import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/domain/pronunciation.dart';

/// Standard pronunciation of sign words (표준 발음법), shown as [맏찝] for
/// 맛집 instead of the spelling split into syllables (QA H-2).
void main() {
  const p = Pronunciation();

  final cases = {
    // Tensing after ㄱ, ㄷ, ㅂ (제23항) and the seven final sounds (제8~11항)
    '맛집': '맏찝',
    '식당': '식땅',
    '떡볶이': '떡뽀끼',
    '학교': '학꾜',
    '입구': '입꾸',
    '꽃집': '꼳찝',
    '영업중': '영업쭝',
    '닭': '닥',
    '꽃': '꼳',
    // Linking a final consonant to a following vowel (제13~14항)
    '옷이': '오시',
    '값이': '갑씨',
    '편의점': '펴늬점',
    // Nasalizing (제18~19항)
    '국물': '궁물',
    '독립': '동닙',
    '종로': '종노',
    '입니다': '임니다',
    // Lateralizing (제20항)
    '신라': '실라',
    '설날': '설랄',
    // Aspirating and dropping ㅎ (제12항)
    '축하': '추카',
    '입학': '이팍',
    '못하다': '모타다',
    '많다': '만타',
    '놓는': '논는',
    '좋아요': '조아요',
    '않아': '아나',
    // Palatalizing (제17항)
    '같이': '가치',
    '닫힘': '다침',
    // Nothing to change
    '화장실': '화장실',
    '출구': '출구',
  };

  for (final e in cases.entries) {
    test('${e.key} → [${e.value}]', () => expect(p.of(e.key), e.value));
  }

  test('words of a phrase are pronounced one by one, spaces kept', () {
    expect(p.of('대사관 앞 환전'), '대사관 압 환전');
  });

  test('letters other than Hangul pass through', () {
    expect(p.of('2층 ATM'), '2층 ATM');
  });
}
