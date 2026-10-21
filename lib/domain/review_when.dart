/// When a review comes, as the result screen says it: now, in minutes or
/// hours later today, or in calendar days (tomorrow is 1).
class ReviewWhen {
  const ReviewWhen.now() : unit = ReviewUnit.now, n = 0;
  const ReviewWhen.minutes(this.n) : unit = ReviewUnit.minutes;
  const ReviewWhen.hours(this.n) : unit = ReviewUnit.hours;
  const ReviewWhen.days(this.n) : unit = ReviewUnit.days;

  final ReviewUnit unit;
  final int n;

  @override
  bool operator ==(Object other) => other is ReviewWhen && other.unit == unit && other.n == n;

  @override
  int get hashCode => Object.hash(unit, n);

  @override
  String toString() => 'ReviewWhen.${unit.name}($n)';
}

enum ReviewUnit { now, minutes, hours, days }

/// [due] seen from [now]. Another day counts calendar days, so a review
/// three days from now never shows as two because it is a few seconds
/// short of 72 hours.
ReviewWhen reviewWhen(DateTime due, DateTime now) {
  final days = DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days >= 1) return ReviewWhen.days(days);
  final d = due.difference(now);
  if (d.inMinutes < 1) return const ReviewWhen.now();
  if (d.inMinutes < 60) return ReviewWhen.minutes(d.inMinutes);
  return ReviewWhen.hours(d.inHours);
}
