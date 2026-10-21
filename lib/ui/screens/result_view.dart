import 'package:flutter/material.dart';
import '../../domain/review_when.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../theme.dart';
import '../widgets/sign_tile.dart';

/// SCR-05: session summary (FR-SWP-11).
class ResultView extends ConsumerWidget {
  const ResultView({super.key, required this.session});

  final SessionState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progress = ref.watch(progressProvider);
    final missed = session.missedCards;
    final known = session.knownCount;
    final total = known + session.unknownCount;
    final streak = ref.watch(homeStatsProvider.select((s) => s.streak));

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
                Text(known == total ? '🎉' : '👏', textAlign: TextAlign.center, style: const TextStyle(fontSize: 56)),
                const SizedBox(height: 4),
                Text(
                  known == total ? context.t('Perfect!') : context.t('Nice work!'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (streak > 0) ...[
                  const SizedBox(height: 6),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.local_fire_department, color: Color(0xFFFF6A3D), size: 20),
                    const SizedBox(width: 4),
                    Text(context.t('{n} day streak', {'n': streak}), style: theme.textTheme.titleSmall),
                  ]),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: _Stat(label: context.t('Knew'), value: '$known', color: AppTheme.known)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Stat(label: context.t('To review'), value: '${session.unknownCount}', color: AppTheme.unknown),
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
                  for (final card in missed) ...[SignTile(card: card), const SizedBox(height: 8)],
                ],
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () {
                    // Today's study first; once that is done, more new signs
                    // as on home ("Learn more signs").
                    final sessions = ref.read(sessionProvider.notifier);
                    if (sessions.start() || sessions.startExtra()) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t("You've studied every sign for now."))));
                    Navigator.of(context).pop();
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
    final when = reviewWhen(due, now);
    return switch (when.unit) {
      ReviewUnit.now => context.t('now'),
      ReviewUnit.minutes => context.t('in {n} min', {'n': when.n}),
      ReviewUnit.hours => context.t('in {n} h', {'n': when.n}),
      ReviewUnit.days => when.n == 1 ? context.t('tomorrow') : context.t('in {n} days', {'n': when.n}),
    };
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
        borderRadius: BorderRadius.circular(22),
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
