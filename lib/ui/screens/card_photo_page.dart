import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/sign_card.dart';
import '../../models/sign_photo.dart';
import '../../scan/area_callout.dart';
import '../../scan/photo_explorer.dart';
import '../../scan/translation_card.dart';
import '../../scan/sign_language.dart';
import '../../state/providers.dart';
import '../../models/word_entry.dart';
import '../widgets/photo_image.dart';
import '../widgets/word_widgets.dart';
import '../widgets/sign_info.dart' show WordBreakdown;

/// SCR-07-3: photo analysis of a study card's real photo (FR-OCR-13). Every
/// line of text in it can be tapped: it is outlined and zoomed to, with its
/// reading, meaning and what it is for next to it. The area holding the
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

  /// On-device translations of My Signs areas, by index.
  final _translated = <int, String>{};

  bool _hidden(int i) =>
      widget.hideAnswer && CardPhotoPage.isAnswer(widget.photo.areas[i], widget.card) && !_revealed.contains(i);

  @override
  Widget build(BuildContext context) {
    final p = widget.photo;
    final theme = Theme.of(context);
    final target = targetLanguageFor(ref.watch(settingsProvider.select((s) => s.uiLanguage)));
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0B0B),
        foregroundColor: Colors.white,
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.t('Photo analysis')),
          Text(context.t('Tap text in the photo'), style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70)),
        ]),
      ),
      body: PhotoExplorer(
        image: PhotoImage(p, fit: BoxFit.fill),
        imageSize: p.size,
        areas: [for (final a in p.areas) PhotoArea(a.text ?? context.t('Symbol'), a.box)],
        calloutBuilder: (context, i) => _callout(context, i, target),
        areaBuilder: (context, i) => _AreaDetails(
          key: ValueKey(i),
          area: p.areas[i],
          hidden: _hidden(i),
          target: target,
          onTranslated: (t) => setState(() => _translated[i] = t),
        ),
      ),
    );
  }

  Widget _callout(BuildContext context, int i, String target) {
    final theme = Theme.of(context);
    final area = widget.photo.areas[i];
    final symbol = area.symbol;
    if (symbol != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(context.t('Symbol'), style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        Text(symbol[target] ?? symbol['en'] ?? '', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      ]);
    }
    final text = area.text ?? '';
    if (_hidden(i)) {
      // The card's own answer: the learner tries to read it first.
      return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(text, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(context.t('This is the sign on the card. Try reading it first.'),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => setState(() => _revealed.add(i)),
          icon: const Icon(Icons.visibility_outlined),
          label: Text(context.t('Show reading')),
        ),
      ]);
    }
    final prepared = area.translations[target] ?? area.translations['en'];
    final p = widget.photo;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: AreaCallout(
          text: text,
          lang: area.lang,
          target: target,
          translation: prepared ?? _translated[i],
          english: area.translations['en'],
          // My Signs photos are translated on the device, in the panel below.
          pending: context.t('See the translation below.'),
          note: area.note?[target] ?? area.note?['en'] ?? AreaCallout.tipFor(text, ref.watch(allCardsProvider), target),
        ),
      ),
      WordStarButton(
        id: 'photo:${p.key}:$text',
        entry: () => WordEntry(
          id: 'photo:${p.key}:$text',
          text: text,
          meaning: prepared ?? _translated[i] ?? '',
          savedAt: ref.read(clockProvider)(),
          photo: p,
          box: area.box,
        ),
      ),
    ]);
  }
}

/// More about the chosen area, below the photo: the language, the word by
/// word meanings, and the on-device translation for My Signs photos.
class _AreaDetails extends StatelessWidget {
  const _AreaDetails({super.key, required this.area, required this.hidden, required this.target, required this.onTranslated});

  final PhotoAreaInfo area;
  final bool hidden;
  final String target;
  final ValueChanged<String> onTranslated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lang = area.lang;
    if (area.isSymbol || hidden || lang == null) return const SizedBox.shrink();
    final text = area.text ?? '';
    // My Signs photos have no prepared translations: translate on the device.
    if (lang != target && area.translations[target] == null && area.translations['en'] == null) {
      return TranslationCard(text: text, from: lang, to: target, showText: false, onLanguage: (_) {}, onTranslated: onTranslated);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (lang != target) Row(children: [
        Icon(Icons.translate, size: 16, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(context.t('{from} → {to}', {'from': languageNameIn(context.lang, lang), 'to': languageNameIn(context.lang, target)}),
            style: theme.textTheme.labelMedium),
      ]),
      if (lang == 'ko') WordBreakdown(text),
    ]);
  }
}
