import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import 'photo_explorer.dart';
import 'quality/frame_analyzer.dart' show NRect;
import 'region.dart';
import 'sign_ai.dart';
import 'sign_language.dart' show languageFromScript;

/// Reads the area [box] (0–1) of [photo] the learner dragged out:
///
/// 1. cuts it out and checks it (too small, blurry, dark): a photo problem
///    is said as such ([RegionTrouble.quality]) and nothing is read;
/// 2. asks the server's sign analysis ([ai], Gemini), the meaning in
///    [lang] and the notes in [explainIn]: a reading, or why there is
///    none: unclear photo, or no sign or text there
///    ([RegionTrouble.unreadable]); nothing is ever guessed;
/// 3. null when there is no analysis here: the caller reads the area its
///    own way, told why by [noAnalysis] ([noAnalysisServer] or
///    [noAnalysisKey]) so it can say its reading is not Gemini's.
///
/// Errors reaching it (the connection, a timeout, the usage limit) are
/// [RegionTrouble.failed], to try again.
Future<SignReading?> readSelectedArea({
  required Future<Uint8List> Function() photo,
  required NRect box,
  required SignAi? ai,
  required String lang,
  required String explainIn,
  ValueChanged<String>? noAnalysis,
}) async {
  final watch = Stopwatch()..start();
  final bytes = await photo();
  final loadMs = watch.elapsedMilliseconds;
  // The area with a margin, small enough to send quickly (prepareForAnalysis).
  final prepared = await compute(prepareForAnalysis, (bytes, box));
  final prepareMs = watch.elapsedMilliseconds - loadMs;
  switch (prepared.issue) {
    case RegionIssue.tooSmall:
      throw const RegionMessage(tooSmallMessage, RegionTrouble.quality);
    case RegionIssue.blurry:
      throw const RegionMessage(blurryMessage, RegionTrouble.quality);
    case RegionIssue.dark:
      throw const RegionMessage("The photo is too dark to read the letters accurately.", RegionTrouble.quality);
    case null:
  }
  if (ai == null) {
    noAnalysis?.call(noAnalysisServer);
    return null;
  }
  final SignReading reading;
  final sent = watch.elapsedMilliseconds;
  try {
    reading = await ai.analyze(prepared.jpeg, lang, explainIn: explainIn);
    final requestMs = watch.elapsedMilliseconds - sent;
    // Where the time went (the browser's console, or the app's log): the
    // photo, cutting the area out, the request, and Gemini within it.
    debugPrint('[analyze] photo $loadMs ms · prepare $prepareMs ms (${prepared.size.width.toInt()}×${prepared.size.height.toInt()}, '
        '${(prepared.jpeg.length / 1024).toStringAsFixed(0)} KB) · request $requestMs ms '
        '(server ${reading.serverMs ?? '-'} ms, Gemini ${reading.geminiMs ?? '-'} ms, ${reading.model.isEmpty ? '-' : reading.model}) · '
        'total ${watch.elapsedMilliseconds} ms');
  } on SignAiError catch (e) {
    debugPrint('[analyze] photo $loadMs ms · prepare $prepareMs ms · request failed after ${watch.elapsedMilliseconds - sent} ms: ${e.code}');
    if (e.unavailable) {
      noAnalysis?.call(noAnalysisKey);
      return null;
    }
    throw RegionMessage(e.message, RegionTrouble.failed);
  }
  return switch (reading.status) {
    'ok' => reading,
    'blurry' => throw const RegionMessage(blurryMessage, RegionTrouble.quality),
    'too_small' => throw const RegionMessage(tooSmallMessage, RegionTrouble.quality),
    'not_a_sign' => throw const RegionMessage(
        'No sign was found in the selected area. Take the photo again so the sign shows clearly.', RegionTrouble.unreadable),
    _ => throw const RegionMessage(
        "The text in the selected area couldn't be read for sure. Select the letters again.", RegionTrouble.unreadable),
  };
}

/// Why there is no Gemini analysis: this copy of the app has no analysis
/// server (an Artifact page, say), or the server has no Gemini key.
const noAnalysisServer = 'Gemini analysis is off: this copy of the app has no analysis server.';
const noAnalysisKey = 'Gemini analysis is off: no Gemini API key is set on the server.';

/// The language of a reading's text: Korean when it has Hangul in it (a
/// sign in two scripts, say), else what its letters say, English for Latin
/// letters; null for numbers only.
String? readingLanguage(SignReading r) =>
    languageFromScript(r.text) ?? (RegExp('[A-Za-z]').hasMatch(r.text) ? 'en' : null);

/// How to say a reading's text: the analysis's romanization of Korean, or
/// the Hangul spelling of a sign in another script (an English brand name);
/// null when it gave none.
String? readingSaid(SignReading r) {
  final said = (readingLanguage(r) == 'ko' ? r.reading : r.hangul).trim();
  return said.isEmpty ? null : said;
}

/// The language a reading's meaning is asked in, for an app showing
/// translations in [target]: English when that is Korean (the sign's own
/// language), as the photo analysis shows it.
String meaningLanguageFor(String target) => target == 'ko' ? 'en' : target;

const blurryMessage = "The photo is blurry, so the letters can't be read accurately.";
const tooSmallMessage = 'The letters in the selected area are too small. Select a little larger.';

/// The study question made from a reading: what the sign says means, with
/// the meanings to choose from. The answer is the meaning read; choosing
/// only shows whether it was right (the study's own answers, 아는 간판 and
/// the rest, are not touched).
class SignQuiz extends StatefulWidget {
  const SignQuiz({super.key, required this.reading});

  final SignReading reading;

  @override
  State<SignQuiz> createState() => _SignQuizState();
}

class _SignQuizState extends State<SignQuiz> {
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = widget.reading;
    if (r.choices.length < 2) return const SizedBox.shrink();
    final done = _picked != null;
    return Column(key: const ValueKey('sign-quiz'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.t('What does “{text}” mean?', {'text': r.text}), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      for (final c in r.choices)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: OutlinedButton(
            key: ValueKey('quiz-choice-$c'),
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              side: BorderSide(
                color: !done
                    ? theme.colorScheme.outline
                    : c == r.answer
                        ? const Color(0xFF3CD43C)
                        : c == _picked
                            ? theme.colorScheme.error
                            : theme.colorScheme.outlineVariant,
                width: done && (c == r.answer || c == _picked) ? 2 : 1,
              ),
            ),
            onPressed: done ? null : () => setState(() => _picked = c),
            child: Row(children: [
              Expanded(child: Text(c)),
              if (done && c == r.answer) const Icon(Icons.check_circle_rounded, color: Color(0xFF3CD43C), size: 20),
              if (done && c == _picked && c != r.answer) Icon(Icons.cancel_rounded, color: theme.colorScheme.error, size: 20),
            ]),
          ),
        ),
      if (done)
        Text(
          context.t(_picked == r.answer ? 'Correct!' : 'The answer is “{answer}”.', {'answer': r.answer}),
          key: const ValueKey('quiz-result'),
          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
    ]);
  }
}

/// Where a reading came from, what kind of sign it is, and what the shop
/// or brand it names is: only what Gemini read or knows for sure; a name
/// it doesn't know is marked to check, nothing filled in.
class AiReadingNote extends StatelessWidget {
  const AiReadingNote({super.key, required this.reading});

  final SignReading reading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.auto_awesome_rounded, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 6),
        Expanded(child: Text(context.t('Read by Gemini AI. It can be wrong.'), style: muted)),
      ]),
      if (reading.signType.isNotEmpty) ...[
        const SizedBox(height: 6),
        Chip(
          key: const ValueKey('sign-type'),
          visualDensity: VisualDensity.compact,
          avatar: const Icon(Icons.storefront_rounded, size: 16),
          label: Text(reading.signType),
        ),
      ],
      if (_hasDetails(reading)) ...[
        const SizedBox(height: 8),
        _SignDetails(reading: reading),
      ],
    ]);
  }
}

bool _hasDetails(SignReading r) => r.name.isNotEmpty || r.hangul.isNotEmpty || r.placeType.isNotEmpty || r.offerings.isNotEmpty;

/// The shop or brand on the sign: its name, how it is read in Hangul, what
/// kind of place it is and what it mainly sells, each only when given.
class _SignDetails extends StatelessWidget {
  const _SignDetails({required this.reading});

  final SignReading reading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = reading;
    Widget row(String key, String label, String value) => Padding(
          key: ValueKey(key),
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 112,
              child: Text(context.t(label), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
            Expanded(child: Text(value, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
          ]),
        );
    return Column(key: const ValueKey('sign-details'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (r.name.isNotEmpty) row('detail-name', 'Sign name', r.name),
      if (r.hangul.isNotEmpty) row('detail-hangul', 'Read in Hangul', r.hangul),
      if (r.placeType.isNotEmpty) row('detail-type', 'Kind of place', r.placeType),
      if (r.offerings.isNotEmpty) row('detail-offerings', 'Main products and services', r.offerings.join(' · ')),
      // A name Gemini doesn't know: nothing made up, the rest to check.
      if (r.name.isNotEmpty && !r.knownPlace)
        Row(key: const ValueKey('detail-unverified'), children: [
          Icon(Icons.help_outline_rounded, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(context.t("What this shop or brand is and what it sells couldn't be confirmed. Check before relying on it."),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
        ]),
    ]);
  }
}

/// Says an area was read by the device's own text recognition, not by the
/// Gemini analysis, and why Gemini didn't read it ([why], an l10n key).
class DeviceOcrNote extends StatelessWidget {
  const DeviceOcrNote({super.key, this.why});

  final String? why;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final reason = why;
    return Column(key: const ValueKey('device-ocr'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.document_scanner_outlined, size: 16, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(child: Text(context.t('Read by the text recognition on this device, not by Gemini AI.'), style: muted)),
      ]),
      if (reason != null) ...[
        const SizedBox(height: 4),
        Row(children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: theme.colorScheme.error),
          const SizedBox(width: 6),
          Expanded(child: Text(context.t(reason), style: muted?.copyWith(color: theme.colorScheme.error))),
        ]),
      ],
    ]);
  }
}
