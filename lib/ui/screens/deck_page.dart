import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/my_signs_repository.dart';
import '../../models/deck.dart';
import '../../models/sign_card.dart';
import '../../scan/scan_page.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../theme.dart';
import '../widgets/sign_collection.dart' show categoryLook;
import '../widgets/sign_info.dart';
import '../widgets/sign_tile.dart';
import 'home_screen.dart';

/// Studies the deck [deckId]: its signs due now, else a few more of them;
/// says so when every one is scheduled for later. The deck page's button
/// and the categories' quick study both start here.
void startDeckStudy(BuildContext context, WidgetRef ref, String deckId) {
  final session = ref.read(sessionProvider.notifier);
  openSession(
    context,
    () => session.start(deckIds: {deckId}) || session.startExtra(deckIds: {deckId}),
    emptyMessage: context.t('All signs in this deck are scheduled for later.'),
  );
}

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
    final isMine = deck.id == MySignsRepository.deckId;

    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final look = categoryLook[deck.id];
    final title = theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: DecoratedBox(
        decoration: AppTheme.page(scheme),
        child: SafeArea(
          bottom: false,
          child: Column(children: [
            // Back and the category's name.
            SizedBox(
              height: kToolbarHeight,
              child: Row(children: [
                const SizedBox(width: 4),
                const BackButton(),
                const SizedBox(width: 4),
                Expanded(child: Text(localized(deck.title, lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: title)),
              ]),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: deck.cards.isEmpty
                      ? _EmptyMySigns(isMine: isMine)
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                          children: [
                            Container(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                              decoration: BoxDecoration(
                                gradient: dark
                                    ? const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [Color(0xFF16261A), Color(0xFF0F1712), Color(0xFF0C120E)],
                                      )
                                    : null,
                                color: dark ? null : scheme.surfaceContainerLowest,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: scheme.primary.withValues(alpha: dark ? .45 : .5), width: 1.3),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Row(children: [
                                  // The category's own icon and colour.
                                  Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: (look?.$2 ?? scheme.primary).withValues(alpha: .16),
                                      border: Border.all(color: scheme.primary.withValues(alpha: .5), width: 1.5),
                                    ),
                                    child: look != null
                                        ? Icon(look.$1, size: 32, color: look.$2)
                                        : Center(child: Text(deck.icon, style: const TextStyle(fontSize: 30))),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(context.tn(deck.cards.length, '{n} sign', '{n} signs'),
                                          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                                      const SizedBox(height: 2),
                                      Text(
                                        context.t('{known} known · {mastered} mastered · {fresh} new', {
                                          'known': counts[SignStatus.known] ?? 0,
                                          'mastered': counts[SignStatus.mastered] ?? 0,
                                          'fresh': counts[SignStatus.fresh] ?? 0,
                                        }),
                                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                                      ),
                                    ]),
                                  ),
                                  const SizedBox(width: 8),
                                  Text('${(mastery * 100).round()}%',
                                      style: theme.textTheme.headlineMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w900)),
                                ]),
                                const SizedBox(height: 14),
                                // How much of the deck is known, in the accent.
                                Container(
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: scheme.onSurface.withValues(alpha: .1),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: mastery.clamp(0.0, 1.0),
                                    heightFactor: 1,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                            colors: dark ? const [AppTheme.limeDeep, AppTheme.lime] : [scheme.primary, scheme.primary]),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Divider(height: 1, color: scheme.onSurface.withValues(alpha: .08)),
                                const SizedBox(height: 16),
                                _StudyButton(onPressed: () => startDeckStudy(context, ref, deck.id)),
                              ]),
                            ),
                            const SizedBox(height: 16),
                            for (final c in deck.cards) ...[SignTile(card: c), const SizedBox(height: 10)],
                          ],
                        ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// "Study this deck": a wide lime button with the swipe icon and a chevron.
class _StudyButton extends StatelessWidget {
  const _StudyButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = scheme.onPrimary;
    final radius = BorderRadius.circular(99);
    return Material(
      color: Colors.transparent,
      child: Ink(
        height: 56,
        decoration: BoxDecoration(gradient: AppTheme.actionGradient(scheme), borderRadius: radius),
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Row(children: [
            const SizedBox(width: 48),
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.swipe_rounded, color: fg, size: 26),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(context.t('Study this deck'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: fg, fontWeight: FontWeight.w900)),
                ),
              ]),
            ),
            SizedBox(width: 48, child: Icon(Icons.chevron_right_rounded, color: fg, size: 28)),
          ]),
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
