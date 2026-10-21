import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/study_log.dart';
import '../../l10n/strings.dart';
import '../../models/deck.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../widgets/photo_image.dart';
import '../widgets/sign_collection.dart';
import 'collected_page.dart';
import 'deck_page.dart';
import 'progress_page.dart';

/// Under today's sign on the home tab: today's goal (the daily mission),
/// the study streak, the level and the signs collected, side by side in
/// one dark panel. The first three open the study record, the last the
/// list of collected signs.
class HomeFigures extends ConsumerWidget {
  const HomeFigures({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(missionStatsProvider);
    final collected = ref.watch(collectionProvider).collected;
    final scheme = Theme.of(context).colorScheme;
    final goal = StudyLog.missionGoal;
    final today = s.today.clamp(0, goal);
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    final divider = VerticalDivider(width: 1, thickness: 1, indent: 14, endIndent: 14, color: scheme.onSurface.withValues(alpha: .1));
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: scheme.onSurface.withValues(alpha: .1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: _Stat(
              key: const ValueKey('stat-goal'),
              icon: Icons.track_changes_rounded,
              color: scheme.primary,
              label: context.t("Today's goal"),
              value: _count(context, goal),
              progress: today / goal,
              caption: '$today/$goal',
              onTap: () => open(const ProgressPage()),
            ),
          ),
          divider,
          Expanded(
            child: _Stat(
              key: const ValueKey('stat-streak'),
              // The flame is lit once today's study has started.
              icon: Icons.local_fire_department_rounded,
              color: s.today > 0 ? flame : scheme.onSurfaceVariant,
              label: context.t('Study streak'),
              value: context.tn(s.streak, '{n} day', '{n} days'),
              onTap: () => open(const ProgressPage()),
            ),
          ),
          divider,
          Expanded(
            child: _Stat(
              key: const ValueKey('stat-level'),
              icon: Icons.workspace_premium_rounded,
              color: const Color(0xFFF5C518),
              label: context.t('Current level'),
              value: context.t('Lv {n}', {'n': s.level.number}),
              progress: s.level.progress,
              caption: '${s.level.xpIntoLevel} / ${s.level.xpForLevel} XP',
              onTap: () => open(const ProgressPage()),
            ),
          ),
          divider,
          Expanded(
            child: _Stat(
              key: const ValueKey('stat-collected'),
              icon: Icons.layers_rounded,
              color: scheme.primary,
              label: context.t('Signs collected'),
              value: _count(context, collected),
              more: true,
              onTap: () => open(const CollectedPage()),
            ),
          ),
        ]),
      ),
    );
  }
}

/// A count of signs, short: "20개", "20枚", "20 signs", "1 sign".
String _count(BuildContext context, int n) {
  final cjk = const {'ko', 'ja', 'zh'}.contains(context.lang.split('-').first);
  return '$n${cjk ? '' : ' '}${n == 1 ? context.t('sign') : context.t('signs')}';
}

/// One figure of [HomeFigures]: an icon in a soft round and a label, the
/// value, and a bar with a caption when there is progress to show.
class _Stat extends StatelessWidget {
  const _Stat({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.onTap,
    this.progress,
    this.caption,
    this.more = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final VoidCallback onTap;
  final double? progress;
  final String? caption;

  /// A chevron after the value: this one opens a list.
  final bool more;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final progress = this.progress;
    final caption = this.caption;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 8, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Icon and label shrink together on a narrow phone, never wrap.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: .15)),
                child: Icon(icon, size: 17, color: color),
              ),
              const SizedBox(width: 6),
              Text(label, maxLines: 1, style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(value,
                  maxLines: 1,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )),
              if (more) Icon(Icons.chevron_right_rounded, size: 20, color: scheme.onSurfaceVariant),
            ]),
          ),
          if (progress != null) ...[
            const SizedBox(height: 8),
            Container(
              height: 5,
              decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(99)),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                heightFactor: 1,
                child: DecoratedBox(decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(99))),
              ),
            ),
          ],
          if (caption != null) ...[
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(caption, maxLines: 1, style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Categories to study next, as a row of photo cards: those with the most
/// still to collect first, finished ones last. Each opens its category;
/// "See all" goes to the study tab.
class RecommendedCategories extends ConsumerWidget {
  const RecommendedCategories({super.key, required this.decks, required this.onSeeAll});

  final List<Deck> decks;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(collectionProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    double share(Deck d) => d.cards.isEmpty ? 1 : (c.perDeck[d.id] ?? 0) / d.cards.length;
    // A stable sort: categories as far along keep their usual order.
    final order = [...decks.indexed]..sort((a, b) {
        final byShare = share(a.$2).compareTo(share(b.$2));
        return byShare != 0 ? byShare : a.$1.compareTo(b.$1);
      });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(context.t('Recommended categories'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        TextButton(
          key: const ValueKey('categories-see-all'),
          style: TextButton.styleFrom(foregroundColor: scheme.onSurfaceVariant),
          onPressed: onSeeAll,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(context.t('See all')),
            const SizedBox(width: 2),
            const Icon(Icons.chevron_right_rounded, size: 20),
          ]),
        ),
      ]),
      const SizedBox(height: 6),
      SizedBox(
        height: 172,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: order.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, i) => _CategoryTile(deck: order[i].$2, collected: c.perDeck[order[i].$2.id] ?? 0),
        ),
      ),
    ]);
  }
}

class _CategoryTile extends ConsumerWidget {
  const _CategoryTile({required this.deck, required this.collected});

  final Deck deck;
  final int collected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final look = categoryLook[deck.id];
    final color = look?.$2 ?? scheme.primary;
    final photoCard = deck.cards.where((c) => c.id == look?.$3 && c.photo != null).firstOrNull ??
        deck.cards.where((c) => c.photo != null).firstOrNull;
    final photo = photoCard == null ? null : ref.watch(photoProvider(photoCard.photo!));
    return SizedBox(
      width: 152,
      child: Material(
        color: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: scheme.onSurface.withValues(alpha: .1)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('recommended-${deck.id}'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DeckPage(deckId: deck.id))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: photo != null
                  ? PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 320)
                  : ColoredBox(color: color.withValues(alpha: .15), child: Icon(look?.$1 ?? Icons.style, color: color, size: 36)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: color.withValues(alpha: .18), borderRadius: BorderRadius.circular(10)),
                  child: Icon(look?.$1 ?? Icons.style, color: color, size: 20),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(localized(deck.title, lang),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                    Text(context.tn(collected, '{n} sign', '{n} signs'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
