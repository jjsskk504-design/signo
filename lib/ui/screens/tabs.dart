import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../community/community_api.dart' show Profile;
import '../../community/community_state.dart';
import '../../community/profile.dart';
import '../../l10n/strings.dart';
import '../../domain/study_log.dart';
import '../../scan/scan_page.dart';
import '../../state/providers.dart';
import '../../state/wordbook.dart';
import '../theme.dart';
import '../widgets/difficulty_library.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/section_tabs.dart';
import '../widgets/sign_collection.dart';
import 'community/community_page.dart';
import 'community/delete_account_page.dart';
import 'profile_edit_page.dart';
import 'progress_page.dart';
import 'search_page.dart';
import 'settings_sheet.dart';
import 'wordbook_page.dart';

/// The study tab: the study / community tabs, the signs by difficulty with
/// 집중 학습, how today's and all study are going, reading a sign straight
/// away, the word book, then the sign collection by category (FR-DECK-03).
class StudyTab extends ConsumerWidget {
  const StudyTab({super.key, this.onCommunity});

  /// Opens the community tab.
  final VoidCallback? onCommunity;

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
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SectionHeader(
                  title: context.t('Study'),
                  community: false,
                  onSelect: (community) {
                    if (community) onCommunity?.call();
                  },
                  actions: [
                    HeaderButton(
                      icon: Icons.search_rounded,
                      tooltip: context.t('Search signs'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchPage())),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: decks.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('${context.t('Could not load signs.')}\n$e', textAlign: TextAlign.center)),
                data: (decks) => Center(
                  child: ConstrainedBox(
                    // Wider than the other tabs, for the category cards and their photos.
                    constraints: const BoxConstraints(maxWidth: 720),
                    // Room under the last card for the tab bar and its camera.
                    child: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 120), children: [
                      const DifficultyLibrary(framed: true),
                      const SizedBox(height: 26),
                      SignCollection(decks: decks, summary: false),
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

/// 학습 통계: today's signs, every sign studied so far and the streak, side
/// by side under a stopwatch; opens the study record.
class StudyStatsCard extends ConsumerWidget {
  const StudyStatsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(missionStatsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(24);
    Widget figure(Key key, String label, Widget value) => Expanded(
          child: Column(key: key, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: value),
          ]),
        );
    final big = theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()]);
    final rule = VerticalDivider(width: 28, thickness: 1, color: scheme.onSurface.withValues(alpha: .12));
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: dark ? const LinearGradient(colors: [Color(0xFF141A16), Color(0xFF111713)]) : null,
          color: dark ? null : scheme.surfaceContainerLowest,
          borderRadius: radius,
          border: Border.all(color: scheme.onSurface.withValues(alpha: .1)),
        ),
        child: InkWell(
          key: const ValueKey('study-stats'),
          borderRadius: radius,
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProgressPage())),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.timer_outlined, color: scheme.primary, size: 26),
                const SizedBox(width: 10),
                Expanded(child: Text(context.t('Study stats'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
                Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
              ]),
              const SizedBox(height: 14),
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  figure(const ValueKey('study-today'), context.t('Studied today'), Text(context.t('{n} studied', {'n': s.today}), style: big)),
                  rule,
                  figure(const ValueKey('study-total'), context.t('Studied in all'),
                      Text(context.t('{n} studied', {'n': s.log.everStudied.length}), style: big)),
                  rule,
                  figure(
                    const ValueKey('study-streak'),
                    context.t('Day streak'),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.local_fire_department_rounded, color: s.streak > 0 ? flame : scheme.onSurfaceVariant, size: 26),
                      const SizedBox(width: 4),
                      Text(context.tn(s.streak, '{n} day', '{n} days'), style: big?.copyWith(color: s.streak > 0 ? flame : null)),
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

/// 간판 바로 인식하기: the big lime button to the camera that reads signs.
class ReadSignButton extends StatelessWidget {
  const ReadSignButton({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(22);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppTheme.actionGradient(scheme),
        borderRadius: radius,
        boxShadow: [BoxShadow(color: scheme.primary.withValues(alpha: .3), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('read-sign'),
          borderRadius: radius,
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ScanPage())),
          child: SizedBox(
            height: 60,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.document_scanner_outlined, color: scheme.onPrimary, size: 26),
              const SizedBox(width: 10),
              Flexible(
                child: Text(context.t('Read a sign now'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.onPrimary, fontSize: 18, fontWeight: FontWeight.w900)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The word book from the study tab: how many words are saved, opening it.
class WordbookLink extends ConsumerWidget {
  const WordbookLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(wordbookProvider).length;
    return _ProfileLink(
      key: const ValueKey('study-wordbook'),
      icon: Icons.menu_book_rounded,
      art: Icons.auto_stories_rounded,
      title: context.t('My word book'),
      subtitle: context.tn(n, '{n} word saved', '{n} words saved'),
      onTap: () => openWordbook(context),
    );
  }
}

/// The word book as a page of its own, with a way back.
void openWordbook(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WordbookPage(pushed: true)));

/// The profile tab: the learner's level, grade and XP, today's mission with
/// the streak and how far the next level is, then the study record, the
/// community and the settings as cards.
class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key, this.onCommunity});

  /// Opens the community tab.
  final VoidCallback? onCommunity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(missionStatsProvider);
    final profile = ref.watch(myProfileProvider);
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
                _Identity(level: s.level, xp: s.totalXp, avatarUrl: profile.valueOrNull?.avatarUrl),
                const SizedBox(height: 14),
                _ProfileCard(profile: profile),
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
                  key: const ValueKey('profile-wordbook'),
                  icon: Icons.menu_book_rounded,
                  art: Icons.auto_stories_rounded,
                  title: context.t('My word book'),
                  subtitle: context.t('Words you saved, with their signs.'),
                  onTap: () => openWordbook(context),
                ),
                const SizedBox(height: 12),
                _ProfileLink(
                  key: const ValueKey('profile-community'),
                  icon: Icons.groups_rounded,
                  art: Icons.forum_rounded,
                  title: context.t('Community'),
                  subtitle: context.t('Share signs with other learners.'),
                  onTap: onCommunity ?? () => open(const CommunityPage()),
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
  const _Identity({required this.level, required this.xp, this.avatarUrl});

  /// The member's profile photo, or null for the default figure.
  final String? avatarUrl;

  /// The level, with how far into it the learner is (as home shows it).
  final Level level;

  /// All the XP earned.
  final int xp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(children: [
      ProfileAvatar(url: avatarUrl, size: 96),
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

/// Who the member is: the nickname (else the account name) in large type,
/// the account name with @, the bio and the edit button. Signed out, an
/// invitation to sign in and make a profile; never a made-up name.
class _ProfileCard extends ConsumerWidget {
  const _ProfileCard({required this.profile});

  final AsyncValue<Profile?> profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final edit = OutlinedButton.icon(
      key: const ValueKey('profile-edit'),
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
      icon: const Icon(Icons.edit_outlined, size: 18),
      label: Text(context.t('Edit profile')),
      onPressed: () => openProfileEditor(context, ref),
    );
    final List<Widget> body = switch (profile) {
      AsyncData(value: final p?) => [
          Text(p.displayName, key: const ValueKey('profile-display-name'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          Text('@${p.name}', key: const ValueKey('profile-handle'), style: muted),
          const SizedBox(height: 10),
          Text(p.bio.isEmpty ? context.t('No bio yet.') : p.bio,
              key: const ValueKey('profile-bio-text'), style: p.bio.isEmpty ? muted : theme.textTheme.bodyMedium?.copyWith(height: 1.4)),
        ],
      AsyncData() => [
          Text(context.t('Sign in to add a photo, a nickname and a bio.'), key: const ValueKey('profile-signed-out'), style: muted),
        ],
      AsyncError() => [
          Text(context.t("Your profile couldn't be loaded."), key: const ValueKey('profile-load-error'), style: muted),
          TextButton(onPressed: () => ref.invalidate(myProfileProvider), child: Text(context.t('Try again'))),
        ],
      _ => [const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 2)))],
    };
    return Container(
      key: const ValueKey('profile-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: .05), borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ...body,
        const SizedBox(height: 14),
        edit,
        // Signed in: signing out, and leaving (apart, in the warning colour).
        if (ref.watch(accountProvider) != null) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextButton.icon(
                key: const ValueKey('profile-sign-out'),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(context.t('Sign out')),
                onPressed: () => _signOut(context, ref),
              ),
            ),
            Expanded(
              child: TextButton.icon(
                key: const ValueKey('profile-delete-account'),
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                icon: const Icon(Icons.person_remove_outlined, size: 18),
                label: Text(context.t('Delete account')),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DeleteAccountPage())),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}

/// Signs out after asking: this device's sign-in is ended on the server
/// (when it can be reached) and forgotten here, so the profile, word book
/// and records shown are this device's own again.
Future<void> _signOut(BuildContext context, WidgetRef ref) async {
  final sure = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.t('Sign out?')),
      content: Text(ctx.t('Your profile, word book and records stay with your account. Sign in again to see them.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Cancel'))),
        FilledButton(key: const ValueKey('profile-sign-out-confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Sign out'))),
      ],
    ),
  );
  if (sure != true) return;
  // The API is read here, not inside the account notifier, which the API
  // itself depends on.
  final api = ref.read(communityApiProvider);
  try {
    await api?.logOut();
  } catch (_) {
    // Offline: forgetting the sign-in here is what matters.
  }
  await ref.read(accountProvider.notifier).signedOutHere();
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.t('You signed out.'))));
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
