import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/my_signs_repository.dart';
import '../../models/deck.dart';
import '../../scan/scan_page.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../../state/wordbook.dart';
import 'community/community_page.dart';
import 'deck_page.dart';
import '../../domain/study_log.dart';
import 'progress_page.dart';
import 'wordbook_page.dart';
import 'search_page.dart';
import 'session_screen.dart';
import '../widgets/photo_image.dart';
import 'settings_sheet.dart';

/// SCR-02: today's study, streak and deck list (FR-PRG-01, FR-DECK-03).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decks = ref.watch(decksProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('SignSwipe', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: context.t('Search signs'),
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchPage())),
          ),
          IconButton(
            tooltip: context.t('Settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showSettingsSheet(context),
          ),
        ],
      ),
      body: decks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('${context.t('Could not load signs.')}\n$e', textAlign: TextAlign.center)),
        data: (decks) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const _TodayCard(),
                const SizedBox(height: 16),
                const MissionCard(),
                const SizedBox(height: 10),
                const _MoreRow(),
                const SizedBox(height: 24),
                Text(context.t('Decks'), style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                _DeckTile(deck: ref.watch(myDeckProvider)),
                for (final deck in decks) _DeckTile(deck: deck),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The word book and the community, side by side under today's study.
class _MoreRow extends ConsumerWidget {
  const _MoreRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(wordbookProvider.select((l) => l.length));
    return Row(children: [
      Expanded(
        child: OutlinedButton.icon(
          key: const ValueKey('open-wordbook'),
          icon: const Icon(Icons.star_outline_rounded),
          label: FittedBox(child: Text(context.t('My word book · {n}', {'n': saved}))),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WordbookPage())),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: OutlinedButton.icon(
          key: const ValueKey('open-community'),
          icon: const Icon(Icons.groups_outlined),
          label: FittedBox(child: Text(context.t('Community'))),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CommunityPage())),
        ),
      ),
    ]);
  }
}

/// Opens the session screen if [start] produced a queue, otherwise shows
/// [emptyMessage].
void openSession(BuildContext context, bool Function() start, {required String emptyMessage}) {
  if (start()) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SessionScreen()));
  } else {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(emptyMessage)));
  }
}

/// Today's study (C-25) as one rounded card: a real sign photo on top,
/// whole and in its own colours, then the count, review/new split, mission
/// progress and bar; the main actions follow below the card.
class _TodayCard extends ConsumerWidget {
  const _TodayCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(homeStatsProvider);
    // The same unique-sign count as the daily mission, so the two agree.
    final mission = ref.watch(missionStatsProvider);
    final photos = ref.watch(photosProvider).valueOrNull ?? const {};
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasWork = stats.dueCount > 0 || stats.newRemainingToday > 0;
    final session = ref.read(sessionProvider.notifier);
    final keys = photos.keys.toList()..sort();
    final now = ref.watch(clockProvider)();
    final photo = keys.isEmpty ? null : photos[keys[now.difference(DateTime(now.year)).inDays % keys.length]];
    final todo = stats.dueCount + stats.newRemainingToday;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: .7)),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .07), blurRadius: 20, offset: const Offset(0, 6))],
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // The whole photo, never cropped or stretched: the frame takes
              // the photo's own shape (4:3 to 16:9), and a photo of any other
              // shape sits inside it with soft margins.
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: AspectRatio(
                  aspectRatio: photo == null ? 4 / 3 : (photo.width / photo.height).clamp(4 / 3, 16 / 9),
                  child: Stack(fit: StackFit.expand, children: [
                    ColoredBox(color: scheme.surfaceContainerHigh),
                    if (photo != null) PhotoImage(photo),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Semantics(
                        label: context.t('{n} day streak', {'n': stats.streak}),
                        excludeSemantics: true,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: ShapeDecoration(color: Colors.black.withValues(alpha: .45), shape: const StadiumBorder()),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.local_fire_department,
                                size: 16, color: stats.studiedToday ? const Color(0xFFFF6A3D) : Colors.white70),
                            const SizedBox(width: 4),
                            Text('${stats.streak}',
                                style: theme.textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    hasWork ? context.tn(todo, '{n} sign to read today', '{n} signs to read today') : context.t("Today's study is done!"),
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Text(
                        hasWork
                            ? context.t('{due} to review · {fresh} new', {'due': stats.dueCount, 'fresh': stats.newRemainingToday})
                            : context.t('Come back tomorrow, or learn a few more.'),
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text('${mission.today.clamp(0, StudyLog.missionGoal)}/${StudyLog.missionGoal}',
                        style: theme.textTheme.titleMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: (mission.today / StudyLog.missionGoal).clamp(0.0, 1.0),
                      minHeight: 8,
                      color: scheme.primary,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        if (hasWork)
          FilledButton.icon(
            icon: const Icon(Icons.swipe),
            label: Text(context.t('Start swiping')),
            onPressed: () => openSession(context, session.start, emptyMessage: context.t('Nothing to study right now.')),
          )
        else
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: Text(context.t('Learn more signs')),
            onPressed: () => openSession(
              context,
              session.startExtra,
              emptyMessage: context.t("You've seen every sign. Come back for your next review!"),
            ),
          ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(context.t('Scan a sign')),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanPage())),
        ),
      ],
    );
  }
}

class _DeckTile extends ConsumerWidget {
  const _DeckTile({required this.deck});

  final Deck deck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mastery = ref.watch(deckMasteryProvider(deck.id));
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final theme = Theme.of(context);
    final mine = deck.id == MySignsRepository.deckId;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DeckPage(deckId: deck.id))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Text(deck.icon, style: const TextStyle(fontSize: 34)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(localized(deck.title, lang), style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      mine
                          ? (deck.cards.isEmpty ? context.t('Scan a sign to add your own') : context.tn(deck.cards.length, '{n} sign you saved', '{n} signs you saved'))
                          : '${context.t('{n} signs', {'n': deck.cards.length})} · ${'●' * deck.level}${'○' * (3 - deck.level)}',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: mastery, minHeight: 6),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text('${(mastery * 100).round()}%', style: theme.textTheme.labelLarge),
            ],
          ),
        ),
      ),
    );
  }
}
