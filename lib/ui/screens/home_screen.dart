import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/deck.dart';
import '../../scan/scan_page.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import 'session_screen.dart';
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
            tooltip: 'Scan a sign',
            icon: const Icon(Icons.photo_camera_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanPage())),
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

class _TodayCard extends ConsumerWidget {
  const _TodayCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(homeStatsProvider);
    final goal = ref.watch(settingsProvider.select((s) => s.sessionSize));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasWork = stats.dueCount > 0 || stats.newRemainingToday > 0;
    final session = ref.read(sessionProvider.notifier);

    return Card(
      elevation: 0,
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    "Today's study",
                    style: theme.textTheme.titleLarge?.copyWith(color: scheme.onPrimaryContainer),
                  ),
                ),
                Semantics(
                  label: '${stats.streak} day streak',
                  excludeSemantics: true,
                  child: Chip(
                    avatar: Text(stats.studiedToday ? '🔥' : '🕯️'),
                    label: Text('${stats.streak} day${stats.streak == 1 ? '' : 's'}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (stats.reviewsToday / goal).clamp(0.0, 1.0),
                minHeight: 10,
                backgroundColor: scheme.surface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${stats.reviewsToday} / $goal cards today',
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Pill(icon: Icons.replay, label: '${stats.dueCount} to review'),
                _Pill(icon: Icons.fiber_new_outlined, label: '${stats.newRemainingToday} new'),
              ],
            ),
            const SizedBox(height: 16),
            if (hasWork)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.style),
                label: const Text('Start swiping'),
                onPressed: () => openSession(
                  context,
                  session.start,
                  emptyMessage: 'Nothing to study right now.',
                ),
              )
            else ...[
              Text(
                "You're done for today! 🎉",
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(color: scheme.onPrimaryContainer),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => openSession(
                  context,
                  session.startExtra,
                  emptyMessage: "You've seen every sign. Come back for your next review!",
                ),
                child: const Text('Learn more signs'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: scheme.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 16), const SizedBox(width: 4), Text(label)],
      ),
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
    final session = ref.read(sessionProvider.notifier);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openSession(
          context,
          () => session.start(deckIds: {deck.id}) || session.startExtra(deckIds: {deck.id}),
          emptyMessage: 'All signs in this deck are scheduled for later.',
        ),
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
                      '${deck.cards.length} signs · ${'●' * deck.level}${'○' * (3 - deck.level)}',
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
