import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/settings.dart';
import '../../state/providers.dart';
import 'credits_page.dart';

/// SCR-10 (subset for M1): study and accessibility preferences.
Future<void> showSettingsSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _SettingsSheet(),
    );

class _SettingsSheet extends ConsumerWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final theme = Theme.of(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Settings', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            DropdownMenu<String>(
              expandedInsets: EdgeInsets.zero,
              label: const Text('Language'),
              helperText: 'Card meanings and scanned signs use this language',
              initialSelection: s.uiLanguage,
              dropdownMenuEntries: [
                for (final e in AppSettings.uiLanguages.entries) DropdownMenuEntry(value: e.key, label: e.value),
              ],
              onSelected: (v) => v == null ? null : notifier.update((x) => x.copyWith(uiLanguage: v)),
            ),
            const SizedBox(height: 16),
            Text('Cards per session', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: [
                for (final n in AppSettings.sessionSizes) ButtonSegment(value: n, label: Text('$n')),
              ],
              selected: {s.sessionSize},
              onSelectionChanged: (v) => notifier.update((x) => x.copyWith(sessionSize: v.first)),
            ),
            const SizedBox(height: 16),
            Text('New signs per day', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 10, label: Text('10')),
                ButtonSegment(value: 20, label: Text('20')),
                ButtonSegment(value: 40, label: Text('40')),
              ],
              selected: {s.dailyNewLimit},
              onSelectionChanged: (v) => notifier.update((x) => x.copyWith(dailyNewLimit: v.first)),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Romanization hint on front'),
              subtitle: const Text('Show how to read the sign before flipping'),
              value: s.showRomanHint,
              onChanged: (v) => notifier.update((x) => x.copyWith(showRomanHint: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-play pronunciation'),
              value: s.autoPlayAudio,
              onChanged: (v) => notifier.update((x) => x.copyWith(autoPlayAudio: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Slow pronunciation'),
              value: s.speechRate < 1,
              onChanged: (v) => notifier.update((x) => x.copyWith(speechRate: v ? 0.75 : 1.0)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Haptic feedback'),
              value: s.haptics,
              onChanged: (v) => notifier.update((x) => x.copyWith(haptics: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Swipe sound'),
              subtitle: const Text('Page-turn sound as each card leaves. Muted in silent mode.'),
              value: s.swipeSound,
              onChanged: (v) => notifier.update((x) => x.copyWith(swipeSound: v)),
            ),
            const Divider(height: 32),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Photo credits'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PhotoCreditsPage())),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.description_outlined),
              title: const Text('Open-source licenses'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(context: context, applicationName: 'SignSwipe'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Reset learning progress'),
              onPressed: () => _confirmReset(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset progress?'),
        content: const Text('All review history and your streak will be deleted. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset')),
        ],
      ),
    );
    if (ok == true) await ref.read(progressProvider.notifier).resetAll();
  }
}
