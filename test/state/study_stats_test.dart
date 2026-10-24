import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/data/my_signs_repository.dart';
import 'package:sign_swipe/domain/study_log.dart';
import 'package:sign_swipe/domain/study_stats.dart';
import 'package:sign_swipe/models/card_progress.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/settings.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/ui/widgets/difficulty_library.dart';

SignCard card(String id, {int level = 1, String deckId = 'a', String text = '가'}) =>
    SignCard(id: id, deckId: deckId, textKo: text, romanization: 'ga', meaning: const {'en': 'x'}, level: level);

Deck deckOf(List<SignCard> cards) => Deck(id: 'a', title: const {'en': 'a'}, category: 'a', level: 1, icon: '', cards: cards);

void main() {
  late DateTime now;
  late SharedPreferences sp;
  final containers = <ProviderContainer>[];

  /// A fresh app over the same stored values, as after a restart.
  Future<ProviderContainer> app({List<SignCard>? cards, Map<String, Object>? prefs}) async {
    if (prefs != null) {
      SharedPreferences.setMockInitialValues(prefs);
      sp = await SharedPreferences.getInstance();
    }
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      clockProvider.overrideWithValue(() => now),
      decksProvider.overrideWith((ref) async => [deckOf(cards ?? [card('a0'), card('a1'), card('a2', level: 2), card('a3', level: 3)])]),
    ]);
    containers.add(c);
    await c.read(decksProvider.future);
    return c;
  }

  setUp(() => now = DateTime(2026, 10, 24, 9));
  tearDown(() {
    for (final c in containers) {
      c.dispose();
    }
    containers.clear();
  });

  group('the study clock', () {
    test('counts the time studied, not the time in the background', () async {
      final c = await app(prefs: {});
      final s = c.read(sessionProvider.notifier);
      expect(s.start(goal: const Duration(minutes: 5)), isTrue);
      now = now.add(const Duration(minutes: 2));
      expect(c.read(sessionProvider)!.elapsed(now), const Duration(minutes: 2));
      expect(c.read(sessionProvider)!.remaining(now), const Duration(minutes: 3));

      s.pause();
      now = now.add(const Duration(minutes: 30)); // the phone in a pocket
      s.resume();
      now = now.add(const Duration(seconds: 90));
      final state = c.read(sessionProvider)!;
      expect(state.elapsed(now), const Duration(minutes: 3, seconds: 30));
      expect(state.reachedGoal(now), isFalse);
      now = now.add(const Duration(minutes: 2));
      expect(c.read(sessionProvider)!.reachedGoal(now), isTrue);
      expect(c.read(sessionProvider)!.remaining(now), Duration.zero);
    });

    test('reaching the goal time ends nothing: the session goes on and keeps its answers', () async {
      final c = await app(prefs: {});
      final s = c.read(sessionProvider.notifier)..start(goal: const Duration(minutes: 1));
      s.answer(known: true, flipped: false);
      now = now.add(const Duration(minutes: 3));
      expect(c.read(sessionProvider)!.reachedGoal(now), isTrue);
      expect(c.read(sessionProvider)!.isFinished, isFalse);
      s.answer(known: false, flipped: true);
      expect(c.read(sessionProvider)!.checkedCount, 2);
      expect(c.read(sessionRecordsProvider), isEmpty, reason: 'saved when it ends, not at the goal');
    });

    test('ending early shows the result with every answer and saves the measured session', () async {
      final c = await app(prefs: {});
      final s = c.read(sessionProvider.notifier)..start(goal: const Duration(minutes: 5));
      now = now.add(const Duration(seconds: 40));
      s.answer(known: true, flipped: false);
      now = now.add(const Duration(seconds: 50));
      s.answer(known: false, flipped: true);
      now = now.add(const Duration(seconds: 2));
      s.stop();
      final state = c.read(sessionProvider)!;
      expect(state.isFinished, isTrue);
      expect(state.knownCount, 1);
      expect(state.unknownCount, 1);
      // The clock stopped at the end.
      now = now.add(const Duration(minutes: 10));
      expect(c.read(sessionProvider)!.elapsed(now), const Duration(seconds: 92));

      final r = c.read(sessionRecordsProvider).single;
      expect(r.goalSeconds, 300);
      expect(r.activeMs, 92000);
      expect((r.checked, r.known, r.toStudy), (2, 1, 1));
      expect(r.secondsPerSign, 46);
      expect(r.reachedGoal, isFalse);
      expect(r.total, 4);
      expect(r.understood, 1, reason: 'one sign marked known so far');
    });

    test('the session record and the answers survive a restart', () async {
      final c = await app(prefs: {});
      final s = c.read(sessionProvider.notifier)..start();
      now = now.add(const Duration(seconds: 30));
      s.answer(known: true, flipped: false);
      s.answer(known: false, flipped: false);
      s.leave(); // closed half way
      c.dispose();
      containers.remove(c);

      final again = await app();
      final records = again.read(sessionRecordsProvider);
      expect(records, hasLength(1));
      expect(records.single.activeMs, 30000);
      expect(records.single.goalSeconds, isNull);
      final p = again.read(progressProvider);
      expect(p.of('a0').lastKnown, isTrue);
      expect(p.of('a1').lastKnown, isFalse);
      expect(markedToStudy(p.of('a1')), isTrue, reason: 'on the review list');
    });
  });

  group('older data', () {
    test('progress saved before answers were kept still loads, and reads by its box', () {
      final old = CardProgress.fromJson(jsonDecode('{"cardId":"x","box":4,"state":"review","reviewCount":3}') as Map<String, dynamic>);
      expect(old.lastKnown, isNull);
      expect(markedKnown(old), isTrue);
      final learning = CardProgress.fromJson(jsonDecode('{"cardId":"y","box":1,"state":"learning","reviewCount":1}') as Map<String, dynamic>);
      expect(markedToStudy(learning), isTrue);
    });

    test('settings saved before goal times load with none, and the session size as the daily goal', () {
      final s = AppSettings.fromJson(jsonDecode('{"sessionSize":20,"dailyNewLimit":20,"onboarded":true}') as Map<String, dynamic>);
      expect(s.goalMinutes, 0);
      expect(s.sessionSize, 20);
      expect(AppSettings.fromJson({'sessionSize': 16}).sessionSize, 16, reason: 'a goal of the learner\'s own');
    });

    test('a study log without goals keeps its missions', () {
      final log = StudyLog.fromJson({
        'words': {
          '2026-10-01': [for (var i = 0; i < 20; i++) 'w$i'],
        },
      });
      expect(log.missionsDone, 1);
    });
  });

  test('the daily goal is the learner\'s: the mission and its bonus come at that many signs, once', () {
    var log = const StudyLog();
    for (var i = 0; i < 16; i++) {
      log = log.study('w$i', '2026-10-24', goal: 16);
    }
    expect(log.missionDoneOn('2026-10-24', 16), isTrue);
    expect(log.xp['2026-10-24'], 16 * StudyLog.xpPerWord + StudyLog.missionBonus);
    log = log.study('w99', '2026-10-24', goal: 16);
    expect(log.xp['2026-10-24'], 17 * StudyLog.xpPerWord + StudyLog.missionBonus, reason: 'the bonus once a day');
    expect(log.missionsDone, 1);
  });

  group('difficulty', () {
    test('each difficulty counts its signs and those marked known, from the real answers', () async {
      final c = await app(prefs: {});
      c.read(sessionProvider.notifier).startWith([card('a0'), card('a1'), card('a2', level: 2)]);
      final s = c.read(sessionProvider.notifier);
      s.answer(known: true, flipped: false); // a0
      s.answer(known: false, flipped: false); // a1
      s.answer(known: true, flipped: false); // a2
      final stats = {for (final d in c.read(difficultyStatsProvider)) d.difficulty: d};
      expect(stats[SignDifficulty.easy]!.cards, hasLength(2));
      expect(stats[SignDifficulty.easy]!.understood, 1);
      expect(stats[SignDifficulty.easy]!.share, .5);
      expect(stats[SignDifficulty.medium]!.understood, 1);
      expect(stats[SignDifficulty.hard]!.cards, hasLength(1));
      expect(stats[SignDifficulty.hard]!.understood, 0);
    });

    test('the learner can move a sign to another difficulty, and it stays there', () async {
      final c = await app(prefs: {});
      c.read(signLevelsProvider.notifier).set('a0', 3);
      expect(c.read(cardLevelsProvider)['a0'], 3);
      c.dispose();
      containers.remove(c);
      final again = await app();
      final hard = again.read(difficultyStatsProvider).firstWhere((d) => d.difficulty == SignDifficulty.hard);
      expect(hard.cards.map((c) => c.id), containsAll(['a0', 'a3']));
    });

    test("a photographed sign goes by its text's length until set by hand", () {
      expect(levelOf(card('m', text: '출구'), const {}, photographed: true), 1);
      expect(levelOf(card('m', text: '주문은 키오스크로'), const {}, photographed: true), 2);
      expect(levelOf(card('m', text: '이곳은 금연구역입니다 흡연 시 과태료가 부과됩니다'), const {}, photographed: true), 3);
      expect(levelOf(card('m', text: '출구'), const {'m': 2}, photographed: true), 2);
    });
  });

  test("today's plan puts the newest photographed signs before the other new ones", () async {
    final mine = MySign(card: card('my1', deckId: MySignsRepository.deckId), created: now);
    final c = await app(prefs: {
      'mySigns.v1': jsonEncode([mine.toJson()]),
    });
    expect(c.read(sessionProvider.notifier).start(), isTrue);
    expect(c.read(sessionProvider)!.queue.first.id, 'my1');
  });

  test('study by day adds up the sessions of each day', () {
    final records = [
      StudySessionRecord(start: DateTime(2026, 10, 23, 8), activeMs: 60000, checked: 4, known: 3, toStudy: 1, understood: 3, total: 10),
      StudySessionRecord(start: DateTime(2026, 10, 24, 8), activeMs: 120000, checked: 6, known: 6, toStudy: 0, understood: 5, total: 10),
      StudySessionRecord(start: DateTime(2026, 10, 24, 20), activeMs: 60000, checked: 4, known: 2, toStudy: 2, understood: 6, total: 10),
    ];
    final days = studyByDay(records, now);
    expect(days, hasLength(7));
    expect(days.first.day, DateTime(2026, 10, 18));
    expect(days[5].ms, 60000);
    expect(days.last.ms, 180000);
    expect(days.last.checked, 10);
    expect(days.last.secondsPerSign, 18);
    expect(days.last.understoodShare, .6, reason: "after the day's last session");
    expect(days.first.understoodShare, isNull, reason: 'no study, nothing made up');
  });
}
