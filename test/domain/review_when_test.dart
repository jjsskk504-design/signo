import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/domain/review_when.dart';

/// "Next review in …" counts calendar days, so a review three days from
/// now never shows as two (QA L-1: due 10-24 05:49:16, now 10-21 05:49:50).
void main() {
  final now = DateTime(2026, 10, 21, 5, 49, 50);

  test('three calendar days away is 3 days, even a few seconds short', () {
    expect(reviewWhen(DateTime(2026, 10, 24, 5, 49, 16), now), const ReviewWhen.days(3));
  });

  test('the next calendar day is tomorrow, even less than 24 hours away', () {
    expect(reviewWhen(DateTime(2026, 10, 22, 1, 0), now), const ReviewWhen.days(1));
  });

  test('later today counts hours and minutes', () {
    expect(reviewWhen(now.add(const Duration(minutes: 9, seconds: 30)), now), const ReviewWhen.minutes(9));
    expect(reviewWhen(now.add(const Duration(hours: 5)), now), const ReviewWhen.hours(5));
    expect(reviewWhen(now.add(const Duration(seconds: 20)), now), const ReviewWhen.now());
    expect(reviewWhen(now.subtract(const Duration(hours: 1)), now), const ReviewWhen.now());
  });
}
