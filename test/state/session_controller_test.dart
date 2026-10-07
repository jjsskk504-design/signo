import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/data/progress_repository.dart';
import 'package:sign_swipe/models/card_progress.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';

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

void main() {
  late ProviderContainer c;
  late DateTime now;

  Future<void> setUpContainer({List<Deck>? decks, Map<String, Object> prefs = const {}}) async {
    SharedPreferences.setMockInitialValues(prefs);
    final sp = await SharedPreferences.getInstance();
    c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      clockProvider.overrideWithValue(() => now),
      decksProvider.overrideWith((ref) async => decks ?? [deck('a', 3)]),
    ]);
    await c.read(decksProvider.future);
  }

  setUp(() => now = DateTime(2026, 10, 7, 10));
  tearDown(() => c.dispose());

  SessionController ctrl() => c.read(sessionProvider.notifier);
  SessionState state() => c.read(sessionProvider)!;

  test('start builds a queue of new cards', () async {
    await setUpContainer();
    expect(ctrl().start(), isTrue);
    expect(state().queue.length, 3);
    expect(state().plannedCount, 3);
  });

  test('start returns false when nothing is due and no new cards remain', () async {
    await setUpContainer();
    c.read(settingsProvider.notifier).update((s) => s.copyWith(dailyNewLimit: 0));
    expect(ctrl().start(), isFalse);
    expect(c.read(sessionProvider), isNull);
  });

  test('a known swipe records progress and advances the queue', () async {
    await setUpContainer();
    ctrl().start();
    final first = state().current!;
    ctrl().answer(known: true, flipped: false);

    expect(state().queue.length, 2);
    expect(state().knownCount, 1);
    final p = c.read(progressProvider).of(first.id);
    expect(p.box, 3);
    expect(c.read(progressProvider).today.newCards, 1);
    expect(c.read(progressProvider).studyDays, {dayKey(now)});
  });

  test('an unknown card comes back once at the end of the session (FR-SWP-10)', () async {
    await setUpContainer();
    ctrl().start();
    final first = state().current!;

    ctrl().answer(known: false, flipped: true);
    expect(state().queue.last.id, first.id);
    expect(state().queue.length, 3);

    // Answer the two other cards, then miss the requeued card again.
    ctrl().answer(known: true, flipped: true);
    ctrl().answer(known: true, flipped: true);
    expect(state().current!.id, first.id);
    ctrl().answer(known: false, flipped: true);

    expect(state().isFinished, isTrue);
    // Score counts each card's first answer only.
    expect(state().knownCount, 2);
    expect(state().unknownCount, 1);
    expect(state().missedCards.single.id, first.id);
  });

  test('undo restores the card, progress, counters and requeue', () async {
    await setUpContainer();
    ctrl().start();
    final first = state().current!;

    ctrl().answer(known: false, flipped: true);
    final undone = ctrl().undo();

    expect(undone!.card.id, first.id);
    expect(state().current!.id, first.id);
    expect(state().queue.length, 3);
    expect(state().results, isEmpty);
    expect(state().requeuedIds, isEmpty);
    expect(c.read(progressProvider).of(first.id).isNew, isTrue);
    expect(c.read(progressProvider).today.reviews, 0);
    expect(c.read(progressProvider).studyDays, isEmpty);
    expect(state().canUndo, isFalse);
  });

  test('undo history is capped at five swipes (FR-SWP-07)', () async {
    await setUpContainer(decks: [deck('a', 8)]);
    ctrl().start();
    for (var i = 0; i < 7; i++) {
      ctrl().answer(known: true, flipped: true);
    }
    var undos = 0;
    while (ctrl().undo() != null) {
      undos++;
    }
    expect(undos, SessionController.maxUndo);
    expect(state().results.length, 2);
  });

  test('daily new limit carries across sessions and resets the next day', () async {
    await setUpContainer(decks: [deck('a', 10)]);
    c.read(settingsProvider.notifier).update((s) => s.copyWith(dailyNewLimit: 4, sessionSize: 3));

    ctrl().start();
    expect(state().queue.length, 3);
    for (var i = 0; i < 3; i++) {
      ctrl().answer(known: true, flipped: false);
    }
    ctrl().start();
    expect(state().queue.length, 1, reason: 'only 1 of 4 new cards left today');

    now = now.add(const Duration(days: 1));
    ctrl().start();
    expect(state().queue.length, 3);
  });

  test('cards answered unknown are due again after ten minutes', () async {
    await setUpContainer(decks: [deck('a', 1)]);
    ctrl().start();
    ctrl().answer(known: false, flipped: true);
    ctrl().answer(known: false, flipped: true);
    expect(ctrl().start(), isFalse, reason: 'not due yet, no new cards');

    now = now.add(const Duration(minutes: 10));
    expect(ctrl().start(), isTrue);
    expect(state().current!.id, 'a0');
  });

  test('progress persists to SharedPreferences', () async {
    await setUpContainer();
    ctrl().start();
    ctrl().answer(known: true, flipped: true);
    await Future<void>.delayed(Duration.zero);

    final sp = await SharedPreferences.getInstance();
    final restored = ProgressRepository(sp).loadProgress();
    expect(restored.values.single.box, 1);
    expect(restored.values.single.state, CardState.learning);
  });

  test('startExtra ignores the daily new limit', () async {
    await setUpContainer();
    c.read(settingsProvider.notifier).update((s) => s.copyWith(dailyNewLimit: 0));
    expect(ctrl().start(), isFalse);
    expect(ctrl().startExtra(), isTrue);
    expect(state().queue.length, 3);
  });

  group('computeStreak', () {
    final today = DateTime(2026, 10, 7, 20);
    String d(int daysAgo) => dayKey(DateTime(2026, 10, 7 - daysAgo));

    test('counts consecutive days ending today', () {
      expect(computeStreak({d(0), d(1), d(2), d(4)}, today), 3);
    });

    test('is still alive if the last study day was yesterday', () {
      expect(computeStreak({d(1), d(2)}, today), 2);
    });

    test('is zero after a missed day', () {
      expect(computeStreak({d(2), d(3)}, today), 0);
      expect(computeStreak({}, today), 0);
    });

    test('crosses month boundaries', () {
      final oct1 = DateTime(2026, 10, 1, 9);
      expect(computeStreak({'2026-10-01', '2026-09-30', '2026-09-29'}, oct1), 3);
    });
  });
}
