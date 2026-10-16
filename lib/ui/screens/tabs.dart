import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../state/providers.dart';
import '../theme.dart';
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
                    child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [SignCollection(decks: decks)]),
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

/// The profile tab: level and today's mission, then the study record, the
/// community and the settings.
class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(missionStatsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('Profile')),
        actions: [
          IconButton(
            tooltip: context.t('Settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showSettingsSheet(context),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
            Row(children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: scheme.primaryContainer,
                child: Icon(Icons.person_rounded, size: 36, color: scheme.primary),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.t('Level {n}', {'n': s.level.number}), style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 2),
                  Text(context.t('{n} XP', {'n': s.totalXp}), style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ]),
              ),
            ]),
            const SizedBox(height: 18),
            const MissionCard(),
            const SizedBox(height: 18),
            _ProfileLink(icon: Icons.insights_rounded, title: context.t('My record'), onTap: () => open(const ProgressPage())),
            _ProfileLink(icon: Icons.groups_outlined, title: context.t('Community'), onTap: () => open(const CommunityPage())),
            _ProfileLink(icon: Icons.settings_outlined, title: context.t('Settings'), onTap: () => showSettingsSheet(context)),
          ]),
        ),
      ),
    );
  }
}

class _ProfileLink extends StatelessWidget {
  const _ProfileLink({required this.icon, required this.title, required this.onTap});

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: scheme.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(icon, color: scheme.primary),
          title: Text(title, style: Theme.of(context).textTheme.titleMedium),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      ),
    );
  }
}
