import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/progress_repository.dart';
import '../domain/session_builder.dart';
import '../domain/study_stats.dart';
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
  List<String> recent = const [],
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
    first: recent,
  );
}

/// The learner's photographed signs, newest first: among new signs they
/// come before the others.
List<String> recentIds(Ref ref) => [for (final s in ref.read(mySignsProvider)) s.card.id];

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
    required this.startedAt,
    this.goal,
    this.activeBefore = Duration.zero,
    this.runningSince,
    this.stopped = false,
    this.recorded = false,
    this.timerHidden = false,
    this.scope,
  });

  /// The cards this session draws from, by id (one difficulty, one deck);
  /// null for every card. "계속 학습하기" goes on within it, so a level's
  /// study never mixes in other levels.
  final Set<String>? scope;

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

  final DateTime startedAt;

  /// The goal time the learner chose; null for none.
  final Duration? goal;

  /// Study time measured before [runningSince]: the clock stops while the
  /// app is in the background.
  final Duration activeBefore;

  /// When the clock last started; null while it is stopped.
  final DateTime? runningSince;

  /// Ended by the learner before the last card ("학습 종료").
  final bool stopped;

  /// The session has been saved to the study records.
  final bool recorded;

  /// The learner chose to keep going past the goal time: the countdown is
  /// no longer shown. The goal and the time studied are kept as they were.
  final bool timerHidden;

  SignCard? get current => queue.firstOrNull;
  bool get isFinished => queue.isEmpty || stopped;
  bool get canUndo => history.isNotEmpty;

  /// Time spent studying so far.
  Duration elapsed(DateTime now) => activeBefore + (runningSince == null ? Duration.zero : now.difference(runningSince!));

  /// Goal time left (never below zero); null without a goal.
  Duration? remaining(DateTime now) {
    final g = goal;
    if (g == null) return null;
    final left = g - elapsed(now);
    return left.isNegative ? Duration.zero : left;
  }

  bool reachedGoal(DateTime now) => goal != null && elapsed(now) >= goal!;

  /// First answer per card decides the session score.
  Iterable<SwipeResult> get firstAnswers {
    final seen = <String>{};
    return results.where((r) => seen.add(r.card.id));
  }

  int get knownCount => firstAnswers.where((r) => r.known).length;
  int get unknownCount => firstAnswers.where((r) => !r.known).length;

  /// Signs looked at and answered this session, each once.
  int get checkedCount => firstAnswers.length;
  List<SignCard> get missedCards => [for (final r in firstAnswers) if (!r.known) r.card];

  SessionState copyWith({
    List<SignCard>? queue,
    List<SwipeResult>? results,
    Set<String>? requeuedIds,
    List<SwipeHistoryEntry>? history,
    Set<String>? reviewIds,
    Duration? activeBefore,
    DateTime? Function()? runningSince,
    bool? stopped,
    bool? recorded,
    bool? timerHidden,
  }) =>
      SessionState(
        queue: queue ?? this.queue,
        results: results ?? this.results,
        plannedCount: plannedCount,
        requeuedIds: requeuedIds ?? this.requeuedIds,
        history: history ?? this.history,
        reviewIds: reviewIds ?? this.reviewIds,
        startedAt: startedAt,
        goal: goal,
        activeBefore: activeBefore ?? this.activeBefore,
        runningSince: runningSince == null ? this.runningSince : runningSince(),
        stopped: stopped ?? this.stopped,
        recorded: recorded ?? this.recorded,
        timerHidden: timerHidden ?? this.timerHidden,
        scope: scope,
      );
}

final sessionProvider = NotifierProvider<SessionController, SessionState?>(SessionController.new);

class SessionController extends Notifier<SessionState?> {
  /// FR-SWP-07: how far back "Again" (and undo) can go: the whole session.
  static const maxUndo = 500;

  DateTime _now() => ref.read(clockProvider)();

  @override
  SessionState? build() => null;

  SessionState _begin(List<SignCard> queue, Duration? goal, Set<String>? scope) {
    final now = _now();
    return SessionState(
      scope: scope,
      queue: queue,
      results: const [],
      plannedCount: queue.length,
      requeuedIds: const {},
      startedAt: now,
      goal: goal == null || goal <= Duration.zero ? null : goal,
      runningSince: now,
    );
  }

  /// Starts a session over [deckIds], or every deck when null.
  /// Returns false when there is nothing to study right now.
  bool start({Set<String>? deckIds, Duration? goal}) {
    ref.read(progressProvider.notifier).todayCounts(); // rolls the day over
    final cards = ref.read(allCardsProvider).where((c) => deckIds == null || deckIds.contains(c.deckId)).toList();
    final queue = plannedQueue(
      cards: cards,
      progress: ref.read(progressProvider),
      settings: ref.read(settingsProvider),
      now: _now(),
      recent: recentIds(ref),
    );
    if (queue.isEmpty) {
      state = null;
      return false;
    }
    state = _begin(queue, goal, deckIds == null ? null : {for (final c in cards) c.id});
    return true;
  }

  /// Starts a session over exactly [cards], in this order ("Study this word"
  /// on a sign's own page, or the signs picked for today).
  /// [scope] is what the cards were picked from (a difficulty's signs),
  /// which "계속 학습하기" keeps to.
  bool startWith(List<SignCard> cards, {Duration? goal, Set<String>? scope}) {
    if (cards.isEmpty) return false;
    ref.read(progressProvider.notifier).todayCounts(); // rolls the day over
    state = _begin([...cards], goal, scope);
    return true;
  }

  /// "계속 학습하기" after a session: today's study, else more new signs, from
  /// the same cards as the session just done ([SessionState.scope]): a
  /// difficulty's or a deck's own, never mixed with others.
  bool keepGoing() {
    final s = state;
    if (s == null) return start() || startExtra();
    final scope = s.scope;
    final cards = scope == null ? ref.read(allCardsProvider) : [for (final c in ref.read(allCardsProvider)) if (scope.contains(c.id)) c];
    ref.read(progressProvider.notifier).todayCounts(); // rolls the day over
    List<SignCard> plan({bool extra = false}) => plannedQueue(
          cards: cards,
          progress: ref.read(progressProvider),
          settings: ref.read(settingsProvider),
          now: _now(),
          extra: extra,
          recent: recentIds(ref),
        );
    var queue = plan();
    if (queue.isEmpty) queue = plan(extra: true);
    if (queue.isEmpty) return false;
    state = _begin(queue, s.goal, scope);
    return true;
  }

  /// Starts an extra session with new cards, ignoring today's new-card limit
  /// ("더 학습하기" on the done screen).
  bool startExtra({Set<String>? deckIds, Duration? goal}) {
    final cards = ref.read(allCardsProvider).where((c) => deckIds == null || deckIds.contains(c.deckId)).toList();
    final queue = plannedQueue(
      cards: cards,
      progress: ref.read(progressProvider),
      settings: ref.read(settingsProvider),
      now: _now(),
      extra: true,
      recent: recentIds(ref),
    );
    if (queue.isEmpty) return false;
    state = _begin(queue, goal, deckIds == null ? null : {for (final c in cards) c.id});
    return true;
  }

  void answer({required bool known, required bool flipped}) {
    final s = state;
    final card = s?.current;
    if (s == null || card == null || s.stopped) return;

    final undo = ref.read(progressProvider.notifier).record(card, known: known, flipped: flipped);
    final requeue = !known && !s.requeuedIds.contains(card.id);
    final result = SwipeResult(card: card, known: known, flipped: flipped);

    final history = [...s.history, SwipeHistoryEntry(result, undo, requeue)];
    state = s.copyWith(
      queue: [...s.queue.skip(1), if (requeue) card],
      results: [...s.results, result],
      requeuedIds: requeue ? {...s.requeuedIds, card.id} : s.requeuedIds,
      history: history.length > maxUndo ? history.sublist(history.length - maxUndo) : history,
    );
    if (state!.isFinished) _record();
  }

  /// Restores the last swiped card to the top of the stack.
  SwipeResult? undo() {
    final s = state;
    if (s == null || s.history.isEmpty || s.isFinished) return null;
    final last = s.history.last;
    ref.read(progressProvider.notifier).undo(last.undo);

    final queue = [...s.queue];
    if (last.requeued) queue.removeLast();
    state = s.copyWith(
      queue: [last.result.card, ...queue],
      results: s.results.sublist(0, s.results.length - 1),
      requeuedIds: last.requeued ? ({...s.requeuedIds}..remove(last.result.card.id)) : s.requeuedIds,
      history: s.history.sublist(0, s.history.length - 1),
    );
    return last.result;
  }

  /// "다시 보기": back to the card seen just before, its answer taken back so
  /// it is answered again, and marked as looked at again (once per card).
  /// Null on the first card, where there is nothing to go back to.
  SignCard? goBack() {
    final s = state;
    if (s == null || s.history.isEmpty || s.isFinished) return null;
    final card = undo()!.card;
    state = state!.copyWith(reviewIds: {...state!.reviewIds, card.id});
    return card;
  }

  /// "이전 사진 보기": [cardId] was looked at again, its answer left as it
  /// was. Counted once per card, like going back.
  void lookedAgain(String cardId) {
    final s = state;
    if (s == null || s.reviewIds.contains(cardId)) return;
    state = s.copyWith(reviewIds: {...s.reviewIds, cardId});
  }

  /// Stops the clock (the app went to the background).
  void pause() {
    final s = state;
    if (s == null || s.runningSince == null || s.isFinished) return;
    state = s.copyWith(activeBefore: s.elapsed(_now()), runningSince: () => null);
  }

  /// Starts the clock again.
  void resume() {
    final s = state;
    if (s == null || s.runningSince != null || s.isFinished) return;
    state = s.copyWith(runningSince: _now);
  }

  /// "계속 학습하기" at the goal time: study on without the countdown.
  void hideTimer() {
    final s = state;
    if (s == null || s.timerHidden) return;
    state = s.copyWith(timerHidden: true);
  }

  /// "학습 종료": ends the session here, keeping every answer given, and
  /// shows its result.
  void stop() {
    final s = state;
    if (s == null || s.isFinished) return;
    state = s.copyWith(stopped: true);
    _record();
  }

  /// Leaving the study screen: a session with answers that was not
  /// finished is saved to the records as far as it went.
  void leave() {
    final s = state;
    if (s != null && !s.recorded && s.results.isNotEmpty) _record();
  }

  void end() {
    leave();
    state = null;
  }

  /// Saves the session to the study records once, with the clock stopped.
  void _record() {
    final s = state;
    if (s == null || s.recorded) return;
    final now = _now();
    final active = s.elapsed(now);
    state = s.copyWith(activeBefore: active, runningSince: () => null, recorded: true);
    if (s.results.isEmpty) return;
    final progress = ref.read(progressProvider);
    final cards = ref.read(allCardsProvider);
    ref.read(sessionRecordsProvider.notifier).add(StudySessionRecord(
          start: s.startedAt,
          goalSeconds: s.goal?.inSeconds,
          activeMs: active.inMilliseconds,
          checked: s.checkedCount,
          known: s.knownCount,
          toStudy: s.unknownCount,
          understood: cards.where((c) => markedKnown(progress.of(c.id))).length,
          total: cards.length,
        ));
  }
}
