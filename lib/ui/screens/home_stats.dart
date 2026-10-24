import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../widgets/sign_collection.dart';
import 'collected_page.dart';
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
    final goal = s.goal;
    final today = s.today.clamp(0, goal);
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    final divider = VerticalDivider(width: 1, thickness: 1, indent: 14, endIndent: 14, color: scheme.onSurface.withValues(alpha: .1));
    final dark = scheme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: dark
            ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF14231A), Color(0xFF0C140F)])
            : null,
        color: dark ? null : scheme.surfaceContainerLowest,
        boxShadow: dark ? [BoxShadow(color: scheme.primary.withValues(alpha: .10), blurRadius: 16)] : null,
      ),
      child: Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: dark ? scheme.primary.withValues(alpha: .38) : scheme.onSurface.withValues(alpha: .1)),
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
        padding: const EdgeInsets.fromLTRB(12, 14, 10, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Icon and label shrink together on a narrow phone, never wrap.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: .18)),
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(width: 7),
              Text(label, maxLines: 1, style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(value,
                  maxLines: 1,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )),
              if (more) Icon(Icons.chevron_right_rounded, size: 20, color: scheme.onSurfaceVariant),
            ]),
          ),
          if (progress != null) ...[
            const SizedBox(height: 10),
            Container(
              height: 6,
              decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
              alignment: Alignment.centerLeft,
              // Nothing filled at 0.
              child: progress <= 0
                  ? null
                  : FractionallySizedBox(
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
