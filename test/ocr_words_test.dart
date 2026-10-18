import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/ocr_words.dart';
import 'package:sign_swipe/scan/quality/frame_analyzer.dart' show NRect;

void main() {
  // Words as the browser's text reader returned them for real sign photos.
  String line(List<(String, double)> words) =>
      joinWords([for (final (t, c) in words) if (keepWord(cleanWord(t), c)) cleanWord(t)]);

  test('junk strokes are dropped and the sign name stays', () {
    expect(line([('---', 43), ('--', 51), ('et', 0), ('————', 0)]), '');
    expect(keepLine(''), isFalse);
    expect(line([('원', 97), ('편의점', 97)]), '원 편의점');
    expect(line([('5712', 0), ('출', 93), ('입', 93), ('금지', 97)]), '출입 금지');
  });

  test('single Korean syllables run together, words keep their spaces', () {
    expect(
      line([('마', 93), ('스', 93), ('크', 93), ('판매', 92), ('요일별', 93), ('5', 93), ('부', 93), ('제', 93), ('안내', 97)]),
      '마스크 판매 요일별 5 부제 안내',
    );
    expect(line([('KF', 96), ('80', 96), ('마스크', 96)]), 'KF 80 마스크');
    expect(line([('지참!)', 97)]), '지참');
  });

  test('of two passes over a line, the surer Korean reading wins', () {
    const box = NRect(.1, .4, .5, .1);
    final merged = mergePasses([
      const ReadLine('초그', box, 70), // colour pass
      const ReadLine('출입금지', NRect(.1, .41, .52, .1), 95), // grey pass
      const ReadLine('허가자', NRect(.1, .25, .2, .1), 90),
      const ReadLine('OPEN', NRect(.6, .7, .3, .1), 90),
    ]);
    expect([for (final l in merged) l.text], ['허가자', '출입금지', 'OPEN']);
  });

  test('a line needs Korean or a real Latin word', () {
    expect(keepLine('24 7'), isFalse);
    expect(keepLine('OPEN'), isTrue);
    expect(keepLine('편의점'), isTrue);
    expect(keepWord('Al', 72), isFalse);
    expect(keepWord('고', 34), isFalse);
  });
}
