import 'dart:math';

import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/sign_card.dart';
import '../../models/sign_photo.dart';
import '../../scan/area_callout.dart';
import '../../scan/photo_explorer.dart';
import '../../scan/quality/frame_analyzer.dart' show NRect;
import '../../scan/region.dart';
import '../../scan/sign_ai.dart';
import '../../scan/sign_reader.dart';
import '../../scan/translation_card.dart';
import '../../scan/sign_language.dart';
import '../../state/providers.dart';
import '../../models/word_entry.dart';
import '../widgets/photo_image.dart';
import '../widgets/word_widgets.dart';
import '../widgets/sign_info.dart' show WordBreakdown;

/// SCR-07-3: photo analysis of a study card's real photo (FR-OCR-13). The
/// learner drags out an area of the photo; the text read there (by the sign
/// analysis, or the photo's own readings of it; nothing outside the area)
/// is outlined and
/// zoomed to, with its reading, meaning and what it is for next to it. The
/// area holding the card's own answer stays hidden until the learner asks,
/// so the quiz isn't spoiled.
class CardPhotoPage extends ConsumerStatefulWidget {
  const CardPhotoPage({super.key, required this.card, required this.photo, this.hideAnswer = true});

  final SignCard card;
  final SignPhoto photo;

  /// From a study card the answer stays hidden; from the dictionary it doesn't.
  final bool hideAnswer;

  /// The text read in [box] (0–1 of the photo) among [areas]: the index of
  /// the one area mostly inside it, or of a new area appended to [areas]
  /// joining all of them in reading order (their text and translations).
  /// Null when there is none: no text there, or only part of a line.
  static int? readRegion(List<PhotoAreaInfo> areas, NRect box) {
    final inside = boxesInside([for (final a in areas) a.box], box);
    final texts = [for (final i in inside) if (areas[i].text != null && !areas[i].isSymbol) i];
    if (texts.isEmpty) return inside.isEmpty ? null : inside.first;
    if (texts.length == 1) return texts.single;
    final parts = [for (final i in texts) areas[i]];
    final langs = {for (final a in parts) a.lang};
    final common = {
      for (final k in parts.first.translations.keys)
        if (parts.every((a) => a.translations.containsKey(k))) k: parts.map((a) => a.translations[k]).join(' / '),
    };
    var l = 1.0, t = 1.0, r = 0.0, b = 0.0;
    for (final a in parts) {
      l = min(l, a.box.left);
      t = min(t, a.box.top);
      r = max(r, a.box.left + a.box.width);
      b = max(b, a.box.top + a.box.height);
    }
    areas.add(PhotoAreaInfo(
      box: NRect(l, t, r - l, b - t),
      text: parts.map((a) => a.text).join(' '),
      lang: langs.length == 1 ? langs.single : parts.first.lang,
      translations: common,
    ));
    return areas.length - 1;
  }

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

  /// The photo's areas, and those joined from several read together or
  /// read by the sign analysis.
  late final _areas = [...widget.photo.areas];

  /// The sign analysis's reading of each area it read, by index.
  final _ai = <int, SignReading>{};

  /// On-device translations of My Signs areas, by index.
  final _translated = <int, String>{};

  /// Why the last area was not read by Gemini (no server, no key), shown
  /// with the saved reading given instead.
  String? _noAnalysis;

  bool _hidden(int i) =>
      widget.hideAnswer && CardPhotoPage.isAnswer(_areas[i], widget.card) && !_revealed.contains(i);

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
          Text(context.t('Drag over the text you want to analyze.'), style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70)),
        ]),
      ),
      body: PhotoExplorer(
        image: PhotoImage(p, fit: BoxFit.fill),
        imageSize: p.size,
        areas: [for (final a in _areas) PhotoArea(a.text ?? context.t('Symbol'), a.box)],
        // Only what is inside the area dragged out: read by the sign
        // analysis (Gemini, on the server), else the photo's own readings.
        onRegion: (box) async {
          final reading = await readSelectedArea(
            photo: () => photoBytes(p),
            box: box,
            ai: ref.read(signAiProvider),
            lang: meaningLanguageFor(target),
            explainIn: ref.read(settingsProvider).uiLanguage,
            noAnalysis: (why) => _noAnalysis = why,
          );
          if (reading == null) {
            final i = CardPhotoPage.readRegion(_areas, box);
            if (i != null && i >= p.areas.length) setState(() {});
            return i;
          }
          setState(() {
            _areas.add(PhotoAreaInfo(
              box: box,
              text: reading.text,
              lang: readingLanguage(reading),
              translations: {meaningLanguageFor(target): reading.meaning},
              note: reading.explanation.isEmpty ? null : {target: reading.explanation},
            ));
            _ai[_areas.length - 1] = reading;
          });
          return _areas.length - 1;
        },
        calloutBuilder: (context, i) => _callout(context, i, target),
        areaBuilder: (context, i) => _AreaDetails(
          key: ValueKey(i),
          area: _areas[i],
          hidden: _hidden(i),
          target: target,
          reading: _ai[i],
          noAnalysis: _noAnalysis,
          onTranslated: (t) => setState(() => _translated[i] = t),
        ),
      ),
    );
  }

  Widget _callout(BuildContext context, int i, String target) {
    final theme = Theme.of(context);
    final area = _areas[i];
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
          // Only a translation into the app language counts as one; English
          // stands in labelled as English.
          translation: area.translations[target] ?? _translated[i],
          english: area.translations['en'],
          englishFallback: area.translations['en'],
          said: _ai[i] == null ? null : readingSaid(_ai[i]!),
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
  const _AreaDetails({super.key, required this.area, required this.hidden, required this.target, required this.onTranslated, this.reading, this.noAnalysis});

  final PhotoAreaInfo area;
  final bool hidden;
  final String target;
  final ValueChanged<String> onTranslated;

  /// The sign analysis's reading, when it read this area.
  final SignReading? reading;

  /// Why Gemini did not read the area, when it was asked to and couldn't.
  final String? noAnalysis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lang = area.lang;
    if (area.isSymbol || hidden || lang == null) return const SizedBox.shrink();
    final r = reading;
    if (r != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AiReadingNote(reading: r),
        const SizedBox(height: 10),
        SignQuiz(reading: r),
        if (readingLanguage(r) == 'ko') ...[const SizedBox(height: 6), WordBreakdown(r.text)],
      ]);
    }
    final text = area.text ?? '';
    // Not Gemini's reading: the one saved with the photo, said as such.
    final saved = _SavedReadingNote(noAnalysis: noAnalysis);
    // My Signs photos have no prepared translations: translate on the device.
    if (lang != target && area.translations[target] == null && area.translations['en'] == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        saved,
        const SizedBox(height: 8),
        TranslationCard(text: text, from: lang, to: target, showText: false, onLanguage: (_) {}, onTranslated: onTranslated),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      saved,
      const SizedBox(height: 8),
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

/// Says a reading is the one saved with the photo, not a live Gemini
/// analysis, and why Gemini didn't read it when it was asked to.
class _SavedReadingNote extends StatelessWidget {
  const _SavedReadingNote({this.noAnalysis});

  final String? noAnalysis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final why = noAnalysis;
    return Column(key: const ValueKey('saved-reading'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.inventory_2_outlined, size: 16, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(child: Text(context.t("Saved reading from the app's photo data, not a live Gemini analysis."), style: muted)),
      ]),
      if (why != null) ...[
        const SizedBox(height: 4),
        Row(children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: theme.colorScheme.error),
          const SizedBox(width: 6),
          Expanded(child: Text(context.t(why), key: const ValueKey('no-analysis'), style: muted?.copyWith(color: theme.colorScheme.error))),
        ]),
      ],
    ]);
  }
}
