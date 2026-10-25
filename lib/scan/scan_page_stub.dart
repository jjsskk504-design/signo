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
      final result = await WebOcr.instance.read(await file.readAsBytes());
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
                            Text(context.t('Reading the text…'),
                                key: const ValueKey('web-scan-reading'),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleMedium?.copyWith(color: Colors.white)),
                            const SizedBox(height: 6),
                            Text(context.t('The first time, the text reader (a few MB) is downloaded.'),
                                textAlign: TextAlign.center, style: muted),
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

/// Photo analysis of a photo read in the browser: tap any line found to see
/// how to say it and what it means, as far as the sign dictionary knows.
class WebScanResultPage extends ConsumerStatefulWidget {
  const WebScanResultPage({super.key, required this.result});

  final WebOcrResult result;

  @override
  ConsumerState<WebScanResultPage> createState() => _WebScanResultPageState();
}

class _WebScanResultPageState extends ConsumerState<WebScanResultPage> {
  /// Tells this photo's saved words apart from other photos'.
  final _stamp = DateTime.now().millisecondsSinceEpoch;

  /// The largest line, as the most likely sign name.
  int? get _largest {
    final lines = widget.result.lines;
    if (lines.isEmpty) return null;
    var best = 0;
    for (var i = 1; i < lines.length; i++) {
      if (lines[i].box.area > lines[best].box.area) best = i;
    }
    return best;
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

  String _wordId(int i) => 'scan:web:$_stamp:${widget.result.lines[i].text}';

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
        areas: [for (final l in r.lines) PhotoAreaInfo(box: l.box, text: l.text, lang: _langOf(l.text))],
      );
    } catch (e) {
      // No photo storage in this browser: the word is saved without it.
      debugPrint('Could not keep the photo: $e');
      return null;
    }
  }

  Future<void> _saveWord(int i, String? meaning) async {
    final line = widget.result.lines[i];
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
          if (r.lines.isNotEmpty) Text(context.t('Tap text in the photo'), style: theme.textTheme.bodySmall),
        ]),
      ),
      body: r.lines.isEmpty
          // The last button clears the system navigation bar.
          ? ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom), children: [
              AspectRatio(
                aspectRatio: r.size.width / r.size.height,
                child: ClipRRect(borderRadius: BorderRadius.circular(16), child: photo),
              ),
              const SizedBox(height: 16),
              Text(context.t("We couldn't find any text"), style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(context.t("• Move closer\n• Face the sign straight on\n• Make sure it's well lit")),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.t('Try again'))),
            ])
          : PhotoExplorer(
              image: photo,
              imageSize: r.size,
              areas: [for (final l in r.lines) PhotoArea(l.text, l.box)],
              initial: _largest,
              calloutBuilder: (context, i) {
                final text = r.lines[i].text;
                final lang = _langOf(text);
                return AreaCallout(
                  text: text,
                  lang: lang,
                  target: target,
                  translation: lang == 'ko' ? _meaning(text, ui) : null,
                  english: lang == 'ko' ? _meaning(text, 'en') : null,
                  pending: context.t('Not in the sign dictionary'),
                  unknown: context.t('Not in the sign dictionary'),
                  note: lang == 'ko' ? AreaCallout.tipFor(text, ref.read(allCardsProvider), target) : null,
                );
              },
              areaBuilder: (context, i) {
                final text = r.lines[i].text;
                final saved = ref.watch(wordbookProvider.select((l) => l.any((e) => e.id == _wordId(i))));
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_langOf(text) == 'ko') WordBreakdown(text),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFF5B400)),
                    label: Text(context.t('Word book')),
                    onPressed: () => _saveWord(i, _langOf(text) == 'ko' ? _meaning(text, ui) : null),
                  ),
                ]);
              },
            ),
    );
  }
}
