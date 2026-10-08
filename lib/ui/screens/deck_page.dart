import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/my_signs_repository.dart';
import '../../models/deck.dart';
import '../../models/sign_card.dart';
import '../../scan/scan_page.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../widgets/sign_info.dart';
import '../widgets/sign_tile.dart';
import 'home_screen.dart';

/// SCR-02-1: a deck's signs with their learning status, and a button to
/// study it. My Signs uses the same page.
class DeckPage extends ConsumerWidget {
  const DeckPage({super.key, required this.deckId});

  final String deckId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final Deck? deck = deckId == MySignsRepository.deckId
        ? ref.watch(myDeckProvider)
        : ref.watch(decksProvider).valueOrNull?.where((d) => d.id == deckId).firstOrNull;
    final theme = Theme.of(context);
    if (deck == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final progress = ref.watch(progressProvider);
    final counts = <SignStatus, int>{};
    for (final c in deck.cards) {
      final s = statusOf(progress.of(c.id));
      counts[s] = (counts[s] ?? 0) + 1;
    }
    final mastery = ref.watch(deckMasteryProvider(deck.id));
    final session = ref.read(sessionProvider.notifier);
    final isMine = deck.id == MySignsRepository.deckId;

    return Scaffold(
      appBar: AppBar(title: Text(localized(deck.title, lang))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: deck.cards.isEmpty
              ? _EmptyMySigns(isMine: isMine)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            Text(deck.icon, style: const TextStyle(fontSize: 34)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(context.t('{n} signs', {'n': deck.cards.length}), style: theme.textTheme.titleMedium),
                                Text(
                                  context.t('{known} known · {mastered} mastered · {fresh} new', {
                                    'known': counts[SignStatus.known] ?? 0,
                                    'mastered': counts[SignStatus.mastered] ?? 0,
                                    'fresh': counts[SignStatus.fresh] ?? 0,
                                  }),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ]),
                            ),
                            Text('${(mastery * 100).round()}%', style: theme.textTheme.titleLarge),
                          ]),
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(value: mastery, minHeight: 8),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            icon: const Icon(Icons.swipe),
                            label: Text(context.t('Study this deck')),
                            onPressed: () => openSession(
                              context,
                              () => session.start(deckIds: {deck.id}) || session.startExtra(deckIds: {deck.id}),
                              emptyMessage: context.t('All signs in this deck are scheduled for later.'),
                            ),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (final c in deck.cards) ...[SignTile(card: c), const SizedBox(height: 8)],
                  ],
                ),
        ),
      ),
    );
  }
}

class _EmptyMySigns extends StatelessWidget {
  const _EmptyMySigns({required this.isMine});

  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.photo_camera_outlined, size: 56, color: theme.colorScheme.primary),
        const SizedBox(height: 12),
        Text(isMine ? context.t('No signs saved yet') : context.t('No signs'), style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
        if (isMine) ...[
          const SizedBox(height: 6),
          Text(
            context.t('Scan a sign on the street and save it here to study it like any other card.'),
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(context.t('Scan a sign')),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ScanPage())),
          ),
        ],
      ]),
    );
  }
}

/// Signs matching [query] in Korean (spaces ignored), romanization, or the
/// meaning in [lang] or English. Korean matches come first.
List<SignCard> searchSigns(List<SignCard> cards, String query, String lang) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  final qNoSpace = q.replaceAll(' ', '');
  int rank(SignCard c) {
    final ko = c.textKo.replaceAll(' ', '');
    if (ko == qNoSpace) return 0;
    if (ko.contains(qNoSpace)) return 1;
    if (c.romanization.replaceAll(' ', '').toLowerCase().contains(qNoSpace)) return 2;
    final meanings = [localized(c.meaning, lang), c.meaning['en'] ?? ''].map((m) => m.toLowerCase());
    if (meanings.any((m) => m.contains(q))) return 3;
    return -1;
  }

  final hits = [for (final c in cards) (c, rank(c))].where((e) => e.$2 >= 0).toList()
    ..sort((a, b) => a.$2 != b.$2 ? a.$2.compareTo(b.$2) : a.$1.textKo.length.compareTo(b.$1.textKo.length));
  return [for (final e in hits) e.$1];
}
