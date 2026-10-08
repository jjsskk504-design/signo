import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/my_signs_repository.dart';
import '../../models/deck.dart';
import '../../scan/scan_page.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import 'deck_page.dart';
import 'search_page.dart';
import 'session_screen.dart';
import '../theme.dart';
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
            tooltip: 'Search signs',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchPage())),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showSettingsSheet(context),
          ),
        ],
      ),
      body: decks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load signs.\n$e', textAlign: TextAlign.center)),
        data: (decks) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const _TodayCard(),
                const SizedBox(height: 24),
                Text('Decks', style: Theme.of(context).textTheme.titleLarge),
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

/// Today's study as a hero banner (C-25): a real sign photo in its original
/// colours with a neutral dark gradient so the white text stays readable,
/// then the main actions on a white sheet.
class _TodayCard extends ConsumerWidget {
  const _TodayCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(homeStatsProvider);
    final goal = ref.watch(settingsProvider.select((s) => s.sessionSize));
    final photos = ref.watch(photosProvider).valueOrNull ?? const {};
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasWork = stats.dueCount > 0 || stats.newRemainingToday > 0;
    final session = ref.read(sessionProvider.notifier);
    final keys = photos.keys.toList()..sort();
    final now = ref.watch(clockProvider)();
    final photo = keys.isEmpty ? null : photos[keys[now.difference(DateTime(now.year)).inDays % keys.length]];
    final todo = stats.dueCount + stats.newRemainingToday;
    const white = Colors.white;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // The photo whole, in its own colours; the text sits on the green
            // panel below so busy signs never fight with the headline.
            SizedBox(
              height: 190,
              child: Stack(fit: StackFit.expand, children: [
                const ColoredBox(color: Color(0xFF111111)),
                if (photo != null) PhotoImage(photo),
                Positioned(
                  top: 12,
                  right: 12,
                  child: Semantics(
                    label: '${stats.streak} day streak',
                    excludeSemantics: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: ShapeDecoration(color: scheme.surfaceContainerLowest, shape: const StadiumBorder()),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.local_fire_department,
                            size: 18, color: stats.studiedToday ? const Color(0xFFFF6A3D) : scheme.outline),
                        const SizedBox(width: 4),
                        Text('${stats.streak}', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
            ColoredBox(
              color: AppTheme.brand,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Text(
                    hasWork ? '$todo sign${todo == 1 ? '' : 's'} to read today' : "Today's study is done!",
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasWork ? '${stats.dueCount} to review · ${stats.newRemainingToday} new' : 'Come back tomorrow, or learn a few more.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: white, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (stats.reviewsToday / goal).clamp(0.0, 1.0),
                          minHeight: 6,
                          color: white,
                          backgroundColor: white.withValues(alpha: .3),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('${stats.reviewsToday}/$goal',
                        style: theme.textTheme.labelLarge?.copyWith(color: white, fontSize: 13)),
                  ]),
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        if (hasWork)
          FilledButton.icon(
            icon: const Icon(Icons.swipe),
            label: const Text('Start swiping'),
            onPressed: () => openSession(context, session.start, emptyMessage: 'Nothing to study right now.'),
          )
        else
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Learn more signs'),
            onPressed: () => openSession(
              context,
              session.startExtra,
              emptyMessage: "You've seen every sign. Come back for your next review!",
            ),
          ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text('Scan a sign'),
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
                          ? (deck.cards.isEmpty ? 'Scan a sign to add your own' : '${deck.cards.length} signs you saved')
                          : '${deck.cards.length} signs · ${'●' * deck.level}${'○' * (3 - deck.level)}',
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
