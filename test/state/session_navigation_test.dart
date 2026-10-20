import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_swipe/models/deck.dart';
import 'package:sign_swipe/models/sign_card.dart';
import 'package:sign_swipe/state/providers.dart';
import 'package:sign_swipe/state/session_controller.dart';

/// Moving through a session (a right swipe or Know it goes on, a left swipe
/// or 다시 보기 goes back) is kept apart from what has been memorized: the
/// position moves freely, the memorized set only grows, once per card.
void main() {
  late ProviderContainer c;
  final cards = [
    for (var i = 1; i <= 16; i++) SignCard(id: 'c$i', deckId: 'd', textKo: '가', romanization: 'ga', meaning: const {'en': 'x'}),
  ];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      clockProvider.overrideWithValue(() => DateTime(2026, 10, 20, 10)),
      decksProvider.overrideWith((ref) async => [Deck(id: 'd', title: const {'en': 'd'}, category: 'd', level: 1, icon: '', cards: cards)]),
    ]);
    await c.read(decksProvider.future);
    c.read(sessionProvider.notifier).startWith(cards);
  });
  tearDown(() => c.dispose());

  SessionController ctrl() => c.read(sessionProvider.notifier);
  SessionState s() => c.read(sessionProvider)!;
  void memorize() => ctrl().answer(known: true, flipped: false);
  String at() => s().current!.id;
  int reviews() => c.read(progressProvider).today.reviews;

  test('1. memorizing 3 of 16 shows 3/16 and 18.75%', () {
    memorize();
    memorize();
    memorize();
    expect(s().memorizedCount, 3);
    expect(s().total, 16);
    expect(s().progress, closeTo(0.1875, 1e-9));
    expect(at(), 'c4');
  });

  test('2. going back keeps 3/16 and the study record', () {
    memorize();
    memorize();
    memorize();
    final recorded = reviews();
    expect(ctrl().goBack()!.id, 'c3');
    expect(at(), 'c3');
    expect(s().memorizedCount, 3);
    expect(s().progress, closeTo(0.1875, 1e-9));
    expect(reviews(), recorded, reason: 'going back must not take the answer back');
    expect(c.read(progressProvider).of('c3').isNew, isFalse);
  });

  test('1 → right → 2 → left → 1 → right → 2 → right → 3', () {
    expect(at(), 'c1');
    memorize();
    expect(at(), 'c2');
    ctrl().goBack();
    expect(at(), 'c1');
    memorize();
    expect(at(), 'c2', reason: 'the same next card, not a skip or a repeat of 1');
    memorize();
    expect(at(), 'c3');
    expect(s().memorizedCount, 2);
  });

  test('the cards 1–5: back to 2 to look again, then on to 3, the next card not memorized', () {
    memorize(); // 1
    expect(at(), 'c2');
    memorize(); // 2
    expect(at(), 'c3');
    expect(ctrl().goBack()!.id, 'c2');
    expect(at(), 'c2');
    expect(s().memorizedCount, 2);
    memorize(); // 2 again: not shown again, on to 3
    expect(at(), 'c3');
    expect(s().memorizedCount, 2);
    memorize(); // 3
    expect(at(), 'c4');
    expect(s().memorizedCount, 3);
  });

  test('3 and 4. moving on from a memorized card skips every memorized card after it', () {
    memorize();
    memorize();
    memorize();
    final recorded = reviews();
    ctrl().goBack();
    ctrl().goBack();
    expect(at(), 'c2');
    memorize(); // c2 again: 3 is memorized too, so straight on to 4
    expect(at(), 'c4');
    expect(s().memorizedCount, 3);
    expect(reviews(), recorded, reason: 'a card already memorized is not recorded again');
    expect(s().results.where((r) => r.card.id == 'c2'), hasLength(1));
  });

  test('5. the fourth card memorized for the first time makes 4/16', () {
    memorize();
    memorize();
    memorize();
    ctrl().goBack();
    memorize(); // c3 again: on to c4
    expect(at(), 'c4');
    expect(s().memorizedCount, 3);
    memorize();
    expect(s().memorizedCount, 4);
    expect(s().progress, 0.25);
  });

  test('6. the progress only changes when the memorized count does', () {
    memorize();
    final p = s().progress;
    ctrl().goBack();
    expect(s().progress, p);
    memorize(); // the same card again
    expect(s().progress, p);
    memorize();
    expect(s().progress, 2 / 16);
  });

  test('7. at the last card the counter and moves still work; moving past it ends', () {
    for (var i = 0; i < 15; i++) {
      memorize();
    }
    expect(at(), 'c16');
    expect(s().memorizedCount, 15);
    expect(ctrl().goBack()!.id, 'c15');
    memorize();
    expect(at(), 'c16');
    expect(s().memorizedCount, 15);
    memorize();
    expect(s().memorizedCount, 16);
    expect(s().progress, 1.0);
    expect(s().isFinished, isTrue);
    expect(s().knownCount, 16);
  });

  test('on the first card there is nothing to go back to', () {
    expect(ctrl().goBack(), isNull);
    expect(at(), 'c1');
    expect(s().canGoBack, isFalse);
  });

  test('going back marks the card as looked at again, once per card', () {
    memorize();
    memorize();
    ctrl().goBack();
    ctrl().goBack();
    expect(s().reviewIds, {'c1', 'c2'});
    memorize();
    ctrl().goBack();
    expect(s().reviewIds, {'c1', 'c2'});
  });

  test('the cards waiting under the top one are the ones still to memorize', () {
    memorize();
    memorize();
    memorize();
    ctrl().goBack();
    ctrl().goBack();
    expect(s().queue.map((c) => c.id).take(3), ['c2', 'c4', 'c5']);
  });

  test('back to the very first card, then on: past every memorized card', () {
    memorize();
    memorize();
    memorize();
    ctrl().goBack();
    ctrl().goBack();
    ctrl().goBack();
    expect(at(), 'c1');
    memorize();
    expect(at(), 'c4');
    expect(s().memorizedCount, 3);
  });

  test('the card under the top one when going back is the one before', () {
    expect(s().previous, isNull);
    memorize();
    memorize();
    expect(s().previous!.id, 'c2');
    ctrl().goBack();
    expect(s().previous!.id, 'c1');
  });

  test('a missed card memorized later is not shown again at the end', () {
    final few = cards.take(3).toList();
    ctrl().startWith(few);
    ctrl().answer(known: false, flipped: true); // c1 missed: it comes back at the end
    expect(s().cards.map((c) => c.id), ['c1', 'c2', 'c3', 'c1']);
    ctrl().goBack();
    memorize(); // c1 learned after all
    memorize(); // c2
    memorize(); // c3
    expect(s().isFinished, isTrue, reason: 'the extra c1 at the end is skipped once c1 is memorized');
    expect(s().memorizedCount, 3);
    expect(s().total, 3);
  });

  test('a missed card does not lower the count of a memorized one', () {
    memorize();
    ctrl().goBack();
    ctrl().answer(known: false, flipped: true);
    expect(s().memorizedCount, 1);
  });

  test('Z (undo) takes the last answer back and returns to that card', () {
    memorize();
    memorize();
    final undone = ctrl().undo()!;
    expect(undone.card.id, 'c2');
    expect(at(), 'c2');
    expect(s().memorizedCount, 1);
    expect(c.read(progressProvider).of('c2').isNew, isTrue);
  });
}
