import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../l10n/strings.dart';
import '../models/sign_card.dart';
import '../models/sign_photo.dart';
import '../models/word_entry.dart';
import '../state/providers.dart';
import '../state/wordbook.dart';
import '../ui/theme.dart';
import '../ui/widgets/photo_image.dart' show keepPhotoBytes;
import '../ui/widgets/sign_info.dart' show WordBreakdown;
import 'area_callout.dart';
import 'photo_explorer.dart';
import 'quality/frame_analyzer.dart' show NRect;
import 'region.dart';
import 'sign_ai.dart';
import 'sign_reader.dart';
import 'sign_language.dart';
import 'web_ocr.dart';

/// Web build: ML Kit and the live camera are phone-only, so the browser
/// takes a photo (or picks one) and reads it with [WebOcr]; the text then
/// opens in the same photo analysis as the phone app, with meanings from
/// the app's own sign dictionary instead of a translator.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    WebOcr.instance.warmUp();
  }

  Future<void> _read(ImageSource source) async {
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: source);
    } catch (e) {
      _snack("Couldn't open the photo.");
      return;
    }
    if (file == null || !mounted) return;
    setState(() => _reading = true);
    try {
      // Made ready only: the learner chooses the area to read.
      final result = await WebOcr.instance.prepare(await file.readAsBytes());
      if (!mounted) return;
      setState(() => _reading = false);
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WebScanResultPage(result: result)));
    } catch (e) {
      debugPrint('Reading the photo failed: $e');
      if (!mounted) return;
      setState(() => _reading = false);
      _snack("Couldn't read the text. Check your internet connection and try again.");
    }
  }

  void _snack(String key) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.t(key))));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: Colors.white70, height: 1.45);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(children: [
                IconButton(
                  tooltip: context.t('Close'),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF1A1E1B),
                    foregroundColor: Colors.white,
                    side: BorderSide(color: Colors.white.withValues(alpha: .12)),
                  ),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF111412),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: Colors.white.withValues(alpha: .08)),
                  ),
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(28),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const Icon(Icons.photo_camera_outlined, size: 56, color: AppTheme.lime),
                          const SizedBox(height: 14),
                          Text(context.t('Read a sign'),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 8),
                          if (_reading) ...[
                            const SizedBox(height: 12),
                            const Center(child: CircularProgressIndicator(color: AppTheme.lime)),
                            const SizedBox(height: 16),
                            // Only made ready: the reading comes after the learner
                            // chooses the area.
                            Text(context.t('Opening the photo…'),
                                key: const ValueKey('web-scan-reading'),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleMedium?.copyWith(color: Colors.white)),
                          ] else ...[
                            Text(
                              context.t('Take or choose a photo of a sign to read its Korean. In the browser, reading is slower and less accurate than in the phone app.'),
                              textAlign: TextAlign.center,
                              style: muted,
                            ),
                            const SizedBox(height: 22),
                            FilledButton.icon(
                              key: const ValueKey('web-scan-camera'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.lime,
                                foregroundColor: AppTheme.onLime,
                                minimumSize: const Size.fromHeight(52),
                              ),
                              icon: const Icon(Icons.photo_camera_rounded),
                              label: Text(context.t('Take a photo')),
                              onPressed: () => _read(ImageSource.camera),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              key: const ValueKey('web-scan-gallery'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(color: Colors.white.withValues(alpha: .3)),
                                minimumSize: const Size.fromHeight(52),
                              ),
                              icon: const Icon(Icons.photo_library_outlined),
                              label: Text(context.t('Choose a photo')),
                              onPressed: () => _read(ImageSource.gallery),
                            ),
                          ],
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Photo analysis of a photo taken in the browser: the learner drags out an
/// area, only that part is read, and the text found there shows how to say
/// it and what it means, as far as the sign dictionary knows.
class WebScanResultPage extends ConsumerStatefulWidget {
  const WebScanResultPage({super.key, required this.result});

  final WebOcrResult result;

  @override
  ConsumerState<WebScanResultPage> createState() => _WebScanResultPageState();
}

class _WebScanResultPageState extends ConsumerState<WebScanResultPage> {
  /// Tells this photo's saved words apart from other photos'.
  final _stamp = DateTime.now().millisecondsSinceEpoch;

  /// The text read in each area dragged out (its box), newest last.
  final _found = <WebOcrLine>[];

  /// The sign analysis's reading of each area it read, by index.
  final _ai = <int, SignReading>{};

  /// Why Gemini did not read the areas read on the device instead (no
  /// server, no key), told with them.
  String? _noAnalysis;

  /// Reads only [box]: with the sign analysis (Gemini, on the server) when
  /// there is one, else in the browser, its lines in reading order as one
  /// text.
  Future<int?> _readRegion(NRect box) async {
    final ui = ref.read(settingsProvider).uiLanguage;
    final reading = await readSelectedArea(
      photo: () async => widget.result.bytes,
      box: box,
      ai: ref.read(signAiProvider),
      lang: meaningLanguageFor(targetLanguageFor(ui)),
      explainIn: ui,
      noAnalysis: (why) => _noAnalysis = why,
    );
    if (reading != null) {
      setState(() {
        _found.add(WebOcrLine(reading.text, box));
        _ai[_found.length - 1] = reading;
      });
      return _found.length - 1;
    }
    final lines = await WebOcr.instance.readRegion(widget.result.bytes, box);
    if (lines.isEmpty) return null;
    final order = readingOrder([for (var i = 0; i < lines.length; i++) i], [for (final l in lines) l.box]);
    setState(() => _found.add(WebOcrLine(order.map((i) => lines[i].text).join(' '), box)));
    return _found.length - 1;
  }

  static String? _langOf(String text) =>
      languageFromScript(text) ?? (RegExp('[A-Za-z]').hasMatch(text) ? 'en' : null);

  /// [text]'s meaning in [lang]: the study card with exactly this text, or
  /// the glossary when the whole line is one known word.
  String? _meaning(String text, String lang) {
    final plain = text.replaceAll(' ', '');
    for (final c in ref.read(allCardsProvider)) {
      if (c.textKo.replaceAll(' ', '') == plain && c.meaning.isNotEmpty) return localized(c.meaning, lang);
    }
    final parts = ref.read(glossaryProvider).split(text);
    if (parts.length == 1 && parts.first.gloss.isNotEmpty) return localized(parts.first.gloss, lang);
    return null;
  }

  String _wordId(int i) => 'scan:web:$_stamp:${_found[i].text}';

  /// The photo kept in the browser once a word from it is saved, so the word
  /// book shows the sign it was read from, the word outlined.
  SignPhoto? _kept;

  Future<SignPhoto?> _keepPhoto() async {
    if (_kept != null) return _kept;
    final r = widget.result;
    try {
      final key = 'web-photo-$_stamp';
      final file = await keepPhotoBytes(r.bytes, '$key.jpg');
      return _kept = SignPhoto(
        key: key,
        file: file,
        width: r.size.width.round(),
        height: r.size.height.round(),
        areas: [for (final l in _found) PhotoAreaInfo(box: l.box, text: l.text, lang: _langOf(l.text))],
      );
    } catch (e) {
      // No photo storage in this browser: the word is saved without it.
      debugPrint('Could not keep the photo: $e');
      return null;
    }
  }

  Future<void> _saveWord(int i, String? meaning) async {
    final line = _found[i];
    final words = ref.read(wordbookProvider.notifier);
    final id = _wordId(i);
    if (words.contains(id)) {
      words.remove(id);
      _snack('Removed from my word book');
      return;
    }
    final photo = await _keepPhoto();
    if (!mounted) return;
    words.save(WordEntry(id: id, text: line.text, meaning: meaning ?? '', savedAt: DateTime.now(), photo: photo, box: line.box));
    _snack('Saved to my word book');
  }

  void _snack(String key) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(context.t(key))));

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final theme = Theme.of(context);
    final ui = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final target = targetLanguageFor(ui);
    ref.watch(allCardsProvider);
    ref.watch(glossaryProvider);
    final photo = Image.memory(r.bytes, fit: BoxFit.fill, gaplessPlayback: true);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.t('Photo analysis')),
          Text(context.t('Drag over the text you want to analyze.'), style: theme.textTheme.bodySmall),
        ]),
      ),
      body: PhotoExplorer(
              image: photo,
              imageSize: r.size,
              areas: [for (final l in _found) PhotoArea(l.text, l.box)],
              onRegion: _readRegion,
              calloutBuilder: (context, i) {
                final text = _found[i].text;
                final lang = _langOf(text);
                final ai = _ai[i];
                return AreaCallout(
                  text: text,
                  // A sign in Latin letters is not handled as Korean.
                  lang: ai != null ? readingLanguage(ai) : lang,
                  said: ai == null ? null : readingSaid(ai),
                  target: target,
                  translation: ai?.meaning ?? (lang == 'ko' ? _meaning(text, ui) : null),
                  english: ai?.meaning ?? (lang == 'ko' ? _meaning(text, 'en') : null),
                  pending: context.t('Not in the sign dictionary'),
                  unknown: context.t('Not in the sign dictionary'),
                  note: ai != null
                      ? (ai.explanation.isEmpty ? null : ai.explanation)
                      : lang == 'ko'
                          ? AreaCallout.tipFor(text, ref.read(allCardsProvider), target)
                          : null,
                );
              },
              areaBuilder: (context, i) {
                final text = _found[i].text;
                final ai = _ai[i];
                final saved = ref.watch(wordbookProvider.select((l) => l.any((e) => e.id == _wordId(i))));
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (ai != null) ...[AiReadingNote(reading: ai), const SizedBox(height: 10), SignQuiz(reading: ai), const SizedBox(height: 6)]
                  // Not Gemini's reading: the browser's own, said as such.
                  else ...[DeviceOcrNote(why: _noAnalysis), const SizedBox(height: 8)],
                  if ((ai != null ? readingLanguage(ai) : _langOf(text)) == 'ko') WordBreakdown(text),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFF5B400)),
                    label: Text(context.t('Word book')),
                    onPressed: () => _saveWord(i, ai?.meaning ?? (_langOf(text) == 'ko' ? _meaning(text, ui) : null)),
                  ),
                ]);
              },
            ),
    );
  }
}
