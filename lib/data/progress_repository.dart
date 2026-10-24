import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/study_log.dart';
import '../domain/study_stats.dart';
import '../models/card_progress.dart';
import '../models/settings.dart';

/// Local persistence for learning progress and settings.
///
/// M1/M2 store JSON in SharedPreferences. M3 moves this to Drift (SQLite)
/// with a sync queue, keeping the same method surface.
///
/// Learning data belongs to [scope]: '' for this device without an
/// account (the original keys), or a community member, so each account
/// keeps its own progress, streak, experience and badges. Settings are
/// shared by the device.
class ProgressRepository {
  ProgressRepository(this._prefs, {this.scope = ''});

  final SharedPreferences _prefs;
  final String scope;

  String _k(String base) => scope.isEmpty ? base : '$base@$scope';

  String get _progressKey => _k('progress.v1');
  String get _studyDaysKey => _k('studyDays.v1');
  String get _dailyKey => _k('daily.v1');
  String get _logKey => _k('studyLog.v1');
  String get _sessionsKey => _k('studySessions.v1');
  static const _settingsKey = 'settings.v1';
  static const _levelsKey = 'signLevels.v1';

  /// How many session records are kept (the oldest go first).
  static const keptSessions = 1000;

  List<StudySessionRecord> loadSessions() {
    final raw = _prefs.getString(_sessionsKey);
    if (raw == null) return const [];
    try {
      return [for (final j in jsonDecode(raw) as List) StudySessionRecord.fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveSessions(List<StudySessionRecord> records) {
    final kept = records.length > keptSessions ? records.sublist(records.length - keptSessions) : records;
    return _prefs.setString(_sessionsKey, jsonEncode([for (final r in kept) r.toJson()]));
  }

  /// The levels the learner chose for signs (card id → 1–3), shared by the
  /// device like the signs themselves.
  Map<String, int> loadLevels() {
    final raw = _prefs.getString(_levelsKey);
    if (raw == null) return const {};
    try {
      return {for (final e in (jsonDecode(raw) as Map).entries) e.key as String: e.value as int};
    } catch (_) {
      return const {};
    }
  }

  Future<void> saveLevels(Map<String, int> levels) => _prefs.setString(_levelsKey, jsonEncode(levels));

  StudyLog loadLog() {
    final raw = _prefs.getString(_logKey);
    if (raw == null) return const StudyLog();
    try {
      return StudyLog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const StudyLog();
    }
  }

  Future<void> saveLog(StudyLog log) => _prefs.setString(_logKey, jsonEncode(log.toJson()));

  Map<String, CardProgress> loadProgress() {
    final raw = _prefs.getString(_progressKey);
    if (raw == null) return {};
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return map.map((k, v) => MapEntry(k, CardProgress.fromJson(v as Map<String, dynamic>)));
  }

  Future<void> saveProgress(Map<String, CardProgress> progress) =>
      _prefs.setString(_progressKey, jsonEncode(progress.map((k, v) => MapEntry(k, v.toJson()))));

  /// Days (yyyy-mm-dd, local time) on which at least one card was reviewed.
  Set<String> loadStudyDays() => (_prefs.getStringList(_studyDaysKey) ?? const []).toSet();

  Future<void> saveStudyDays(Set<String> days) =>
      _prefs.setStringList(_studyDaysKey, days.toList()..sort());

  /// Counters for [day]; zero when the stored counters belong to another day.
  DailyCounts loadDailyCounts(String day) {
    final raw = _prefs.getString(_dailyKey);
    if (raw == null) return DailyCounts(day);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    if (json['day'] != day) return DailyCounts(day);
    return DailyCounts(day, newCards: json['newCards'] as int? ?? 0, reviews: json['reviews'] as int? ?? 0);
  }

  Future<void> saveDailyCounts(DailyCounts c) => _prefs.setString(
        _dailyKey,
        jsonEncode({'day': c.day, 'newCards': c.newCards, 'reviews': c.reviews}),
      );

  /// Saved settings; on first run the app language follows the phone when
  /// it is one of the app languages.
  AppSettings loadSettings({String? systemLanguage}) {
    final raw = _prefs.getString(_settingsKey);
    if (raw == null) return AppSettings(uiLanguage: AppSettings.matchLanguage(systemLanguage));
    return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveSettings(AppSettings settings) =>
      _prefs.setString(_settingsKey, jsonEncode(settings.toJson()));

  Future<void> clearAll() async {
    for (final k in [_progressKey, _studyDaysKey, _dailyKey, _logKey, _sessionsKey]) {
      await _prefs.remove(k);
    }
  }
}

/// Per-day counters used for the daily new-card limit and home progress.
class DailyCounts {
  const DailyCounts(this.day, {this.newCards = 0, this.reviews = 0});

  final String day;
  final int newCards;
  final int reviews;

  DailyCounts copyWith({int? newCards, int? reviews}) =>
      DailyCounts(day, newCards: newCards ?? this.newCards, reviews: reviews ?? this.reviews);
}

String dayKey(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
