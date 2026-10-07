import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart';
import 'package:sign_swipe/scan/sign_language.dart';

OcrLine line(String t, OcrScript s, [double top = .1, double left = .1]) => OcrLine(t, NRect(left, top, .3, .08), s);

void main() {
  group('script counts', () {
    test('tell the writing systems apart', () {
      final c = ScriptCounts.of('김밥 ラーメン 拉面 Phở 123');
      expect(c.hangul, 2);
      expect(c.kana, 4);
      expect(c.han, 2);
      expect(c.latin, 3); // P h ở
    });

    test('numbers and symbols are not letters', () {
      expect(ScriptCounts.of('541-1959 ₩3,000').letters, 0);
    });
  });

  group('language from script', () {
    test('Korean, Japanese, Chinese', () {
      expect(languageFromScript('나가는 곳'), 'ko');
      expect(languageFromScript('いらっしゃいませ'), 'ja');
      expect(languageFromScript('出口'), 'zh');
      expect(languageFromScript('出口', photoHasKana: true), 'ja');
      expect(languageFromScript('Hindi नमस्ते'), 'hi');
    });

    test('Latin text needs language ID', () {
      expect(languageFromScript('EXIT'), isNull);
      expect(languageFromScript('Phở bò'), isNull);
      expect(languageFromScript('123'), isNull);
    });

    test('Hangul wins on mixed Korean signs', () {
      expect(languageFromScript('약국 藥局'), 'ko');
      expect(languageFromScript('COEX 출구'), 'ko');
    });
  });

  test('identified tags are normalized', () {
    expect(normalizeIdentified('und'), isNull);
    expect(normalizeIdentified('zh-Latn'), isNull);
    expect(normalizeIdentified('zh-TW'), 'zh');
    expect(normalizeIdentified('vi'), 'vi');
    expect(targetLanguageFor('zh-Hans'), 'zh');
    expect(targetLanguageFor('ja'), 'ja');
  });

  group('merging recognizers', () {
    test('each line comes from the recognizer built for its script', () {
      final merged = mergeOcr([
        line('나가는 곳', OcrScript.korean, .1),
        line('Lh7I', OcrScript.japanese, .1), // Japanese model guessing at Hangul
        line('II口', OcrScript.korean, .3), // Korean model guessing at Chinese
        line('出口', OcrScript.chinese, .3),
        line('出口', OcrScript.japanese, .3),
        line('EXIT', OcrScript.korean, .5),
        line('EXIT', OcrScript.chinese, .5),
      ]);
      expect(merged.map((l) => (l.text, l.script)), [
        ('나가는 곳', OcrScript.korean),
        ('出口', OcrScript.chinese),
        ('EXIT', OcrScript.korean),
      ]);
    });

    test('kana lines come from the Japanese model', () {
      final merged = mergeOcr([
        line('ラーメン', OcrScript.japanese),
        line('一メン', OcrScript.chinese),
        line('2-メ기', OcrScript.korean),
      ]);
      expect(merged.single.text, 'ラーメン');
    });

    test('numbers are kept once, from the Korean pass', () {
      final merged = mergeOcr([
        line('541-1959', OcrScript.korean, .8),
        line('541-1959', OcrScript.japanese, .8),
      ]);
      expect(merged, hasLength(1));
      expect(merged.single.script, OcrScript.korean);
    });

    test('lines come out in reading order', () {
      final merged = mergeOcr([
        line('B', OcrScript.korean, .5, .1),
        line('나', OcrScript.korean, .1, .6),
        line('가', OcrScript.korean, .1, .1),
      ]);
      expect(merged.map((l) => l.text), ['가', '나', 'B']);
    });
  });
}
