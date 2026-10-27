import '../models/card_progress.dart';
import '../models/sign_card.dart';

/// How hard a sign is to read on its photo, from its card's level (1–3,
/// set by tool/photo_levels.mjs): easy — big, clear letters on a simple
/// sign; medium — several words or a busy sign; hard — small, crowded or
/// partly hidden letters.
enum SignDifficulty {
  easy(1),
  medium(2),
  hard(3);

  const SignDifficulty(this.level);

  final int level;

  static SignDifficulty ofLevel(int level) => level <= 1 ? easy : (level == 2 ? medium : hard);
}

/// [card]'s level as the learner sees it: their own choice when they made
/// one ([overrides], card id → level), else the card's. A photographed sign
/// (whose level was never set by hand) goes by the length of its text.
int levelOf(SignCard card, Map<String, int> overrides, {bool photographed = false}) {
  final own = overrides[card.id];
  if (own != null) return own.clamp(1, 3);
  if (!photographed) return card.level.clamp(1, 3);
  final letters = card.textKo.replaceAll(RegExp(r'\s'), '').length;
  return letters <= 4 ? 1 : (letters <= 10 ? 2 : 3);
}

/// Whether the learner's last answer for this sign was "아는 간판". Before
/// answers were kept, a sign studied up to the review boxes counts as known.
bool markedKnown(CardProgress p) => p.lastKnown ?? (!p.isNew && p.box >= 3);

/// Whether the sign waits to be studied again: last marked "학습할 간판".
bool markedToStudy(CardProgress p) => p.lastKnown == false || (p.lastKnown == null && !p.isNew && p.box < 3);

/// One study session as it was measured: when it started, the goal time
/// the learner chose, the time actually spent studying (the app in front),
/// and the answers. [understood] and [total] are the signs marked known
/// overall right after the session, to follow progress over time.
class StudySessionRecord {
  const StudySessionRecord({
    required this.start,
    required this.activeMs,
    required this.checked,
    required this.known,
    required this.toStudy,
    this.goalSeconds,
    this.understood = 0,
    this.total = 0,
  });

  final DateTime start;

  /// The goal time in seconds; null when none was set.
  final int? goalSeconds;

  /// Time spent studying, in milliseconds.
  final int activeMs;

  /// Signs answered (each once).
  final int checked;
  final int known;
  final int toStudy;
  final int understood;
  final int total;

  Duration get active => Duration(milliseconds: activeMs);

  /// Reached the goal time (false without one).
  bool get reachedGoal => goalSeconds != null && activeMs >= goalSeconds! * 1000;

  /// Seconds per sign, or null before any answer.
  double? get secondsPerSign => checked == 0 ? null : activeMs / 1000 / checked;

  Map<String, dynamic> toJson() => {
        'start': start.toIso8601String(),
        if (goalSeconds != null) 'goal': goalSeconds,
        'ms': activeMs,
        'checked': checked,
        'known': known,
        'toStudy': toStudy,
        'understood': understood,
        'total': total,
      };

  factory StudySessionRecord.fromJson(Map<String, dynamic> j) => StudySessionRecord(
        start: DateTime.parse(j['start'] as String),
        goalSeconds: j['goal'] as int?,
        activeMs: j['ms'] as int? ?? 0,
        checked: j['checked'] as int? ?? 0,
        known: j['known'] as int? ?? 0,
        toStudy: j['toStudy'] as int? ?? 0,
        understood: j['understood'] as int? ?? 0,
        total: j['total'] as int? ?? 0,
      );
}

/// One day's study from the session records.
class DayStudy {
  const DayStudy(this.day, {this.ms = 0, this.checked = 0, this.understoodShare});

  final DateTime day;
  final int ms;
  final int checked;

  /// Share of signs marked known after the day's last session; null on a
  /// day without one.
  final double? understoodShare;

  double? get secondsPerSign => checked == 0 ? null : ms / 1000 / checked;
}

/// The last [days] days (oldest first, today last) from [records].
List<DayStudy> studyByDay(List<StudySessionRecord> records, DateTime now, {int days = 7}) {
  final today = DateTime(now.year, now.month, now.day);
  return [
    for (var i = days - 1; i >= 0; i--)
      () {
        final day = DateTime(today.year, today.month, today.day - i);
        final on = [
          for (final r in records)
            if (r.start.year == day.year && r.start.month == day.month && r.start.day == day.day) r
        ];
        if (on.isEmpty) return DayStudy(day);
        on.sort((a, b) => a.start.compareTo(b.start));
        final last = on.last;
        return DayStudy(
          day,
          ms: on.fold(0, (n, r) => n + r.activeMs),
          checked: on.fold(0, (n, r) => n + r.checked),
          understoodShare: last.total == 0 ? null : last.understood / last.total,
        );
      }(),
  ];
}
