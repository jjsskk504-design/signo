import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../models/settings.dart';
import '../../state/providers.dart';
import '../widgets/pinch_zoom_demo.dart';

/// SCR-01: choose the app language, then a four-step tutorial: swiping,
/// then pinching a photo (FR-ONB-01, FR-ONB-03). Picking a language
/// switches the app at once.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;

  static const _steps = [
    (
      icon: Icons.signpost_outlined,
      title: 'Read real Korean signs',
      body: 'You can already sound out Hangul. Now learn what the signs on the street actually mean.',
      pinch: false,
    ),
    (
      icon: Icons.touch_app_outlined,
      title: 'Tap to check',
      body: 'Try to read the sign first, then tap the card to see the reading, meaning and pronunciation.',
      pinch: false,
    ),
    (
      icon: Icons.swipe_left_outlined,
      title: 'Swipe left once you know it',
      body: "Swipe right to go back to the previous card. Signs you learn come back at the right time until they stick.",
      pinch: false,
    ),
    (
      icon: Icons.pinch_outlined,
      title: 'Zoom with two fingers',
      body: 'Spread to zoom in, pinch to zoom out. Drag a zoomed photo to move it; to move between cards, zoom out or tap I know it / Study later below.',
      pinch: true,
    ),
  ];

  static const _pageCount = 1 + 4;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _finish() => ref.read(settingsProvider.notifier).update((s) => s.copyWith(onboarded: true));

  void _next() => _pages.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final last = _index == _pageCount - 1;
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                SizedBox(
                  height: 48,
                  child: _index == 0
                      ? null
                      : Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(onPressed: _finish, child: Text(context.t('Skip'))),
                        ),
                ),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (i) => setState(() => _index = i),
                    children: [
                      _LanguagePage(
                        selected: lang,
                        onPick: (code) => ref.read(settingsProvider.notifier).update((s) => s.copyWith(uiLanguage: code)),
                      ),
                      for (final step in _steps)
                        if (step.pinch)
                          _PinchPage(title: context.t(step.title), body: context.t(step.body))
                        else
                          Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 132,
                                  height: 132,
                                  decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
                                  child: Icon(step.icon, size: 64, color: scheme.primary),
                                ),
                                const SizedBox(height: 28),
                                Text(
                                  context.t(step.title),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineSmall,
                                ),
                                const SizedBox(height: 12),
                                Text(context.t(step.body), textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _pageCount; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.all(4),
                        width: i == _index ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _index ? scheme.primary : scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: last ? _finish : _next,
                    child: Text(last ? context.t('Start learning') : context.t('Next')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The pinch step: the title on top, a photo being pinched in the middle,
/// growing as the fingers spread and shrinking as they close in, and the
/// text below. The demo gives up height first on a short screen.
class _PinchPage extends StatelessWidget {
  const _PinchPage({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 20),
          const Flexible(child: PinchZoomDemo()),
          const SizedBox(height: 20),
          Text(body, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
        ],
      ),
    );
  }
}

/// Every language named in itself, so anyone can find theirs.
class _LanguagePage extends StatelessWidget {
  const _LanguagePage({required this.selected, required this.onPick});

  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      children: [
        Icon(Icons.translate, size: 48, color: scheme.primary),
        const SizedBox(height: 16),
        Text(context.t('Choose your language'), textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          context.t('Meanings, tips and scanned signs appear in this language.'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        for (final e in AppSettings.uiLanguages.entries) ...[
          _LanguageOption(
            key: ValueKey('lang-${e.key}'),
            label: e.value,
            selected: e.key == selected,
            onTap: () => onPick(e.key),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surfaceContainerLowest,
        shape: StadiumBorder(side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 2 : 1.5)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
            child: Row(children: [
              Expanded(child: Text(label, style: theme.textTheme.titleMedium)),
              if (selected) Icon(Icons.check_circle, color: scheme.primary),
            ]),
          ),
        ),
      ),
    );
  }
}
