import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/card_progress.dart';
import '../../models/sign_card.dart';
import '../../state/providers.dart';
import '../../state/tts.dart';

/// Reading, pronunciation, meaning, word-by-word breakdown and tip of a sign
/// (FR-CARD-01~06). Shared by the card back and the sign detail page, which
/// shows the sign and its meaning its own way ([header] false).
class SignInfo extends ConsumerWidget {
  const SignInfo({super.key, required this.card, this.center = true, this.header = true});

  final SignCard card;
  final bool center;

  /// Whether to show the sign, its reading and meaning above the rest.
  final bool header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tip = card.tip;
    final align = center ? TextAlign.center : TextAlign.start;
    final meaning = localized(card.meaning, lang);
    final glossary = ref.watch(glossaryProvider);
    final parts = card.breakdown.isNotEmpty || !glossary.explains(card.textKo) ? card.breakdown : glossary.split(card.textKo);
    final showParts = parts.length > 1 || (parts.isNotEmpty && parts.first.ko != card.textKo.replaceAll(' ', ''));

    return Column(
      crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (header) ...[
          Row(
          mainAxisAlignment: center ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                card.textKo,
                textAlign: align,
                style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: context.t('Play pronunciation'),
              icon: const Icon(Icons.volume_up),
              onPressed: () => ref.read(pronouncerProvider).speak(card.textKo),
            ),
          ],
        ),
        Text(
          card.romanization,
          textAlign: align,
          style: theme.textTheme.titleMedium?.copyWith(color: scheme.primary, letterSpacing: 0.5),
        ),
        const SizedBox(height: 14),
        Text(
          meaning.isEmpty ? context.t('No meaning yet') : meaning,
          textAlign: align,
          style: meaning.isEmpty
              ? theme.textTheme.titleMedium?.copyWith(color: scheme.onSurfaceVariant)
              : theme.textTheme.titleLarge,
        ),
        ],
        if (showParts) ...[
          const SizedBox(height: 16),
          Wrap(
            alignment: center ? WrapAlignment.center : WrapAlignment.start,
            spacing: 8,
            runSpacing: 8,
            children: [for (final m in parts) MorphemeChip(morpheme: m, lang: lang)],
          ),
        ],
        if (tip != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.lightbulb_outline, size: 20, color: scheme.onTertiaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  localized(tip, lang),
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onTertiaryContainer),
                ),
              ),
            ]),
          ),
        ],
      ],
    );
  }
}

/// One word of a sign: Korean, reading and meaning. Tap to hear it.
class MorphemeChip extends ConsumerWidget {
  const MorphemeChip({super.key, required this.morpheme, required this.lang});

  final Morpheme morpheme;
  final String lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Its own Material, so the ink stays clipped inside scrolling panels.
    return Material(
      color: theme.colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
      onTap: () => ref.read(pronouncerProvider).speak(morpheme.ko),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(morpheme.ko, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          Text(morpheme.roman, style: theme.textTheme.labelSmall),
          if (morpheme.gloss.isNotEmpty) Text(localized(morpheme.gloss, lang), style: theme.textTheme.bodySmall),
        ]),
      ),
      ),
    );
  }
}

/// Where a card is in learning, for lists and the detail page.
enum SignStatus { fresh, learning, known, mastered }

SignStatus statusOf(CardProgress p) {
  if (p.isNew) return SignStatus.fresh;
  if (p.state == CardState.mastered) return SignStatus.mastered;
  if (p.box >= 3) return SignStatus.known;
  return SignStatus.learning;
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final SignStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, bg, fg) = switch (status) {
      SignStatus.fresh => (context.t('New'), scheme.surfaceContainerHigh, scheme.onSurfaceVariant),
      SignStatus.learning => (context.t('Learning'), const Color(0xFFFFE6D1), const Color(0xFF8A3B00)),
      SignStatus.known => (context.t('Known'), scheme.primaryContainer, scheme.onPrimaryContainer),
      SignStatus.mastered => (context.t('Mastered'), scheme.primary, scheme.onPrimary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: ShapeDecoration(color: bg, shape: const StadiumBorder()),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w700)),
    );
  }
}

/// Word-by-word meanings of any Korean [text] from the glossary, under a
/// small heading; nothing when no word is known.
class WordBreakdown extends ConsumerWidget {
  const WordBreakdown(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final glossary = ref.watch(glossaryProvider);
    // One word only would just repeat the text and meaning above.
    final parts = glossary.split(text);
    if (parts.length < 2 || !glossary.explains(text)) return const SizedBox.shrink();
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10),
      Text(context.t('Word by word'), style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      const SizedBox(height: 6),
      // One row that scrolls sideways keeps long notices compact.
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final m in parts) Padding(padding: const EdgeInsets.only(right: 8), child: MorphemeChip(morpheme: m, lang: lang)),
        ]),
      ),
    ]);
  }
}
