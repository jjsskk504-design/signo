import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../domain/study_log.dart';
import '../../state/providers.dart';
import '../theme.dart';
import '../widgets/difficulty_library.dart';
import '../widgets/sign_collection.dart';
import 'community/community_page.dart';
import 'progress_page.dart';
import 'search_page.dart';
import 'settings_sheet.dart';

/// The study tab: the sign collection by category (FR-DECK-03), with search.
class StudyTab extends ConsumerWidget {
  const StudyTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decks = ref.watch(decksProvider);
    final theme = Theme.of(context);
    // Like the home tab: the page ground inside the scaffold, with the tab's
    // own top row on it.
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: DecoratedBox(
        decoration: AppTheme.page(theme.colorScheme),
        child: SafeArea(
          bottom: false,
          child: Column(children: [
            SizedBox(
              height: kToolbarHeight,
              child: Row(children: [
                const SizedBox(width: 16),
                Expanded(child: Text(context.t('Study'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                IconButton(
                  tooltip: context.t('Search signs'),
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchPage())),
                ),
                const SizedBox(width: 4),
              ]),
            ),
            Expanded(
              child: decks.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('${context.t('Could not load signs.')}\n$e', textAlign: TextAlign.center)),
                data: (decks) => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                      SignCollection(decks: decks),
                      const SizedBox(height: 26),
                      const DifficultyLibrary(),
                    ]),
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

/// The profile tab: the learner's level, grade and XP, today's mission with
/// the streak and how far the next level is, then the study record, the
/// community and the settings as cards.
class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(missionStatsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: DecoratedBox(
        decoration: AppTheme.page(scheme),
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              // Room under the last card for the tab bar.
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 110), children: [
                Row(children: [
                  Expanded(child: Text(context.t('Profile'), style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900))),
                  SizedBox.square(
                    dimension: 48,
                    child: IconButton(
                      tooltip: context.t('Settings'),
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.onSurface.withValues(alpha: .04),
                        side: BorderSide(color: scheme.onSurface.withValues(alpha: .15)),
                      ),
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: () => showSettingsSheet(context),
                    ),
                  ),
                ]),
                const SizedBox(height: 18),
                _Identity(level: s.level, xp: s.totalXp),
                const SizedBox(height: 20),
                _ProfileMission(stats: s, onTap: () => open(const ProgressPage())),
                const SizedBox(height: 14),
                _ProfileLink(
                  key: const ValueKey('profile-record'),
                  icon: Icons.bar_chart_rounded,
                  art: Icons.signal_cellular_alt_rounded,
                  title: context.t('My record'),
                  subtitle: context.t('See how your study is going so far.'),
                  onTap: () => open(const ProgressPage()),
                ),
                const SizedBox(height: 12),
                _ProfileLink(
                  key: const ValueKey('profile-community'),
                  icon: Icons.groups_rounded,
                  art: Icons.forum_rounded,
                  title: context.t('Community'),
                  subtitle: context.t('Share signs with other learners.'),
                  onTap: () => open(const CommunityPage()),
                ),
                const SizedBox(height: 12),
                _ProfileLink(
                  key: const ValueKey('profile-settings'),
                  icon: Icons.settings_rounded,
                  art: Icons.settings_rounded,
                  title: context.t('Settings'),
                  subtitle: context.t('Manage how the app works.'),
                  onTap: () => showSettingsSheet(context),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A grade for the level, so the level reads as a stage of learning.
String _grade(BuildContext context, int level) => context.t(switch (level) {
      <= 2 => 'Beginner',
      <= 5 => 'Growing learner',
      <= 9 => 'Skilled reader',
      _ => 'Sign master',
    });

/// The learner: a glowing ring with the avatar, the level with its grade,
/// the total XP and a bar towards the next level.
class _Identity extends StatelessWidget {
  const _Identity({required this.level, required this.xp});

  /// The level, with how far into it the learner is (as home shows it).
  final Level level;

  /// All the XP earned.
  final int xp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(children: [
      Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.primary.withValues(alpha: .08),
          border: Border.all(color: scheme.primary, width: 2.5),
          boxShadow: [BoxShadow(color: scheme.primary.withValues(alpha: .3), blurRadius: 22)],
        ),
        child: Icon(Icons.person_rounded, size: 54, color: scheme.primary),
      ),
      const SizedBox(width: 18),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(context.t('Level {n}', {'n': level.number}), style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, height: 1.2)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: ShapeDecoration(
                color: scheme.primary.withValues(alpha: .1),
                shape: StadiumBorder(side: BorderSide(color: scheme.primary.withValues(alpha: .7), width: 1.3)),
              ),
              child: Text(_grade(context, level.number),
                  style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800, height: 1.3)),
            ),
          ]),
          const SizedBox(height: 4),
          // The XP, and on the right the level with what the next one needs.
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(context.t('{n} XP', {'n': xp}), style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(context.t('Lv {n}', {'n': level.number}), style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(context.t('Next level in {n} XP', {'n': level.xpForLevel - level.xpIntoLevel}),
                      maxLines: 1, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          _LimeBar(value: level.progress, height: 10),
          const SizedBox(height: 6),
          Text('${level.xpIntoLevel} / ${level.xpForLevel} XP', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        ]),
      ),
    ]);
  }
}

/// A rounded bar filled in the lime gradient (the primary colour in light
/// mode).
class _LimeBar extends StatelessWidget {
  const _LimeBar({required this.value, this.height = 12});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
      height: height,
      decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: .1), borderRadius: BorderRadius.circular(99)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: value.clamp(0.0, 1.0),
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: dark ? const [AppTheme.limeDeep, AppTheme.lime] : [scheme.primary, scheme.primary]),
            borderRadius: BorderRadius.circular(99),
            boxShadow: [if (dark) BoxShadow(color: scheme.primary.withValues(alpha: .35), blurRadius: 8)],
          ),
        ),
      ),
    );
  }
}

/// Today's mission as the big card: the goal and a line, the day's count
/// over the goal, a lime bar, then the streak and the level with the XP
/// still needed for the next one. Opens the study record.
class _ProfileMission extends StatelessWidget {
  const _ProfileMission({required this.stats, required this.onTap});

  final MissionStats stats;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final goal = stats.goal;
    final today = stats.today.clamp(0, goal);
    final level = stats.level;
    final radius = BorderRadius.circular(26);
    Widget bubble(IconData icon, Color color) => Container(
          width: MediaQuery.sizeOf(context).width < 440 ? 38 : 46,
          height: MediaQuery.sizeOf(context).width < 440 ? 38 : 46,
          decoration: BoxDecoration(color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: color, size: 26),
        );
    final lit = stats.today > 0;
    // A phone: no picture behind the count and no chevron in the bottom row
    // (the whole card opens the record), so the words keep their room.
    final narrow = MediaQuery.sizeOf(context).width < 440;
    // The glow sits outside the card, so the ink layer does not cut it into
    // a square.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [if (dark) BoxShadow(color: scheme.primary.withValues(alpha: .12), blurRadius: 26)],
      ),
      child: Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: dark
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF17291B), Color(0xFF0F1913), Color(0xFF0C130F)],
                )
              : null,
          color: dark ? null : scheme.surfaceContainerLowest,
          borderRadius: radius,
          border: Border.all(color: scheme.primary.withValues(alpha: .55), width: 1.4),
        ),
        child: InkWell(
          key: const ValueKey('profile-mission'),
          borderRadius: radius,
          onTap: onTap,
          child: Stack(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 14, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 58,
                    height: 58,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: .06),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: scheme.onSurface.withValues(alpha: .1)),
                    ),
                    child: Text(stats.missionDone ? '🎉' : '🎯', style: const TextStyle(fontSize: 32, height: 1.1)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        stats.missionDone ? context.t('Mission complete!') : context.t("Today's mission: {n} signs", {'n': goal}),
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, height: 1.3),
                      ),
                      const SizedBox(height: 2),
                      Text(context.t('Study signs every day and level up!'),
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.4)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: '$today', style: TextStyle(color: scheme.primary)),
                    TextSpan(text: '/$goal'),
                  ]),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      )),
                  if (!narrow) ...[const SizedBox(width: 10), _Chevron()],
                ]),
                const SizedBox(height: 16),
                _LimeBar(value: today / goal),
                const SizedBox(height: 16),
                IntrinsicHeight(
                  child: Row(children: [
                    Expanded(
                      child: Row(children: [
                        // The flame is lit once today's study has started.
                        bubble(Icons.local_fire_department_rounded, lit ? flame : scheme.onSurfaceVariant),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text(context.tn(stats.streak, '{n} day streak', '{n} day streak'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(color: lit ? flame : null, fontWeight: FontWeight.w900)),
                            Text(stats.streak > 0 ? context.t('Keeping it up!') : context.t('Start today to begin a streak.'),
                                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                          ]),
                        ),
                      ]),
                    ),
                    VerticalDivider(width: 20, thickness: 1, color: scheme.onSurface.withValues(alpha: .12)),
                    Expanded(
                      child: Row(children: [
                        bubble(Icons.workspace_premium_rounded, scheme.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text(context.t('Lv {n}', {'n': level.number}),
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
                            Text(context.t('Next level in {n} XP', {'n': level.xpForLevel - level.xpIntoLevel}),
                                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                          ]),
                        ),
                        if (!narrow) ...[const SizedBox(width: 4), _Chevron()],
                      ]),
                    ),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
      ),
    );
  }
}

/// The round chevron at the end of a card.
class _Chevron extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.onSurface.withValues(alpha: .04),
        border: Border.all(color: scheme.onSurface.withValues(alpha: .18)),
      ),
      child: Icon(Icons.chevron_right_rounded, color: scheme.onSurface),
    );
  }
}

/// A place to go from the profile: a lime icon in a soft square, the name
/// and a line, a faint picture of it, and a chevron.
class _ProfileLink extends StatelessWidget {
  const _ProfileLink(
      {super.key, required this.icon, required this.art, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;

  /// The large faint picture behind the chevron.
  final IconData art;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(24);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: dark
              ? const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0xFF121714), Color(0xFF131C16)],
                )
              : null,
          color: dark ? null : scheme.surfaceContainerLowest,
          borderRadius: radius,
          border: Border.all(color: scheme.onSurface.withValues(alpha: .1)),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Stack(children: [
            if (MediaQuery.sizeOf(context).width >= 440)
              Positioned(
              right: 62,
              top: 0,
              bottom: 0,
              child: ShaderMask(
                // The picture in a lime gradient, brighter at the top.
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [scheme.primary.withValues(alpha: .75), scheme.primary.withValues(alpha: .18)],
                ).createShader(r),
                blendMode: BlendMode.srcIn,
                child: Icon(art, size: 78, color: Colors.white),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Row(children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [scheme.primary.withValues(alpha: .22), scheme.primary.withValues(alpha: .08)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: scheme.primary.withValues(alpha: .25)),
                  ),
                  child: Icon(icon, color: scheme.primary, size: 32),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, height: 1.3)),
                    const SizedBox(height: 2),
                    Text(subtitle, maxLines: 2, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.4)),
                  ]),
                ),
                const SizedBox(width: 8),
                _Chevron(),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
