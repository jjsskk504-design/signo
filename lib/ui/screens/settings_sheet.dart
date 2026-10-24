import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/settings.dart';
import '../../state/providers.dart';
import 'credits_page.dart';

/// SCR-10 (subset for M1): study and accessibility preferences, each as a
/// rounded card with its icon, name and a line on what it does. Every change
/// goes through [settingsProvider], which saves it at once.
Future<void> showSettingsSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _SettingsSheet(),
    );

class _SettingsSheet extends ConsumerWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    const gap = SizedBox(height: 10);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: dark
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF102016), Color(0xFF0A0F0C)],
              )
            : null,
        color: dark ? null : scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: scheme.primary.withValues(alpha: .25))),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The handle, inside the panel.
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 4, bottom: 14),
                    decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: .35), borderRadius: BorderRadius.circular(99)),
                  ),
                ),
                // The sheet's title.
                Row(children: [
                  SheetIconTile(icon: Icons.settings_rounded, size: 58),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(context.t('Settings'), style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                      Text(context.t('Set up how you use the app.'),
                          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 16),
                SheetCard(
                  child: LayoutBuilder(builder: (context, box) {
                    final language = _LanguagePicker(
                      value: s.uiLanguage,
                      onChanged: (v) => notifier.update((x) => x.copyWith(uiLanguage: v)),
                    );
                    final head = SheetHead(
                      icon: Icons.language_rounded,
                      title: context.t('Language'),
                      subtitle: context.t('Card meanings and scanned signs use this language'),
                    );
                    // A phone: the picker under the words.
                    if (box.maxWidth < 460) {
                      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [head, const SizedBox(height: 12), language]);
                    }
                    return Row(children: [Expanded(child: head), const SizedBox(width: 12), SizedBox(width: 190, child: language)]);
                  }),
                ),
                gap,
                SheetCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SheetHead(
                      icon: Icons.dark_mode_outlined,
                      title: context.t('Screen theme'),
                      subtitle: context.t('Dark, light, or as your phone is set.'),
                    ),
                    const SizedBox(height: 12),
                    SheetSegments(
                      key: const ValueKey('setting-theme'),
                      values: const [0, 1, 2],
                      selected: AppSettings.themes.indexOf(s.theme),
                      label: (i) => context.t(const ['Dark', 'Light', 'Device'][i]),
                      onChanged: (i) => notifier.update((x) => x.copyWith(theme: AppSettings.themes[i])),
                    ),
                  ]),
                ),
                gap,
                SheetCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SheetHead(
                      icon: Icons.crop_portrait_rounded,
                      title: context.t('Daily goal'),
                      subtitle: context.t('How many signs to study a day, all in one session.'),
                    ),
                    const SizedBox(height: 12),
                    SheetSegments(
                      key: const ValueKey('setting-session-size'),
                      values: AppSettings.sessionSizes,
                      selected: s.sessionSize,
                      onChanged: (n) => notifier.update((x) => x.copyWith(sessionSize: n)),
                    ),
                  ]),
                ),
                gap,
                SheetCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SheetHead(
                      icon: Icons.image_outlined,
                      title: context.t('New signs per day'),
                      subtitle: context.t('How many new signs to learn each day.'),
                    ),
                    const SizedBox(height: 12),
                    SheetSegments(
                      key: const ValueKey('setting-daily-new'),
                      values: const [10, 20, 40],
                      selected: s.dailyNewLimit,
                      onChanged: (n) => notifier.update((x) => x.copyWith(dailyNewLimit: n)),
                    ),
                  ]),
                ),
                gap,
                _Toggle(
                  key: const ValueKey('setting-roman-hint'),
                  icon: Icons.description_outlined,
                  title: context.t('Romanization hint on front'),
                  subtitle: context.t('Show how to read the sign before flipping'),
                  value: s.showRomanHint,
                  onChanged: (v) => notifier.update((x) => x.copyWith(showRomanHint: v)),
                ),
                gap,
                _Toggle(
                  key: const ValueKey('setting-auto-play'),
                  icon: Icons.volume_up_outlined,
                  title: context.t('Auto-play pronunciation'),
                  subtitle: context.t('Plays the word when you flip a card.'),
                  value: s.autoPlayAudio,
                  onChanged: (v) => notifier.update((x) => x.copyWith(autoPlayAudio: v)),
                ),
                gap,
                _Toggle(
                  key: const ValueKey('setting-slow'),
                  icon: Icons.headphones_outlined,
                  title: context.t('Slow pronunciation'),
                  subtitle: context.t('Plays pronunciation more slowly.'),
                  value: s.speechRate < 1,
                  onChanged: (v) => notifier.update((x) => x.copyWith(speechRate: v ? 0.75 : 1.0)),
                ),
                gap,
                _Toggle(
                  key: const ValueKey('setting-haptics'),
                  icon: Icons.graphic_eq_rounded,
                  title: context.t('Haptic feedback'),
                  subtitle: context.t('A short vibration as you answer.'),
                  value: s.haptics,
                  onChanged: (v) => notifier.update((x) => x.copyWith(haptics: v)),
                ),
                gap,
                _Toggle(
                  key: const ValueKey('setting-swipe-sound'),
                  icon: Icons.volume_up_outlined,
                  title: context.t('Swipe sound'),
                  subtitle: context.t('Page-turn sound as each card leaves. Muted in silent mode.'),
                  value: s.swipeSound,
                  onChanged: (v) => notifier.update((x) => x.copyWith(swipeSound: v)),
                ),
                const SizedBox(height: 18),
                _Link(
                  icon: Icons.image_outlined,
                  title: context.t('Photo credits'),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PhotoCreditsPage())),
                ),
                gap,
                _Link(
                  icon: Icons.description_outlined,
                  title: context.t('Open-source licenses'),
                  onTap: () => showLicensePage(context: context, applicationName: 'Signo'),
                ),
                const SizedBox(height: 14),
                Center(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(context.t('Reset learning progress')),
                    onPressed: () => _confirmReset(context, ref),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.t('Reset progress?')),
        content: Text(context.t('All review history and your streak will be deleted. This cannot be undone.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.t('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.t('Reset'))),
        ],
      ),
    );
    if (ok == true) await ref.read(progressProvider.notifier).resetAll();
  }
}

/// A setting's rounded card: a soft dark-green fill and a thin edge.
class SheetCard extends StatelessWidget {
  const SheetCard({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(14, 14, 14, 14)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF131C16) : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.onSurface.withValues(alpha: .09)),
      ),
      child: child,
    );
  }
}

/// A lime icon in a rounded dark-green square.
class SheetIconTile extends StatelessWidget {
  const SheetIconTile({super.key, required this.icon, this.size = 48});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(size * .28),
        border: Border.all(color: scheme.primary.withValues(alpha: .18)),
      ),
      child: Icon(icon, color: scheme.primary, size: size * .52),
    );
  }
}

/// A setting's icon, name and a line on what it does.
class SheetHead extends StatelessWidget {
  const SheetHead({super.key, required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(children: [
      SheetIconTile(icon: icon),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, height: 1.3)),
          const SizedBox(height: 2),
          Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.4)),
        ]),
      ),
    ]);
  }
}

/// A switch setting: its head and a lime switch on the right. The whole card
/// toggles it.
class _Toggle extends StatelessWidget {
  const _Toggle({super.key, required this.icon, required this.title, required this.subtitle, required this.value, required this.onChanged});

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      toggled: value,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => onChanged(!value),
          child: SheetCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(children: [
              Expanded(child: SheetHead(icon: icon, title: title, subtitle: subtitle)),
              const SizedBox(width: 8),
              Switch(
                value: value,
                onChanged: onChanged,
                activeTrackColor: scheme.primary,
                activeThumbColor: scheme.onPrimary,
                inactiveTrackColor: scheme.onSurface.withValues(alpha: .08),
                inactiveThumbColor: scheme.onSurface.withValues(alpha: .75),
                trackOutlineColor: WidgetStateProperty.resolveWith(
                  (st) => st.contains(WidgetState.selected) ? Colors.transparent : scheme.onSurface.withValues(alpha: .25),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A row of choices in one rounded track; the chosen one is filled lime
/// with a check.
class SheetSegments extends StatelessWidget {
  const SheetSegments({super.key, required this.values, required this.selected, required this.onChanged, this.label});

  final List<int> values;

  /// The words for a value; the number itself when null.
  final String Function(int)? label;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      height: 48,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: .03),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: scheme.onSurface.withValues(alpha: .22), width: 1.2),
      ),
      child: Row(children: [
        for (final n in values)
          Expanded(
            child: Semantics(
              button: true,
              selected: n == selected,
              child: Material(
                color: n == selected ? scheme.primary : Colors.transparent,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onChanged(n),
                  child: Center(
                    // Longer words shrink to fit their segment.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (n == selected) ...[Icon(Icons.check_rounded, size: 20, color: scheme.onPrimary), const SizedBox(width: 6)],
                          Text(label?.call(n) ?? '$n',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: n == selected ? scheme.onPrimary : scheme.onSurface,
                              )),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// The app language, in a lime-edged menu.
class _LanguagePicker extends StatelessWidget {
  const _LanguagePicker({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: scheme.primary, width: 1.6),
    );
    return DropdownMenu<String>(
      key: const ValueKey('setting-language'),
      expandedInsets: EdgeInsets.zero,
      initialSelection: value,
      textStyle: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      trailingIcon: const Icon(Icons.keyboard_arrow_down_rounded),
      selectedTrailingIcon: const Icon(Icons.keyboard_arrow_up_rounded),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        filled: true,
        fillColor: scheme.onSurface.withValues(alpha: .03),
        border: edge,
        enabledBorder: edge,
        focusedBorder: edge,
      ),
      dropdownMenuEntries: [
        for (final e in AppSettings.uiLanguages.entries) DropdownMenuEntry(value: e.key, label: e.value),
      ],
      onSelected: (v) => v == null ? null : onChanged(v),
    );
  }
}

/// A page to open from the settings: an icon, the name and a chevron.
class _Link extends StatelessWidget {
  const _Link({required this.icon, required this.title, required this.onTap});

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: SheetCard(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          child: Row(children: [
            Icon(icon, color: scheme.primary, size: 26),
            const SizedBox(width: 16),
            Expanded(child: Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}
