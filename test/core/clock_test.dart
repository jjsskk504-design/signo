import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/core/clock.dart';

import '../fakes/fixed_clock.dart';

void main() {
  group('Clock.today', () {
    test('is the local calendar day, with no time of day', () {
      final clock = FixedClock(DateTime(2026, 10, 20, 23, 59, 30));
      expect(clock.today(), DateTime(2026, 10, 20));
    });

    test('turns over at local midnight', () {
      final clock = FixedClock(DateTime(2026, 10, 20, 23, 59));
      clock.advance(const Duration(minutes: 2));
      expect(clock.today(), DateTime(2026, 10, 21));
    });

    test('crosses month and year ends', () {
      expect(FixedClock(DateTime(2026, 12, 31, 12)).today(), DateTime(2026, 12, 31));
      final clock = FixedClock(DateTime(2026, 12, 31, 23, 30))..advance(const Duration(hours: 1));
      expect(clock.today(), DateTime(2027, 1, 1));
    });
  });

  group('SystemClock', () {
    test('reads the device time', () {
      final before = DateTime.now();
      final now = const SystemClock().now();
      expect(now.isBefore(before), isFalse);
      expect(now.difference(before), lessThan(const Duration(seconds: 5)));
    });
  });

  group('FixedClock', () {
    test('stays put until advanced', () {
      final clock = FixedClock(DateTime(2026, 10, 20, 9));
      expect(clock.now(), clock.now());
      clock.advance(const Duration(minutes: 10));
      expect(clock.now(), DateTime(2026, 10, 20, 9, 10));
    });

    test('can be set to any moment', () {
      final clock = FixedClock(DateTime(2026, 10, 20))..set(DateTime(2027, 1, 1, 8));
      expect(clock.now(), DateTime(2027, 1, 1, 8));
    });

    test('refuses to run backwards', () {
      final clock = FixedClock(DateTime(2026, 10, 20));
      expect(() => clock.advance(const Duration(seconds: -1)), throwsArgumentError);
    });
  });
}
