import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/romanizer.dart';
import '../../models/sign_card.dart';
import '../../models/sign_photo.dart';
import '../../scan/photo_explorer.dart';
import '../../scan/translation_card.dart';
import '../../scan/sign_language.dart';
import '../../state/providers.dart';
import '../../state/tts.dart';
import '../widgets/photo_image.dart';
import '../widgets/sign_info.dart' show WordBreakdown;

/// SCR-07-3: photo analysis of a study card's real photo (FR-OCR-13). Every
/// readable or meaningful area is numbered; tapping one zooms to it and shows
/// its text, reading and meaning in the app language. The area holding the
/// card's own answer stays hidden until the learner asks, so the quiz isn't
/// spoiled.
class CardPhotoPage extends ConsumerStatefulWidget {
  const CardPhotoPage({super.key, required this.card, required this.photo, this.hideAnswer = true});

  final SignCard card;
  final SignPhoto photo;

  /// From a study card the answer stays hidden; from the dictionary it doesn't.
  final bool hideAnswer;

  /// Whether [area] contains the card's answer (spaces ignored).
  static bool isAnswer(PhotoAreaInfo area, SignCard card) {
    final t = area.text;
    return t != null && t.replaceAll(' ', '').contains(card.textKo.replaceAll(' ', ''));
  }

  @override
  ConsumerState<CardPhotoPage> createState() => _CardPhotoPageState();
}

class _CardPhotoPageState extends ConsumerState<CardPhotoPage> {
  final _revealed = <int>{};

  @override
  Widget build(BuildContext context) {
    final p = widget.photo;
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0B0B),
        foregroundColor: Colors.white,
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.t('Photo analysis')),
          Text(context.tn(p.areas.length, '{n} area found', '{n} areas found'), style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70)),
        ]),
      ),
      body: PhotoExplorer(
        image: PhotoImage(p, fit: BoxFit.fill),
        imageSize: p.size,
        areas: [for (final a in p.areas) PhotoArea(a.text ?? context.t('Symbol'), a.box)],
        areaBuilder: (context, i) => _AreaResult(
          area: p.areas[i],
          hidden: widget.hideAnswer && CardPhotoPage.isAnswer(p.areas[i], widget.card) && !_revealed.contains(i),
          onReveal: () => setState(() => _revealed.add(i)),
        ),
      ),
    );
  }
}

/// The reading of one area, from the prepared translations.
class _AreaResult extends ConsumerWidget {
  const _AreaResult({required this.area, required this.hidden, required this.onReveal});

  final PhotoAreaInfo area;
  final bool hidden;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final ui = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final target = targetLanguageFor(ui);
    final symbol = area.symbol;
    if (symbol != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.info_outline, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(context.t('Symbol'), style: theme.textTheme.labelMedium),
        ]),
        const Divider(height: 16),
        Text(symbol[target] ?? symbol['en'] ?? '', style: theme.textTheme.titleLarge),
      ]);
    }
    final text = area.text ?? '';
    final lang = area.lang;
    final korean = lang == 'ko';
    final title = Text(text, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800));
    if (hidden) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        title,
        const SizedBox(height: 6),
        Text(context.t('This is the sign on the card. Try reading it first.'), style: muted),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: onReveal, icon: const Icon(Icons.visibility_outlined), label: Text(context.t('Show reading'))),
      ]);
    }
    // My Signs photos have no prepared translations: translate on the device.
    if (lang != null && lang != target && area.translations[target] == null && area.translations['en'] == null) {
      return TranslationCard(text: text, from: lang, to: target, onLanguage: (_) {});
    }
    final String meaning;
    if (lang == null) {
      meaning = context.t('Numbers only, nothing to translate');
    } else if (lang == target) {
      meaning = context.t('Already in your language');
    } else {
      meaning = area.translations[target] ?? area.translations['en'] ?? text;
    }
    final translated = lang != null && lang != target;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            title,
            if (korean)
              Text(const Romanizer().romanize(text),
                  style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary)),
          ]),
        ),
        if (korean)
          IconButton.filledTonal(
            tooltip: context.t('Play pronunciation'),
            icon: const Icon(Icons.volume_up),
            onPressed: () => ref.read(pronouncerProvider).speak(text),
          ),
      ]),
      if (lang != null) ...[
        const SizedBox(height: 4),
        Row(children: [
          Icon(Icons.translate, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(context.t('{from} → {to}', {'from': languageNameIn(context.lang, lang), 'to': languageNameIn(context.lang, target)}), style: theme.textTheme.labelMedium),
        ]),
      ],
      const Divider(height: 16),
      Text(meaning, style: translated ? theme.textTheme.titleLarge : muted),
      if (korean) WordBreakdown(text),
    ]);
  }
}
