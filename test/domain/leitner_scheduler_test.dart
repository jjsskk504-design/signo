import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/domain/leitner_scheduler.dart';
import 'package:sign_swipe/models/card_progress.dart';

void main() {
  const s = LeitnerScheduler();
  final now = DateTime(2026, 10, 7, 9);
  const fresh = CardProgress(cardId: 'c');

  test('new card known after flipping moves to box 1 (10 min)', () {
    final p = s.onKnown(fresh, flipped: true, now: now);
    expect(p.box, 1);
    expect(p.state, CardState.learning);
    expect(p.dueAt, now.add(const Duration(minutes: 10)));
    expect(p.reviewCount, 1);
    expect(p.lastReviewedAt, now);
  });

  test('new card known at sight jumps to box 3 (FR-SRS-04)', () {
    final p = s.onKnown(fresh, flipped: false, now: now);
    expect(p.box, LeitnerScheduler.knownAtSightBox);
    expect(p.state, CardState.review);
    expect(p.dueAt, now.add(const Duration(days: 3)));
  });

  test('known card already in progress moves up one box regardless of flip', () {
    final p = fresh.copyWith(box: 2, reviewCount: 3);
    expect(s.onKnown(p, flipped: false, now: now).box, 3);
    expect(s.onKnown(p, flipped: true, now: now).box, 3);
  });

  test('follows the documented interval table', () {
    var p = fresh;
    final expected = [
      const Duration(minutes: 10),
      const Duration(days: 1),
      const Duration(days: 3),
      const Duration(days: 7),
      const Duration(days: 14),
      const Duration(days: 30),
    ];
    for (final interval in expected) {
      p = s.onKnown(p, flipped: true, now: now);
      expect(p.dueAt, now.add(interval), reason: 'box ${p.box}');
    }
    expect(p.box, 6);
    expect(p.state, CardState.review);
  });

  test('known again at box 6 becomes mastered with a 90 day recheck', () {
    final p = s.onKnown(fresh.copyWith(box: 6, reviewCount: 6), flipped: true, now: now);
    expect(p.box, 6);
    expect(p.state, CardState.mastered);
    expect(p.dueAt, now.add(const Duration(days: 90)));
  });

  test('unknown resets to box 1 and counts a lapse only for learned cards', () {
    final missNew = s.onUnknown(fresh, now: now);
    expect(missNew.box, 1);
    expect(missNew.lapses, 0);
    expect(missNew.dueAt, now.add(const Duration(minutes: 10)));

    final missOld = s.onUnknown(fresh.copyWith(box: 5, reviewCount: 5), now: now);
    expect(missOld.box, 1);
    expect(missOld.lapses, 1);
    expect(missOld.state, CardState.learning);
  });

  test('progress survives a JSON round trip', () {
    final p = s.onUnknown(fresh.copyWith(box: 4, reviewCount: 4), now: now);
    final back = CardProgress.fromJson(p.toJson());
    expect(back.toJson(), p.toJson());
  });
}
