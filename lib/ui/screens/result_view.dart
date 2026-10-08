import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../widgets/signboard.dart';

/// SCR-05: session summary (FR-SWP-11).
class ResultView extends ConsumerWidget {
  const ResultView({super.key, required this.session});

  final SessionState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final progress = ref.watch(progressProvider);
    final missed = session.missedCards;
    final known = session.knownCount;
    final total = known + session.unknownCount;

    // Earliest upcoming review among the cards studied in this session.
    final nextDue = session.firstAnswers
        .map((r) => progress.of(r.card.id).dueAt)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(context.t('Session complete')),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  known == total ? '🎉 Perfect!' : '👏 Nice work!',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: _Stat(label: context.t('Knew'), value: '$known', color: const Color(0xFF2E9E5B))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Stat(label: context.t('To review'), value: '${session.unknownCount}', color: const Color(0xFFEF6C00)),
                    ),
                  ],
                ),
                if (nextDue != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    context.t('Next review {when}', {'when': _relative(context, nextDue, ref.read(clockProvider)())}),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                ],
                if (missed.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(context.t('Signs to review'), style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final card in missed) _MissedTile(card: card, lang: lang),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () {
                    final started = ref.read(sessionProvider.notifier).start();
                    if (!started) Navigator.of(context).pop();
                  },
                  child: Text(context.t('Keep going')),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(context.t('Back to home')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _relative(BuildContext context, DateTime due, DateTime now) {
    final d = due.difference(now);
    if (d.inMinutes < 1) return context.t('now');
    if (d.inMinutes < 60) return context.t('in {n} min', {'n': d.inMinutes});
    if (d.inHours < 24) return context.t('in {n} h', {'n': d.inHours});
    final days = d.inHours ~/ 24;
    return days == 1 ? context.t('tomorrow') : context.t('in {n} days', {'n': days});
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(value, style: theme.textTheme.displaySmall?.copyWith(color: color, fontWeight: FontWeight.w800)),
          Text(label, style: theme.textTheme.titleSmall),
        ],
      ),
    );
  }
}

class _MissedTile extends StatelessWidget {
  const _MissedTile({required this.card, required this.lang});

  final SignCard card;
  final String lang;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          SizedBox(width: 96, height: 64, child: Signboard(card: card, compact: true)),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${card.textKo} · ${card.romanization}', style: Theme.of(context).textTheme.titleSmall),
                  Text(
                    localized(card.meaning, lang),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}
