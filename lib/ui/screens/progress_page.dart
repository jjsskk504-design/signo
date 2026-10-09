import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/progress_repository.dart' show dayKey;
import '../../domain/study_log.dart';
import '../../l10n/strings.dart';
import '../../state/providers.dart';

/// Today's mission, level and the last seven days, from the real record.
class MissionStats {
  const MissionStats({
    required this.today,
    required this.streak,
    required this.bestStreak,
    required this.level,
    required this.totalXp,
    required this.week,
    required this.weekXp,
    required this.log,
  });

  final int today;
  final int streak;
  final int bestStreak;
  final Level level;
  final int totalXp;

  /// Words studied on each of the last 7 days, oldest first, with the day.
  final List<(DateTime, int)> week;
  final int weekXp;
  final StudyLog log;

  bool get missionDone => today >= StudyLog.missionGoal;
}

final missionStatsProvider = Provider<MissionStats>((ref) {
  final p = ref.watch(progressProvider);
  final now = ref.watch(clockProvider)();
  final log = p.log;
  final start = DateTime(now.year, now.month, now.day);
  final week = [
    for (var i = 6; i >= 0; i--) (DateTime(start.year, start.month, start.day - i), log.countOn(dayKey(DateTime(start.year, start.month, start.day - i)))),
  ];
  final weekXp = [for (final (d, _) in week) log.xp[dayKey(d)] ?? 0].fold(0, (a, b) => a + b);
  return MissionStats(
    today: log.countOn(dayKey(now)),
    streak: computeStreak(p.studyDays, now),
    bestStreak: bestStreak(p.studyDays),
    level: Level.of(log.totalXp),
    totalXp: log.totalXp,
    week: week,
    weekXp: weekXp,
    log: log,
  );
});

/// The longest run of consecutive study days ever.
int bestStreak(Set<String> days) {
  final sorted = days.map(DateTime.parse).toList()..sort();
  var best = 0, run = 0;
  DateTime? prev;
  for (final d in sorted) {
    run = prev != null && DateTime(prev.year, prev.month, prev.day + 1) == d ? run + 1 : 1;
    best = max(best, run);
    prev = d;
  }
  return best;
}

/// Home's "today's mission" card: progress toward 20 signs, streak and
/// level. Opens the full record.
class MissionCard extends ConsumerWidget {
  const MissionCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(missionStatsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('mission-card'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProgressPage())),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text(s.missionDone ? '🎉' : '🎯', style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.missionDone ? context.t('Mission complete!') : context.t("Today's mission: {n} signs", {'n': StudyLog.missionGoal}),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text('${min(s.today, StudyLog.missionGoal)}/${StudyLog.missionGoal}', style: theme.textTheme.titleMedium),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: min(1, s.today / StudyLog.missionGoal), minHeight: 10),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: Wrap(spacing: 8, runSpacing: 6, children: [
                  _Pill(icon: Icons.local_fire_department, color: const Color(0xFFFF6A3D), text: context.tn(s.streak, '{n} day streak', '{n} day streak')),
                  _Pill(icon: Icons.military_tech, color: scheme.primary, text: context.t('Lv {n}', {'n': s.level.number})),
                ]),
              ),
              Text(context.t('Record'), style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary)),
              Icon(Icons.chevron_right, color: scheme.primary),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(color: scheme.surfaceContainerHigh, shape: const StadiumBorder()),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// The learning record: level and experience, today's mission, streaks,
/// the last 7 days and badges.
class ProgressPage extends ConsumerWidget {
  const ProgressPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(missionStatsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = Localizations.localeOf(context).languageCode;
    final weekTotal = s.week.fold(0, (a, d) => a + d.$2);

    return Scaffold(
      appBar: AppBar(title: Text(context.t('My record'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Text(context.t('Level {n}', {'n': s.level.number}), style: theme.textTheme.headlineSmall),
                    const Spacer(),
                    Text(context.t('{n} XP', {'n': s.totalXp}), style: theme.textTheme.titleMedium),
                  ]),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(value: s.level.progress, minHeight: 10),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.t('{n} XP to level {next}', {'n': s.level.xpForLevel - s.level.xpIntoLevel, 'next': s.level.number + 1}),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  Text(context.t('+{xp} XP for each new sign a day, +{bonus} XP for the daily mission.',
                      {'xp': StudyLog.xpPerWord, 'bonus': StudyLog.missionBonus}),
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            const MissionCard(),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _Stat(label: context.t('Current streak'), value: context.tn(s.streak, '{n} day', '{n} days'))),
              const SizedBox(width: 8),
              Expanded(child: _Stat(label: context.t('Best streak'), value: context.tn(s.bestStreak, '{n} day', '{n} days'))),
              const SizedBox(width: 8),
              Expanded(child: _Stat(label: context.t('Signs studied'), value: '${s.log.everStudied.length}')),
            ]),
            const SizedBox(height: 20),
            Text(context.t('This week'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(context.t('{n} signs · {xp} XP in the last 7 days', {'n': weekTotal, 'xp': s.weekXp}), style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
                child: SizedBox(height: 170, child: _WeekChart(week: s.week, lang: lang)),
              ),
            ),
            const SizedBox(height: 20),
            Text(context.t('Badges'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: .82,
              children: [for (final b in StudyBadge.all) BadgeTile(badge: b, earnedOn: s.log.badges[b.id])],
            ),
          ]),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(children: [
          FittedBox(child: Text(value, style: theme.textTheme.titleLarge)),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        ]),
      ),
    );
  }
}

/// Bars for the signs studied on each of the last 7 days, with the mission
/// goal as a dashed line.
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.week, required this.lang});

  final List<(DateTime, int)> week;
  final String lang;

  static const _weekdays = {
    'ko': ['월', '화', '수', '목', '금', '토', '일'],
    'ja': ['月', '火', '水', '木', '金', '土', '日'],
    'zh': ['一', '二', '三', '四', '五', '六', '日'],
    'vi': ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'],
    'en': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final names = _weekdays[lang] ?? _weekdays['en']!;
    final top = max(StudyLog.missionGoal, week.map((d) => d.$2).fold(0, max)).toDouble();
    return LayoutBuilder(builder: (context, c) {
      final barArea = c.maxHeight - 40;
      final goalY = barArea * (1 - StudyLog.missionGoal / top) + 18;
      return Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          top: goalY,
          child: Row(children: [
            Expanded(child: CustomPaint(size: const Size(double.infinity, 1), painter: _Dash(scheme.outline))),
            const SizedBox(width: 4),
            Text('${StudyLog.missionGoal}', style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline)),
          ]),
        ),
        // Room on the right for the goal line's label.
        Padding(
          padding: const EdgeInsets.only(right: 22),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (day, n) in week)
            Expanded(
              child: Semantics(
                label: '${names[day.weekday - 1]} $n',
                excludeSemantics: true,
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('$n', style: theme.textTheme.labelSmall),
                  const SizedBox(height: 2),
                  Container(
                    height: max(3, barArea * n / top),
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: n >= StudyLog.missionGoal ? scheme.primary : scheme.primary.withValues(alpha: .45),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(names[day.weekday - 1], style: theme.textTheme.labelSmall),
                ]),
              ),
            ),
          ]),
        ),
      ]);
    });
  }
}

class _Dash extends CustomPainter {
  _Dash(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(min(x + 4, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_Dash old) => old.color != color;
}

/// One badge: its emblem when earned (with the day), greyed out with how
/// to earn it otherwise.
class BadgeTile extends StatelessWidget {
  const BadgeTile({super.key, required this.badge, this.earnedOn});

  final StudyBadge badge;
  final String? earnedOn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final earned = earnedOn != null;
    return Card(
      color: earned ? theme.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Opacity(opacity: earned ? 1 : .3, child: Text(badge.icon, style: const TextStyle(fontSize: 30))),
          const SizedBox(height: 4),
          Text(context.t(badge.title), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          // The hint takes whatever room is left, so long translations
          // never overflow the tile.
          Flexible(
            child: Text(
              earned ? earnedOn! : context.t(badge.hint),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ]),
      ),
    );
  }
}
