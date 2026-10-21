import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/l10n/keep_words.dart';

/// Korean lines break only between words, as Korean is set (word-break:
/// keep-all): "좋아요" never ends a line as "좋" with "아요" below.
void main() {
  test('Hangul letters of one word are joined so a line cannot break inside it', () {
    final kept = keepWords('몇 개 더 배워도 좋아요.');
    expect(kept.replaceAll(wordJoiner, ''), '몇 개 더 배워도 좋아요.');
    expect(kept, contains('좋$wordJoiner아$wordJoiner요'));
    expect(kept.split(' ').length, 5, reason: 'the spaces still break');
  });

  test('other scripts are left as they are', () {
    expect(keepWords('Come back tomorrow.'), 'Come back tomorrow.');
    expect(keepWords('また明日。'), 'また明日。');
  });
}
