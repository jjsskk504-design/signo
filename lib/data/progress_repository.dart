import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/card_progress.dart';
import '../models/settings.dart';

/// Local persistence for learning progress and settings.
///
/// M1/M2 store JSON in SharedPreferences. M3 moves this to Drift (SQLite)
/// with a sync queue, keeping the same method surface.
class ProgressRepository {
  ProgressRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _progressKey = 'progress.v1';
  static const _studyDaysKey = 'studyDays.v1';
  static const _dailyKey = 'daily.v1';
  static const _settingsKey = 'settings.v1';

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
    for (final k in [_progressKey, _studyDaysKey, _dailyKey]) {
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
