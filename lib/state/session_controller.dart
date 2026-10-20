import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/progress_repository.dart';
import '../domain/session_builder.dart';
import '../models/settings.dart';
import '../models/sign_card.dart';
import 'providers.dart';

/// A seed that stays the same all day: new signs keep one order through
/// the day, so the sign home shows as next is the one a session starts
/// with, and studying a few doesn't reorder the rest.
int daySeed(DateTime now) => SessionBuilder.hash(dayKey(now));

/// The queue a session started now would study. [extra] ignores today's
/// new-sign limit ("Learn more signs").
List<SignCard> plannedQueue({
  required List<SignCard> cards,
  required ProgressState progress,
  required AppSettings settings,
  required DateTime now,
  bool extra = false,
}) {
  final day = dayKey(now);
  final newToday = progress.today.day == day ? progress.today.newCards : 0;
  return const SessionBuilder().build(
    cards: cards,
    progress: progress.cards,
    now: now,
    sessionSize: settings.sessionSize,
    newLimit: extra ? settings.sessionSize : (settings.dailyNewLimit - newToday).clamp(0, settings.dailyNewLimit),
    seed: daySeed(now),
  );
}

/// The sign to read next: the first of today's session, or of an extra one
/// once today's study is done. Null when there is nothing left to study.
final nextCardProvider = Provider<SignCard?>((ref) {
  final cards = ref.watch(allCardsProvider);
  final progress = ref.watch(progressProvider);
  final settings = ref.watch(settingsProvider);
  final now = ref.watch(clockProvider)();
  List<SignCard> plan({bool extra = false}) =>
      plannedQueue(cards: cards, progress: progress, settings: settings, now: now, extra: extra);
  return plan().firstOrNull ?? plan(extra: true).firstOrNull;
});

/// The studied sign due for review soonest, for the home card when every
/// sign has been studied and nothing is due yet. Null before any study.
final upcomingCardProvider = Provider<SignCard?>((ref) {
  final cards = ref.watch(allCardsProvider);
  final progress = ref.watch(progressProvider);
  SignCard? soonest;
  DateTime? at;
  for (final c in cards) {
    final due = progress.of(c.id).dueAt;
    if (due != null && (at == null || due.isBefore(at))) {
      soonest = c;
      at = due;
    }
  }
  return soonest;
});

/// One answered card in the current session.
class SwipeResult {
  const SwipeResult({required this.card, required this.known, required this.flipped});

  final SignCard card;
  final bool known;
  final bool flipped;
}

class SwipeHistoryEntry {
  const SwipeHistoryEntry(this.result, this.undo, this.requeued);

  final SwipeResult result;
  final ReviewUndo undo;

  /// Whether this swipe appended the card to the end of the queue.
  final bool requeued;
}

class SessionState {
  const SessionState({
    required this.queue,
    required this.results,
    required this.plannedCount,
    required this.requeuedIds,
    this.history = const [],
    this.reviewIds = const {},
  });

  /// Remaining cards; `queue.first` is the card on top of the stack.
  final List<SignCard> queue;
  final List<SwipeResult> results;

  /// Distinct cards selected when the session started.
  final int plannedCount;

  /// Cards already sent back once this session (FR-SWP-10: only once).
  final Set<String> requeuedIds;
  final List<SwipeHistoryEntry> history;

  /// Cards the learner went back to look at again ("다시 보기"), by card id:
  /// each counts once however often it is looked at again. Kept apart from
  /// the answers, so taking an answer back does not change it.
  final Set<String> reviewIds;

  SignCard? get current => queue.firstOrNull;
  bool get isFinished => queue.isEmpty;
  bool get canUndo => history.isNotEmpty;

  /// First answer per card decides the session score.
  Iterable<SwipeResult> get firstAnswers {
    final seen = <String>{};
    return results.where((r) => seen.add(r.card.id));
  }

  int get knownCount => firstAnswers.where((r) => r.known).length;
  int get unknownCount => firstAnswers.where((r) => !r.known).length;
  List<SignCard> get missedCards => [for (final r in firstAnswers) if (!r.known) r.card];
}

final sessionProvider = NotifierProvider<SessionController, SessionState?>(SessionController.new);

class SessionController extends Notifier<SessionState?> {
  /// FR-SWP-07: how far back "Again" (and undo) can go: the whole session.
  static const maxUndo = 500;

  @override
  SessionState? build() => null;

  /// Starts a session over [deckIds], or every deck when null.
  /// Returns false when there is nothing to study right now.
  bool start({Set<String>? deckIds}) {
    ref.read(progressProvider.notifier).todayCounts(); // rolls the day over
    final queue = plannedQueue(
      cards: ref.read(allCardsProvider).where((c) => deckIds == null || deckIds.contains(c.deckId)).toList(),
      progress: ref.read(progressProvider),
      settings: ref.read(settingsProvider),
      now: ref.read(clockProvider)(),
    );
    if (queue.isEmpty) {
      state = null;
      return false;
    }
    state = SessionState(queue: queue, results: const [], plannedCount: queue.length, requeuedIds: const {});
    return true;
  }

  /// Starts a session over exactly [cards], in this order ("Study this word"
  /// on a sign's own page).
  bool startWith(List<SignCard> cards) {
    if (cards.isEmpty) return false;
    ref.read(progressProvider.notifier).todayCounts(); // rolls the day over
    state = SessionState(queue: [...cards], results: const [], plannedCount: cards.length, requeuedIds: const {});
    return true;
  }

  /// Starts an extra session with new cards, ignoring today's new-card limit
  /// ("더 학습하기" on the done screen).
  bool startExtra({Set<String>? deckIds}) {
    final queue = plannedQueue(
      cards: ref.read(allCardsProvider).where((c) => deckIds == null || deckIds.contains(c.deckId)).toList(),
      progress: ref.read(progressProvider),
      settings: ref.read(settingsProvider),
      now: ref.read(clockProvider)(),
      extra: true,
    );
    if (queue.isEmpty) return false;
    state = SessionState(queue: queue, results: const [], plannedCount: queue.length, requeuedIds: const {});
    return true;
  }

  void answer({required bool known, required bool flipped}) {
    final s = state;
    final card = s?.current;
    if (s == null || card == null) return;

    final undo = ref.read(progressProvider.notifier).record(card, known: known, flipped: flipped);
    final requeue = !known && !s.requeuedIds.contains(card.id);
    final result = SwipeResult(card: card, known: known, flipped: flipped);

    final history = [...s.history, SwipeHistoryEntry(result, undo, requeue)];
    state = SessionState(
      queue: [...s.queue.skip(1), if (requeue) card],
      results: [...s.results, result],
      plannedCount: s.plannedCount,
      requeuedIds: requeue ? {...s.requeuedIds, card.id} : s.requeuedIds,
      history: history.length > maxUndo ? history.sublist(history.length - maxUndo) : history,
      reviewIds: s.reviewIds,
    );
  }

  /// Restores the last swiped card to the top of the stack.
  SwipeResult? undo() {
    final s = state;
    if (s == null || s.history.isEmpty) return null;
    final last = s.history.last;
    ref.read(progressProvider.notifier).undo(last.undo);

    final queue = [...s.queue];
    if (last.requeued) queue.removeLast();
    state = SessionState(
      queue: [last.result.card, ...queue],
      results: s.results.sublist(0, s.results.length - 1),
      plannedCount: s.plannedCount,
      requeuedIds: last.requeued ? ({...s.requeuedIds}..remove(last.result.card.id)) : s.requeuedIds,
      history: s.history.sublist(0, s.history.length - 1),
      reviewIds: s.reviewIds,
    );
    return last.result;
  }

  /// "다시 보기": back to the card seen just before, its answer taken back so
  /// it is answered again, and marked as looked at again (once per card).
  /// Null on the first card, where there is nothing to go back to.
  SignCard? goBack() {
    final s = state;
    if (s == null || s.history.isEmpty) return null;
    final card = undo()!.card;
    final now = state!;
    state = SessionState(
      queue: now.queue,
      results: now.results,
      plannedCount: now.plannedCount,
      requeuedIds: now.requeuedIds,
      history: now.history,
      reviewIds: {...now.reviewIds, card.id},
    );
    return card;
  }

  void end() => state = null;
}
