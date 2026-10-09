import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/romanizer.dart';
import '../l10n/strings.dart';
import '../models/sign_card.dart';
import '../state/tts.dart';
import '../ui/theme.dart';

/// The reading card beside tapped text in photo analysis, in the order a
/// visitor needs it: what it means (largest), the text as written with how
/// to say it, then what it is for in context. Only actions that work are
/// offered: hear it (Korean) and copy it.
class AreaCallout extends ConsumerWidget {
  const AreaCallout({
    super.key,
    required this.text,
    required this.lang,
    required this.target,
    this.translation,
    this.english,
    this.note,
    this.pending,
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

  /// What the text is for, in [target].
  final String? note;

  /// Shown instead of a translation that isn't ready (e.g. "See below").
  final String? pending;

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
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final korean = lang == 'ko';
    final inEnglish = lang != null && lang == target && lang != 'en' ? english : null;
    final meaning = lang != null && lang != target ? translation : inEnglish;
    final status = lang == null
        ? context.t('Numbers only, nothing to translate')
        : meaning != null
            ? null
            : lang == target
                ? context.t('Already in your language')
                : pending;
    final romanized = korean ? const Romanizer().romanize(text) : null;

    final original = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Flexible(
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
              text: text,
              style: (meaning == null ? theme.textTheme.titleLarge : theme.textTheme.titleMedium)
                  ?.copyWith(fontWeight: FontWeight.w800, height: 1.25),
            ),
            if (romanized != null) ...[
              const TextSpan(text: '  '),
              TextSpan(
                text: romanized,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.secondary, fontWeight: FontWeight.w600),
              ),
            ],
          ]),
        ),
      ),
      if (korean)
        IconButton(
          tooltip: context.t('Play pronunciation'),
          icon: const Icon(Icons.volume_up_outlined, size: 22),
          onPressed: () => ref.read(pronouncerProvider).speak(text),
        ),
    ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (meaning != null) ...[
        if (inEnglish != null) Text(languageNameIn(context.lang, 'en').toUpperCase(), style: AppTheme.kicker(context)),
        Semantics(
          liveRegion: true,
          child: Text(meaning, style: theme.textTheme.headlineSmall?.copyWith(height: 1.15)),
        ),
        const SizedBox(height: AppTheme.s1),
      ],
      original,
      if (status != null) Text(status, style: muted),
      if (note != null && note!.isNotEmpty) ...[
        const SizedBox(height: AppTheme.s2),
        Text(note!, style: theme.textTheme.bodyMedium),
      ],
      if (meaning != null) ...[
        const SizedBox(height: AppTheme.s1),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(44, 40),
              foregroundColor: scheme.onSurfaceVariant,
              textStyle: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: Text(context.t('Copy')),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: '$text — $meaning'));
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(context.t('Copied')), duration: const Duration(seconds: 1)));
            },
          ),
        ),
      ],
    ]);
  }
}
