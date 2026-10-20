/// The time, as a port: domain and application code take a [Clock] instead
/// of calling `DateTime.now()`, so tests can fix and move time.
abstract class Clock {
  const Clock();

  /// The current moment in the device's local time.
  DateTime now();

  /// Today's local calendar day, at midnight. A study "day" (missions,
  /// streaks, daily limits) turns over at local midnight.
  DateTime today() {
    final n = now();
    return DateTime(n.year, n.month, n.day);
  }
}

/// The device clock.
class SystemClock extends Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}
