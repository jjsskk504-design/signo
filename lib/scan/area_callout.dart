import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/romanizer.dart';
import '../l10n/strings.dart';
import '../models/sign_card.dart';
import '../state/tts.dart';

/// The short reading shown next to tapped text in photo analysis: the text
/// as written, how to say it (Korean), what it means in the app language
/// and, when known, a sentence on what it is for. Details such as the word
/// breakdown stay in the panel below the photo.
class AreaCallout extends ConsumerWidget {
  const AreaCallout({
    super.key,
    required this.text,
    required this.lang,
    required this.target,
    this.translation,
    this.english,
    this.englishFallback,
    this.note,
    this.pending,
    this.unknown,
    this.said,
  });

  final String text;

  /// Language of [text], null for numbers only.
  final String? lang;

  /// The app language.
  final String target;

  /// [text] in [target], when there is one.
  final String? translation;

  /// [text] in English, shown when the text is already in the app language
  /// (a Korean-language app reading a Korean sign still shows the English).
  final String? english;

  /// [text] in English, shown (labelled English) when there is no
  /// [translation] into the app language.
  final String? englishFallback;

  /// What the text is for, in [target].
  final String? note;

  /// Shown instead of a translation that isn't ready (e.g. "See below").
  final String? pending;

  /// Shown for text already in the app language that has no English either,
  /// instead of "Already in your language" (e.g. a word no dictionary knows).
  final String? unknown;

  /// How to say [text], under it, when given (the sign analysis's own
  /// romanization of Korean, or the Hangul spelling of a sign in another
  /// script). Korean text without it is romanized on the device; other
  /// text shows nothing.
  final String? said;

  /// The tip of the study card with exactly this text (spaces ignored), as
  /// an explanation for text that has no note of its own.
  static String? tipFor(String text, Iterable<SignCard> cards, String target) {
    final t = text.replaceAll(' ', '');
    for (final c in cards) {
      if (c.textKo.replaceAll(' ', '') == t) return c.tip?[target] ?? c.tip?['en'];
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final korean = lang == 'ko';
    // English, labelled as such: for text already in the app language, and
    // for text with no translation into it ([englishFallback], never passed
    // off as a translation).
    final inEnglish = lang != null && lang == target && lang != 'en'
        ? english
        : lang != null && lang != target && translation == null && target != 'en'
            ? englishFallback
            : null;
    final meaning = lang != null && lang != target ? translation ?? inEnglish : inEnglish;
    final status = lang == null
        ? context.t('Numbers only, nothing to translate')
        : meaning != null
            ? null
            : lang == target
                ? unknown ?? context.t('Already in your language')
                : pending;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(text, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, height: 1.2)),
            if (said != null || korean)
              Text(said ?? const Romanizer().romanize(text),
                  key: const ValueKey('callout-said'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w700)),
          ]),
        ),
        if (korean) ...[
          const SizedBox(width: 6),
          IconButton.filledTonal(
            visualDensity: VisualDensity.compact,
            tooltip: context.t('Play pronunciation'),
            icon: const Icon(Icons.volume_up, size: 20),
            onPressed: () => ref.read(pronouncerProvider).speak(text),
          ),
        ],
      ]),
      const SizedBox(height: 6),
      if (meaning != null)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 3, right: 6),
            child: Icon(Icons.arrow_forward, size: 18, color: theme.colorScheme.primary),
          ),
          Flexible(child: Text(meaning, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
          if (inEnglish != null)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 3),
              child: Text(languageNameIn(context.lang, 'en'),
                  style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
        ]),
      if (status != null) Text(status, style: muted),
      if (note != null && note!.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(note!, style: theme.textTheme.bodyMedium?.copyWith(height: 1.35)),
      ],
    ]);
  }
}
