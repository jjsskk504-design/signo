import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/content_repository.dart';
import '../data/my_signs_repository.dart';
import '../community/community_state.dart' show userScopeProvider;
import '../data/progress_repository.dart';
import '../domain/glossary.dart';
import '../domain/leitner_scheduler.dart';
import '../domain/study_log.dart';
import '../domain/study_stats.dart';
import '../models/card_progress.dart';
import '../models/deck.dart';
import '../models/settings.dart';
import '../models/sign_card.dart';
import '../models/sign_photo.dart';
import '../models/sign_scene.dart';
import '../ui/widgets/photo_image.dart' show deleteLocalFile;

/// Overridden in `main()` with the loaded instance.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

/// Injectable clock so tests can control time.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final progressRepositoryProvider = Provider<ProgressRepository>(
    (ref) => ProgressRepository(ref.watch(sharedPreferencesProvider), scope: ref.watch(userScopeProvider)));

final contentRepositoryProvider = Provider<ContentRepository>((ref) => ContentRepository());

final decksProvider = FutureProvider<List<Deck>>((ref) => ref.watch(contentRepositoryProvider).loadDecks());

final photosProvider = FutureProvider<Map<String, SignPhoto>>((ref) => ref.watch(contentRepositoryProvider).loadPhotos());

/// Card id → a scene of the same woman looking at that sign, for the home
/// card. Cards without one show their own sign photo with [companionProvider]
/// in front of it.
final scenesProvider = FutureProvider<Map<String, SignScene>>((ref) => ref.watch(contentRepositoryProvider).loadScenes());

/// The same woman cut out, standing in front of a card's own sign photo on
/// the home card when the card has no scene.
final companionProvider = FutureProvider<SceneCompanion?>((ref) => ref.watch(contentRepositoryProvider).loadCompanion());

/// The photo with this key, bundled or from My Signs, once loaded.
final photoProvider = Provider.family<SignPhoto?, String>((ref, key) {
  final bundled = ref.watch(photosProvider).valueOrNull?[key];
  if (bundled != null) return bundled;
  for (final s in ref.watch(mySignsProvider)) {
    if (s.photo?.key == key) return s.photo;
  }
  return null;
});

// ---------------------------------------------------------------------------
// My Signs (FR-OCR-10): signs the user photographed, studied like any deck.

final mySignsRepositoryProvider = Provider<MySignsRepository>((ref) => MySignsRepository(ref.watch(sharedPreferencesProvider)));

final mySignsProvider = NotifierProvider<MySignsNotifier, List<MySign>>(MySignsNotifier.new);

class MySignsNotifier extends Notifier<List<MySign>> {
  @override
  List<MySign> build() => ref.watch(mySignsRepositoryProvider).load();

  void add(MySign sign) => _set([sign, ...state]);

  /// Whether a card with this Korean text is saved already. My Signs keeps
  /// one card per sign, so the same sign saved again (the same photo picked
  /// twice) is not a second card to study.
  bool hasText(String korean) => state.any((s) => s.card.textKo == korean.trim());

  void update(SignCard card) =>
      _set([for (final s in state) s.card.id == card.id ? MySign(card: card, photo: s.photo, created: s.created) : s]);

  /// Removes the card, its review history and, when no other card uses it,
  /// its photo file.
  void remove(String cardId) {
    final gone = state.where((s) => s.card.id == cardId).firstOrNull;
    final rest = [for (final s in state) if (s.card.id != cardId) s];
    _set(rest);
    ref.read(progressProvider.notifier).forget(cardId);
    final file = gone?.photo?.file;
    if (file != null && !rest.any((s) => s.photo?.file == file)) deleteLocalFile(file);
  }

  void _set(List<MySign> signs) {
    state = signs;
    ref.read(mySignsRepositoryProvider).save(signs);
  }
}

/// My Signs as a deck, so sessions, mastery and the dictionary treat it like
/// the official ones.
final myDeckProvider = Provider<Deck>((ref) => Deck(
      id: MySignsRepository.deckId,
      title: const {'en': 'My Signs', 'ja': 'マイ看板', 'zh': '我的招牌', 'vi': 'Biển của tôi', 'ko': '내 간판'},
      category: MySignsRepository.deckId,
      level: 1,
      icon: '📷',
      cards: [for (final s in ref.watch(mySignsProvider)) s.card],
    ));

/// Word meanings from the official cards, for photo areas and My Signs.
final wordsProvider = FutureProvider<Map<String, Map<String, String>>>((ref) => ref.watch(contentRepositoryProvider).loadWords());

final glossaryProvider = Provider<Glossary>((ref) {
  final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
  final words = ref.watch(wordsProvider).valueOrNull ?? const <String, Map<String, String>>{};
  return Glossary([for (final d in decks) ...d.cards], words: words);
});

final allCardsProvider = Provider<List<SignCard>>((ref) {
  final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
  return [...ref.watch(myDeckProvider).cards, for (final d in decks) ...d.cards];
});

// ---------------------------------------------------------------------------
// Settings

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref
      .watch(progressRepositoryProvider)
      .loadSettings(systemLanguage: PlatformDispatcher.instance.locale.toLanguageTag());

  void update(AppSettings Function(AppSettings) change) {
    state = change(state);
    ref.read(progressRepositoryProvider).saveSettings(state);
  }
}

// ---------------------------------------------------------------------------
// Progress

class ProgressState {
  const ProgressState({required this.cards, required this.studyDays, required this.today, this.log = const StudyLog()});

  final Map<String, CardProgress> cards;
  final Set<String> studyDays;
  final DailyCounts today;

  /// Daily mission, experience and badges.
  final StudyLog log;

  CardProgress of(String cardId) => cards[cardId] ?? CardProgress(cardId: cardId);

  ProgressState copyWith({Map<String, CardProgress>? cards, Set<String>? studyDays, DailyCounts? today, StudyLog? log}) =>
      ProgressState(
        cards: cards ?? this.cards,
        studyDays: studyDays ?? this.studyDays,
        today: today ?? this.today,
        log: log ?? this.log,
      );
}

/// Something worth celebrating that just happened: the day's mission was
/// completed and/or badges were earned. Shown once, then cleared.
class Celebration {
  const Celebration({required this.missionDone, required this.badges});

  final bool missionDone;
  final List<String> badges;
}

final celebrationProvider = StateProvider<Celebration?>((ref) => null);

/// What [ProgressNotifier.record] changed, so the swipe can be undone.
class ReviewUndo {
  const ReviewUndo(this.before);
  final ProgressState before;
}

final progressProvider = NotifierProvider<ProgressNotifier, ProgressState>(ProgressNotifier.new);

class ProgressNotifier extends Notifier<ProgressState> {
  static const _scheduler = LeitnerScheduler();

  ProgressRepository get _repo => ref.read(progressRepositoryProvider);
  DateTime _now() => ref.read(clockProvider)();

  @override
  ProgressState build() {
    final repo = ref.watch(progressRepositoryProvider);
    return ProgressState(
      cards: repo.loadProgress(),
      studyDays: repo.loadStudyDays(),
      today: repo.loadDailyCounts(dayKey(_now())),
      log: repo.loadLog(),
    );
  }

  /// Refreshes the daily counters when the date has changed since build.
  DailyCounts todayCounts() {
    final day = dayKey(_now());
    if (state.today.day != day) state = state.copyWith(today: DailyCounts(day));
    return state.today;
  }

  ReviewUndo record(SignCard card, {required bool known, required bool flipped}) {
    final now = _now();
    final before = state.copyWith(today: todayCounts());
    final p = before.of(card.id);
    final next = known ? _scheduler.onKnown(p, flipped: flipped, now: now) : _scheduler.onUnknown(p, now: now);

    _set(_logStudy(
      before.copyWith(
        cards: {...before.cards, card.id: next},
        today: before.today.copyWith(
          newCards: before.today.newCards + (p.isNew ? 1 : 0),
          reviews: before.today.reviews + 1,
        ),
      ),
      card.id,
      now,
    ));
    _celebrate(before, now);
    return ReviewUndo(before);
  }

  /// A word book review (or another study outside a card session): counts
  /// toward today's mission and the streak, once per word per day.
  void studyWord(String wordId) {
    final now = _now();
    final before = state;
    final after = _logStudy(state, wordId, now);
    if (identical(after.log, before.log) && before.studyDays.contains(dayKey(now))) return;
    _set(after);
    _celebrate(before, now);
  }

  ProgressState _logStudy(ProgressState s, String wordId, DateTime now) {
    final day = dayKey(now);
    final days = {...s.studyDays, day};
    final log = s.log.study(wordId, day, goal: ref.read(settingsProvider).sessionSize).award(streak: computeStreak(days, now), day: day).prune(now);
    return s.copyWith(studyDays: days, log: log);
  }

  void _celebrate(ProgressState before, DateTime now) {
    final day = dayKey(now);
    final goal = ref.read(settingsProvider).sessionSize;
    final mission = state.log.missionDoneOn(day, goal) && !before.log.missionDoneOn(day, goal);
    final badges = [for (final b in state.log.badges.keys) if (!before.log.badges.containsKey(b)) b];
    if (mission || badges.isNotEmpty) {
      ref.read(celebrationProvider.notifier).state = Celebration(missionDone: mission, badges: badges);
    }
  }

  void undo(ReviewUndo token) => _set(token.before);

  /// Drops a deleted card's history.
  void forget(String cardId) {
    if (!state.cards.containsKey(cardId)) return;
    _set(state.copyWith(cards: {...state.cards}..remove(cardId)));
  }

  Future<void> resetAll() async {
    ref.invalidate(sessionRecordsProvider);
    await _repo.clearAll();
    state = ProgressState(cards: const {}, studyDays: const {}, today: DailyCounts(dayKey(_now())), log: const StudyLog());
  }

  void _set(ProgressState s) {
    state = s;
    _repo
      ..saveProgress(s.cards)
      ..saveStudyDays(s.studyDays)
      ..saveDailyCounts(s.today)
      ..saveLog(s.log);
  }
}

// ---------------------------------------------------------------------------
// Study sessions as measured, and the levels the learner chose

/// Every finished study session, oldest first, kept on the device under
/// the current account.
final sessionRecordsProvider = NotifierProvider<SessionRecordsNotifier, List<StudySessionRecord>>(SessionRecordsNotifier.new);

class SessionRecordsNotifier extends Notifier<List<StudySessionRecord>> {
  @override
  List<StudySessionRecord> build() => ref.watch(progressRepositoryProvider).loadSessions();

  void add(StudySessionRecord r) {
    state = [...state, r];
    ref.read(progressRepositoryProvider).saveSessions(state);
  }
}

/// Levels the learner set for signs by hand (card id → 1–3).
final signLevelsProvider = NotifierProvider<SignLevelsNotifier, Map<String, int>>(SignLevelsNotifier.new);

class SignLevelsNotifier extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => ref.watch(progressRepositoryProvider).loadLevels();

  void set(String cardId, int level) {
    state = {...state, cardId: level.clamp(1, 3)};
    ref.read(progressRepositoryProvider).saveLevels(state);
  }
}

/// Each sign's level as the learner sees it (see [levelOf]).
final cardLevelsProvider = Provider<Map<String, int>>((ref) {
  final own = ref.watch(signLevelsProvider);
  final mine = {for (final s in ref.watch(mySignsProvider)) s.card.id};
  return {for (final c in ref.watch(allCardsProvider)) c.id: levelOf(c, own, photographed: mine.contains(c.id))};
});

// ---------------------------------------------------------------------------
// Derived stats for the home screen (FR-PRG-01)

class HomeStats {
  const HomeStats({
    required this.dueCount,
    required this.reviewsToday,
    required this.newRemainingToday,
    required this.streak,
    required this.studiedToday,
  });

  final int dueCount;
  final int reviewsToday;
  final int newRemainingToday;
  final int streak;
  final bool studiedToday;
}

final homeStatsProvider = Provider<HomeStats>((ref) {
  final progress = ref.watch(progressProvider);
  final settings = ref.watch(settingsProvider);
  final cards = ref.watch(allCardsProvider);
  final now = ref.watch(clockProvider)();
  final today = progress.today.day == dayKey(now) ? progress.today : DailyCounts(dayKey(now));
  final unseen = cards.where((c) => progress.of(c.id).isNew).length;
  final allowance = (settings.dailyNewLimit - today.newCards).clamp(0, settings.dailyNewLimit);
  return HomeStats(
    dueCount: cards.where((c) => progress.of(c.id).isDue(now)).length,
    reviewsToday: today.reviews,
    newRemainingToday: allowance < unseen ? allowance : unseen,
    streak: computeStreak(progress.studyDays, now),
    studiedToday: progress.studyDays.contains(dayKey(now)),
  );
});

/// Consecutive study days ending today, or ending yesterday if the user has
/// not studied yet today (the streak is still alive until midnight).
int computeStreak(Set<String> days, DateTime now) {
  var cursor = DateTime(now.year, now.month, now.day);
  if (!days.contains(dayKey(cursor))) cursor = cursor.subtract(const Duration(days: 1));
  var streak = 0;
  while (days.contains(dayKey(cursor))) {
    streak++;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  return streak;
}

/// Share of a deck's cards in review or mastered state (box ≥ 3).
final deckMasteryProvider = Provider.family<double, String>((ref, deckId) {
  final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
  final deck = deckId == MySignsRepository.deckId ? ref.watch(myDeckProvider) : decks.where((d) => d.id == deckId).firstOrNull;
  if (deck == null || deck.cards.isEmpty) return 0;
  final progress = ref.watch(progressProvider);
  final learned = deck.cards.where((c) => progress.of(c.id).box >= LeitnerScheduler.knownAtSightBox).length;
  return learned / deck.cards.length;
});
