import 'dart:math';

/// Daily mission, experience, levels and badges (the game layer).
///
/// Rules:
/// * A word counts once per day, however often it is opened or answered:
///   [words] keeps the set of word ids studied on each day.
/// * Each word studied for the first time that day gives [xpPerWord] XP.
/// * Reaching the day's goal (the learner's own, [missionGoal] unless set)
///   completes the daily mission and gives [missionBonus] XP once that day.
/// * Days roll over by the local date, so the mission starts from zero
///   every day; the streak comes from the days actually studied.
class StudyLog {
  const StudyLog({this.words = const {}, this.xp = const {}, this.badges = const {}, this.everStudied = const {}, this.missions = const {}});

  static const missionGoal = 20;
  static const xpPerWord = 10;
  static const missionBonus = 50;

  /// Days (yyyy-mm-dd) → ids of the words studied that day.
  final Map<String, Set<String>> words;

  /// Days → experience earned that day.
  final Map<String, int> xp;

  /// StudyBadge id → day it was earned.
  final Map<String, String> badges;

  /// Every word id ever studied.
  final Set<String> everStudied;

  /// Days on which the mission was completed, with the goal of that day.
  final Set<String> missions;

  int countOn(String day) => words[day]?.length ?? 0;

  bool missionDoneOn(String day, [int goal = missionGoal]) => missions.contains(day) || countOn(day) >= goal;

  int get totalXp => xp.values.fold(0, (a, b) => a + b);

  /// Days the mission was completed (before goals could be set: days with
  /// [missionGoal] words).
  int get missionsDone => {...missions, for (final e in words.entries) if (e.value.length >= missionGoal) e.key}.length;

  /// Records that [wordId] was studied on [day], toward that day's [goal].
  /// Returns the same log when it was already studied that day (no double
  /// counting).
  StudyLog study(String wordId, String day, {int goal = missionGoal}) {
    final today = words[day] ?? const <String>{};
    if (today.contains(wordId)) return this;
    final count = today.length + 1;
    final done = count >= goal && !missionDoneOn(day, goal);
    final gained = xpPerWord + (done ? missionBonus : 0);
    return StudyLog(
      words: {...words, day: {...today, wordId}},
      xp: {...xp, day: (xp[day] ?? 0) + gained},
      badges: badges,
      everStudied: {...everStudied, wordId},
      missions: done ? {...missions, day} : missions,
    );
  }

  /// Adds the badges whose conditions are now met; [streak] is the current
  /// study streak in days.
  StudyLog award({required int streak, required String day}) {
    final earned = {for (final b in StudyBadge.all) if (!badges.containsKey(b.id) && b.earned(this, streak)) b.id: day};
    if (earned.isEmpty) return this;
    return StudyLog(words: words, xp: xp, badges: {...badges, ...earned}, everStudied: everStudied, missions: missions);
  }

  /// Keeps per-day word lists for the last [days] days (experience,
  /// badges and the all-time set are kept whole).
  StudyLog prune(DateTime now, {int days = 60}) {
    final cutoff = now.subtract(Duration(days: days));
    final keep = {
      for (final e in words.entries)
        if (!DateTime.parse(e.key).isBefore(DateTime(cutoff.year, cutoff.month, cutoff.day))) e.key: e.value,
    };
    if (keep.length == words.length) return this;
    return StudyLog(words: keep, xp: xp, badges: badges, everStudied: everStudied, missions: missions);
  }

  Map<String, dynamic> toJson() => {
        'words': {for (final e in words.entries) e.key: e.value.toList()},
        'xp': xp,
        'badges': badges,
        'ever': everStudied.toList(),
        if (missions.isNotEmpty) 'missions': missions.toList()..sort(),
      };

  factory StudyLog.fromJson(Map<String, dynamic> j) => StudyLog(
        words: {
          for (final e in (j['words'] as Map? ?? const {}).entries) e.key as String: {for (final w in e.value as List) w as String},
        },
        xp: {for (final e in (j['xp'] as Map? ?? const {}).entries) e.key as String: e.value as int},
        badges: {for (final e in (j['badges'] as Map? ?? const {}).entries) e.key as String: e.value as String},
        everStudied: {for (final w in j['ever'] as List? ?? const []) w as String},
        missions: {for (final d in j['missions'] as List? ?? const []) d as String},
      );
}

/// Level from total experience: level n needs 50·n·(n−1) XP (0, 100, 300,
/// 600, 1000 …), so each level takes a little longer than the last.
class Level {
  const Level(this.number, this.xpIntoLevel, this.xpForLevel);

  final int number;
  final int xpIntoLevel;
  final int xpForLevel;

  double get progress => xpForLevel == 0 ? 0 : xpIntoLevel / xpForLevel;

  static int startOf(int n) => 50 * n * (n - 1);

  factory Level.of(int xp) {
    var n = max(1, ((1 + sqrt(1 + 4 * xp / 50)) / 2).floor());
    while (startOf(n + 1) <= xp) {
      n++;
    }
    while (n > 1 && startOf(n) > xp) {
      n--;
    }
    return Level(n, xp - startOf(n), startOf(n + 1) - startOf(n));
  }
}

/// A badge and when it is earned. [title] and [hint] are l10n keys.
class StudyBadge {
  const StudyBadge(this.id, this.icon, this.title, this.hint, this.earned);

  final String id;
  final String icon;
  final String title;
  final String hint;
  final bool Function(StudyLog log, int streak) earned;

  static final all = <StudyBadge>[
    StudyBadge('first-word', '🌱', 'First word', 'Study your first sign.', (l, _) => l.everStudied.isNotEmpty),
    StudyBadge('first-mission', '🎯', 'Mission complete', "Finish a day's mission.", (l, _) => l.missionsDone >= 1),
    StudyBadge('streak-3', '🔥', '3-day streak', 'Study 3 days in a row.', (_, s) => s >= 3),
    StudyBadge('streak-7', '🏅', '7-day streak', 'Study 7 days in a row.', (_, s) => s >= 7),
    StudyBadge('streak-30', '🏆', '30-day streak', 'Study 30 days in a row.', (_, s) => s >= 30),
    StudyBadge('words-50', '📚', '50 signs', 'Study 50 different signs.', (l, _) => l.everStudied.length >= 50),
    StudyBadge('words-100', '🎓', '100 signs', 'Study 100 different signs.', (l, _) => l.everStudied.length >= 100),
    StudyBadge('missions-7', '⭐', '7 missions', 'Finish the daily mission on 7 days.', (l, _) => l.missionsDone >= 7),
    StudyBadge('level-5', '🚀', 'Level 5', 'Reach level 5.', (l, _) => Level.of(l.totalXp).number >= 5),
  ];
}
