import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../../state/tts.dart';
import '../screens/card_photo_page.dart';
import 'signboard.dart';

/// Shared rounded card shell.
class CardShell extends StatelessWidget {
  const CardShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: ColoredBox(color: scheme.surfaceContainerLowest, child: child),
      ),
    );
  }
}

/// Card front: just the sign, so the learner tries to read it (FR-SWP-01).
class CardFront extends ConsumerWidget {
  const CardFront({super.key, required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showHint = ref.watch(settingsProvider.select((s) => s.showRomanHint));
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    final theme = Theme.of(context);
    return CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: Signboard(card: card)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            child: Column(
              children: [
                if (photo != null && photo.areas.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: OutlinedButton.icon(
                      key: const ValueKey('explore-photo'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => CardPhotoPage(card: card, photo: photo),
                      )),
                      icon: const Icon(Icons.zoom_in, size: 18),
                      label: Text('Explore photo · ${photo.areas.length}'),
                    ),
                  ),
                if (showHint)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(card.romanization, style: theme.textTheme.titleMedium),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.touch_app_outlined, size: 18, color: theme.colorScheme.outline),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Can you read it? Tap to check',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Card back: reading, meaning, breakdown and tip (FR-CARD-01~06).
class CardBack extends ConsumerWidget {
  const CardBack({super.key, required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tip = card.tip;

    return CardShell(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(height: 96, child: Signboard(card: card, compact: true)),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    card.textKo,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  tooltip: 'Play pronunciation',
                  icon: const Icon(Icons.volume_up),
                  onPressed: () => ref.read(pronouncerProvider).speak(card.textKo),
                ),
              ],
            ),
            Text(
              card.romanization,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(color: scheme.primary, letterSpacing: 0.5),
            ),
            const SizedBox(height: 14),
            Text(
              localized(card.meaning, lang),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            if (card.breakdown.length > 1 || (card.breakdown.isNotEmpty && card.breakdown.first.ko != card.textKo)) ...[
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [for (final m in card.breakdown) _MorphemeChip(morpheme: m, lang: lang)],
              ),
            ],
            if (tip != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lightbulb_outline, size: 20, color: scheme.onTertiaryContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        localized(tip, lang),
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onTertiaryContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MorphemeChip extends StatelessWidget {
  const _MorphemeChip({required this.morpheme, required this.lang});

  final Morpheme morpheme;
  final String lang;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(morpheme.ko, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          Text(morpheme.roman, style: theme.textTheme.labelSmall),
          Text(localized(morpheme.gloss, lang), style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
