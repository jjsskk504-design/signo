import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/domain/session_builder.dart';
import 'package:sign_swipe/models/card_progress.dart';
import 'package:sign_swipe/models/sign_card.dart';

SignCard card(String id, {String deck = 'a', int level = 1}) => SignCard(
      id: id,
      deckId: deck,
      textKo: id,
      romanization: id,
      meaning: const {'en': ''},
      level: level,
    );

CardProgress seen(String id, DateTime due) =>
    CardProgress(cardId: id, box: 2, state: CardState.learning, dueAt: due, reviewCount: 1);

void main() {
  const builder = SessionBuilder();
  final now = DateTime(2026, 10, 7, 12);

  List<SignCard> build(List<SignCard> cards, Map<String, CardProgress> progress, {int size = 20, int newLimit = 20}) =>
      builder.build(
        cards: cards,
        progress: progress,
        now: now,
        sessionSize: size,
        newLimit: newLimit,
        random: Random(1),
      );

  test('due reviews come first, oldest due first, then new cards', () {
    final cards = [card('new1'), card('due2'), card('later'), card('due1')];
    final progress = {
      'due1': seen('due1', now.subtract(const Duration(days: 2))),
      'due2': seen('due2', now.subtract(const Duration(hours: 1))),
      'later': seen('later', now.add(const Duration(days: 1))),
    };
    expect(build(cards, progress).map((c) => c.id), ['due1', 'due2', 'new1']);
  });

  test('cards not yet due are excluded', () {
    final cards = [card('later')];
    final progress = {'later': seen('later', now.add(const Duration(minutes: 1)))};
    expect(build(cards, progress), isEmpty);
  });

  test('respects session size and the daily new limit', () {
    final cards = [for (var i = 0; i < 30; i++) card('n$i')];
    expect(build(cards, {}, size: 10).length, 10);
    expect(build(cards, {}, size: 10, newLimit: 3).length, 3);
    expect(build(cards, {}, size: 10, newLimit: 0), isEmpty);
  });

  test('reviews fill the session even when over the new limit', () {
    final cards = [for (var i = 0; i < 5; i++) card('d$i'), card('n')];
    final progress = {for (var i = 0; i < 5; i++) 'd$i': seen('d$i', now)};
    final queue = build(cards, progress, size: 5, newLimit: 0);
    expect(queue.length, 5);
    expect(queue.every((c) => c.id.startsWith('d')), isTrue);
  });

  test('new cards are introduced easiest level first', () {
    final cards = [card('hard', level: 3), card('easy', level: 1), card('mid', level: 2)];
    expect(build(cards, {}).map((c) => c.id), ['easy', 'mid', 'hard']);
  });

  test('no deck appears more than twice in a row when others are available', () {
    final cards = [
      for (var i = 0; i < 6; i++) card('a$i', deck: 'a'),
      for (var i = 0; i < 3; i++) card('b$i', deck: 'b', level: 2),
    ];
    final queue = build(cards, {});
    var run = 1;
    for (var i = 1; i < queue.length; i++) {
      run = queue[i].deckId == queue[i - 1].deckId ? run + 1 : 1;
      // Once deck b runs out, deck a may repeat; check only while b remains.
      final bLeft = queue.skip(i).any((c) => c.deckId == 'b');
      if (bLeft) expect(run, lessThanOrEqualTo(SessionBuilder.maxSameDeckRun), reason: 'at $i');
    }
    expect(queue.length, cards.length);
  });

  test('the order hash is standard 32-bit FNV-1a (the same on the web)', () {
    expect(SessionBuilder.hash(''), 0x811c9dc5);
    expect(SessionBuilder.hash('a'), 0xe40c292c);
    expect(SessionBuilder.hash('foobar'), 0xbf9cf968);
  });

  test('with a seed, studying a card leaves the others in the same order', () {
    final cards = [for (var i = 0; i < 12; i++) card('c$i')];
    List<String> order(List<SignCard> from) => [
          for (final c in builder.build(cards: from, progress: const {}, now: now, sessionSize: 20, newLimit: 20, seed: 42)) c.id,
        ];
    final all = order(cards);
    expect(order(cards), all, reason: 'same seed, same order');
    expect(order(cards.where((c) => c.id != all.first).toList()), all.skip(1).toList(), reason: 'the second card is next');
    expect(order(cards.reversed.toList()), all, reason: 'input order does not matter');
    expect(
      [for (final c in builder.build(cards: cards, progress: const {}, now: now, sessionSize: 20, newLimit: 20, seed: 43)) c.id],
      isNot(all),
      reason: 'another day, another order',
    );
  });
}
