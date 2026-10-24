import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/study_stats.dart';
import '../../l10n/strings.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../screens/study_plan_sheet.dart';
import 'sign_collection.dart' show CollectionPalette;

/// One difficulty's signs and how far the learner has come with them.
class DifficultyStats {
  const DifficultyStats(this.difficulty, this.cards, this.understood);

  final SignDifficulty difficulty;
  final List<SignCard> cards;

  /// Signs whose last answer was "아는 간판".
  final int understood;

  double get share => cards.isEmpty ? 0 : understood / cards.length;
}

/// Every sign (the app's and the learner's own) by difficulty, from the
/// real progress.
final difficultyStatsProvider = Provider<List<DifficultyStats>>((ref) {
  final cards = ref.watch(allCardsProvider);
  final levels = ref.watch(cardLevelsProvider);
  final progress = ref.watch(progressProvider);
  return [
    for (final d in SignDifficulty.values)
      () {
        final mine = [for (final c in cards) if (SignDifficulty.ofLevel(levels[c.id] ?? c.level) == d) c];
        return DifficultyStats(d, mine, mine.where((c) => markedKnown(progress.of(c.id))).length);
      }(),
  ];
});

/// The difficulty's name and what kind of signs it holds (l10n keys).
(String, String) difficultyWords(SignDifficulty d) => switch (d) {
      SignDifficulty.easy => ('Easy', 'Basic words: toilet, entrance, exit, open'),
      SignDifficulty.medium => ('Medium', 'Everyday phrases: menus, ordering, how to use a place'),
      SignDifficulty.hard => ('Hard', 'Long notices, compound phrases, cautions'),
    };

/// Signs by difficulty on the study tab: for each, the signs there, those
/// marked "아는 간판", the share of them, and a focused study of them.
class DifficultyLibrary extends ConsumerWidget {
  const DifficultyLibrary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = CollectionPalette.of(context);
    final theme = Theme.of(context);
    final stats = ref.watch(difficultyStatsProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.signal_cellular_alt_rounded, color: p.accent, size: 24),
        const SizedBox(width: 10),
        Expanded(
          child: Text(context.t('By difficulty'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
        ),
      ]),
      const SizedBox(height: 4),
      Text(context.t("The share of signs you marked \"I know it\". You can change a sign's difficulty on its page."),
          style: theme.textTheme.bodySmall?.copyWith(color: p.muted)),
      const SizedBox(height: 10),
      for (final s in stats) Padding(padding: const EdgeInsets.only(bottom: 12), child: _DifficultyCard(stats: s, p: p)),
    ]);
  }
}

class _DifficultyCard extends StatelessWidget {
  const _DifficultyCard({required this.stats, required this.p});

  final DifficultyStats stats;
  final CollectionPalette p;

  static const _colors = {
    SignDifficulty.easy: Color(0xFF4EDB68),
    SignDifficulty.medium: Color(0xFFF6C744),
    SignDifficulty.hard: Color(0xFFF2615B),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (name, about) = difficultyWords(stats.difficulty);
    final color = _colors[stats.difficulty]!;
    final total = stats.cards.length;
    return Container(
      key: ValueKey('difficulty-${stats.difficulty.name}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.signal_cellular_alt_rounded, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.t(name), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
              Text(context.t(about), style: theme.textTheme.bodySmall?.copyWith(color: p.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _Figure(label: context.t('Signs'), value: '$total', p: p)),
          Expanded(child: _Figure(label: context.t('Marked "I know it"'), value: '${stats.understood}', p: p)),
          Expanded(child: _Figure(label: context.t('Known share'), value: '${(stats.share * 100).round()}%', p: p, accent: true)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: stats.share, minHeight: 6, color: p.accent, backgroundColor: p.track),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            key: ValueKey('focus-${stats.difficulty.name}'),
            style: OutlinedButton.styleFrom(foregroundColor: p.text, side: BorderSide(color: p.accent.withValues(alpha: .7))),
            onPressed: total == 0
                ? null
                : () => showStudyPlanSheet(context, cards: stats.cards, title: context.t('Focus on {name}', {'name': context.t(name)})),
            icon: Icon(Icons.local_fire_department_rounded, color: p.accent, size: 20),
            label: Text(context.t('Focused study')),
          ),
        ),
      ]),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, required this.p, this.accent = false});

  final String label;
  final String value;
  final CollectionPalette p;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
            color: accent ? p.accent : p.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          )),
      Text(label, maxLines: 2, style: theme.textTheme.labelSmall?.copyWith(color: p.muted)),
    ]);
  }
}
