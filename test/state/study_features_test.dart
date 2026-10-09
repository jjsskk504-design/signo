import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/community/community_api.dart';
import 'package:sign_swipe/community/community_state.dart';
import 'package:sign_swipe/community/photo_privacy.dart';
import 'package:sign_swipe/domain/study_log.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/models/word_entry.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';
import 'package:sign_swipe/state/wordbook.dart';

Deck deck(String id, int n) => Deck(
      id: id,
      title: {'en': id},
      category: id,
      level: 1,
      icon: '',
      cards: [
        for (var i = 0; i < n; i++)
          SignCard(id: '$id$i', deckId: id, textKo: '가', romanization: 'ga', meaning: const {'en': 'x'}),
      ],
    );

WordEntry word(String id, {String text = '품절'}) =>
    WordEntry(id: id, text: text, meaning: 'Sold out', savedAt: DateTime(2026, 10, 7));

void main() {
  late SharedPreferences sp;
  late DateTime now;
  final containers = <ProviderContainer>[];

  /// A fresh app over the same storage, as after a restart or reload.
  Future<ProviderContainer> open({int cards = 30}) async {
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      clockProvider.overrideWithValue(() => now),
      decksProvider.overrideWith((ref) async => [deck('a', cards)]),
    ]);
    containers.add(c);
    await c.read(decksProvider.future);
    return c;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sp = await SharedPreferences.getInstance();
    now = DateTime(2026, 10, 7, 10);
  });
  tearDown(() {
    for (final c in containers) {
      c.dispose();
    }
    containers.clear();
  });

  group('study log rules', () {
    test('a word counts once a day; XP and the mission bonus follow', () {
      var log = const StudyLog();
      log = log.study('a', '2026-10-07').study('a', '2026-10-07').study('b', '2026-10-07');
      expect(log.countOn('2026-10-07'), 2);
      expect(log.totalXp, 2 * StudyLog.xpPerWord);
      for (var i = 0; i < 18; i++) {
        log = log.study('w$i', '2026-10-07');
      }
      expect(log.missionDoneOn('2026-10-07'), isTrue);
      expect(log.totalXp, 20 * StudyLog.xpPerWord + StudyLog.missionBonus);
      log = log.study('extra', '2026-10-07');
      expect(log.totalXp, 21 * StudyLog.xpPerWord + StudyLog.missionBonus, reason: 'the bonus is paid once');
      // The next day starts from zero; the same word counts again.
      expect(log.study('a', '2026-10-08').countOn('2026-10-08'), 1);
    });

    test('levels need 0, 100, 300, 600 … XP', () {
      expect(Level.of(0).number, 1);
      expect(Level.of(99).number, 1);
      expect(Level.of(100).number, 2);
      expect(Level.of(299).number, 2);
      expect(Level.of(300).number, 3);
      expect(Level.of(600).number, 4);
      expect(Level.of(150).progress, closeTo(.25, 1e-9));
    });

    test('badges are earned once, with the day', () {
      final log = const StudyLog().study('a', '2026-10-07').award(streak: 3, day: '2026-10-07');
      expect(log.badges, {'first-word': '2026-10-07', 'streak-3': '2026-10-07'});
      expect(log.award(streak: 3, day: '2026-10-08').badges['streak-3'], '2026-10-07');
    });

    test('the log survives a JSON round trip', () {
      final log = const StudyLog().study('a', '2026-10-07').study('b', '2026-10-08').award(streak: 1, day: '2026-10-08');
      final back = StudyLog.fromJson(log.toJson());
      expect(back.words, log.words);
      expect(back.xp, log.xp);
      expect(back.badges, log.badges);
      expect(back.everStudied, log.everStudied);
    });
  });

  group('daily mission in the app', () {
    test('session answers count unique words, undo takes them back, and a reload keeps them', () async {
      final c = await open();
      final s = c.read(sessionProvider.notifier);
      s.start();
      s.answer(known: true, flipped: false);
      s.answer(known: true, flipped: false);
      expect(c.read(progressProvider).log.countOn('2026-10-07'), 2);
      expect(c.read(progressProvider).log.totalXp, 20);
      s.undo();
      expect(c.read(progressProvider).log.countOn('2026-10-07'), 1);

      final again = await open();
      expect(again.read(progressProvider).log.countOn('2026-10-07'), 1);
      expect(again.read(progressProvider).log.totalXp, 10);
    });

    test('reaching 20 completes the mission once and celebrates once', () async {
      final c = await open();
      final p = c.read(progressProvider.notifier);
      for (var i = 0; i < 19; i++) {
        p.studyWord('w$i');
      }
      expect(c.read(celebrationProvider)?.missionDone, isNot(true));
      p.studyWord('w19');
      expect(c.read(celebrationProvider)!.missionDone, isTrue);
      expect(c.read(celebrationProvider)!.badges, contains('first-mission'));
      c.read(celebrationProvider.notifier).state = null;
      p.studyWord('w19');
      p.studyWord('w20');
      expect(c.read(celebrationProvider), isNull);
      expect(c.read(progressProvider).log.countOn('2026-10-07'), 21);
    });

    test('the mission resets at midnight and the streak follows real study days', () async {
      final c = await open();
      c.read(progressProvider.notifier).studyWord('a');
      now = DateTime(2026, 10, 8, 9);
      var stats = c.read(progressProvider);
      expect(stats.log.countOn('2026-10-08'), 0);
      expect(computeStreak(stats.studyDays, now), 1, reason: 'yesterday still counts until today ends');
      c.read(progressProvider.notifier).studyWord('a');
      stats = c.read(progressProvider);
      expect(stats.log.countOn('2026-10-08'), 1);
      expect(computeStreak(stats.studyDays, now), 2);
      // A missed day breaks it.
      now = DateTime(2026, 10, 10, 9);
      c.read(progressProvider.notifier).studyWord('b');
      expect(computeStreak(c.read(progressProvider).studyDays, now), 1);
    });
  });

  group('word book', () {
    test('saved words, reviews and removals survive a restart', () async {
      final c = await open();
      final wb = c.read(wordbookProvider.notifier);
      wb.save(word('photo:a'));
      wb.save(word('photo:b', text: '환불'));
      wb.save(word('photo:a'));
      wb.review('photo:a', knew: false);
      wb.review('photo:b', knew: true);
      expect(c.read(wordbookProvider).length, 2);

      final again = await open();
      final list = again.read(wordbookProvider);
      expect(list.map((e) => e.id), ['photo:b', 'photo:a']);
      expect(list.firstWhere((e) => e.id == 'photo:a').wrong, 1);
      expect(list.firstWhere((e) => e.id == 'photo:a').status, WordStatus.unknown);
      expect(list.firstWhere((e) => e.id == 'photo:b').status, WordStatus.learning);
      // Reviews count toward today's mission.
      expect(again.read(progressProvider).log.countOn('2026-10-07'), 2);

      again.read(wordbookProvider.notifier).remove('photo:a');
      expect((await open()).read(wordbookProvider).map((e) => e.id), ['photo:b']);
    });

    test('status moves from unknown to learning to learned; review order puts misses first', () {
      var e = word('x');
      expect(e.status, WordStatus.unknown);
      e = e.reviewed(knew: true, at: now);
      expect(e.status, WordStatus.learning);
      e = e.reviewed(knew: true, at: now).reviewed(knew: true, at: now);
      expect(e.status, WordStatus.learned);
      e = e.reviewed(knew: false, at: now);
      expect(e.status, WordStatus.unknown);

      final often = word('often').reviewed(knew: false, at: now).reviewed(knew: false, at: now);
      final once = word('once').reviewed(knew: false, at: now);
      final fresh = word('fresh');
      expect(reviewOrder([fresh, once, often]).map((w) => w.id), ['often', 'once', 'fresh']);
    });

    test('each account has its own word book and learning record', () async {
      final c = await open();
      c.read(wordbookProvider.notifier).save(word('guest-word'));
      c.read(progressProvider.notifier).studyWord('guest-study');

      c.read(accountProvider.notifier).signedIn(const Member(id: 1, name: 'alice', token: 't1'));
      expect(c.read(wordbookProvider), isEmpty);
      expect(c.read(progressProvider).log.totalXp, 0);
      c.read(wordbookProvider.notifier).save(word('alice-word'));
      c.read(progressProvider.notifier).studyWord('alice-study');

      c.read(accountProvider.notifier).signedIn(const Member(id: 2, name: 'bob', token: 't2'));
      expect(c.read(wordbookProvider), isEmpty);
      expect(c.read(progressProvider).log.totalXp, 0);

      c.read(accountProvider.notifier).signedIn(const Member(id: 1, name: 'alice', token: 't1'));
      expect(c.read(wordbookProvider).map((e) => e.id), ['alice-word']);
      expect(c.read(progressProvider).log.totalXp, 10);

      // Signed out again, this device's own data is back; it survives a restart.
      await c.read(accountProvider.notifier).signOut();
      expect(c.read(wordbookProvider).map((e) => e.id), ['guest-word']);
      final again = await open();
      expect(again.read(wordbookProvider).map((e) => e.id), ['guest-word']);
      expect(again.read(progressProvider).log.everStudied, {'guest-study'});
    });
  });

  test('photos lose their GPS position before upload', () {
    final im = img.Image(width: 64, height: 48);
    img.fill(im, color: img.ColorRgb8(200, 30, 30));
    im.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('N');
    im.exif.gpsIfd['GPSLatitude'] = img.IfdValueRational(37, 1);
    final withGps = Uint8List.fromList(img.encodeJpg(im));
    expect(hasLocation(withGps), isTrue);
    final clean = cleanPhoto(withGps);
    expect(hasLocation(clean), isFalse);
    expect(img.decodeJpg(clean)!.width, 64);
  });
}
