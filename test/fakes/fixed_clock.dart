import 'package:sign_swipe/core/clock.dart';

/// A [Clock] that stands still until a test moves it.
class FixedClock extends Clock {
  FixedClock(this._now);

  DateTime _now;

  @override
  DateTime now() => _now;

  /// Moves time forward; time never runs backwards.
  void advance(Duration by) {
    if (by.isNegative) throw ArgumentError.value(by, 'by', 'must not be negative');
    _now = _now.add(by);
  }

  /// Jumps to [moment], e.g. the next day of a scenario.
  void set(DateTime moment) => _now = moment;
}
