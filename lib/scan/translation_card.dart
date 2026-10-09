import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/romanizer.dart';
import '../state/tts.dart';
import '../ui/widgets/sign_info.dart' show WordBreakdown;
import 'sign_language.dart';
import 'sign_translator.dart';

enum TranslationState { checking, needsPack, downloading, translating, done, same, numbers, unsupported, unknown, failed }

/// Original sign text, its language, and the translation into the app
/// language (FR-OCR-12). Korean text also gets romanization and
/// pronunciation, as on study cards. The language can be corrected.
class TranslationCard extends ConsumerStatefulWidget {
  const TranslationCard({
    super.key,
    required this.text,
    required this.from,
    required this.to,
    this.guessed = false,
    this.showText = true,
    required this.onLanguage,
    this.onTranslated,
  });

  final String text;

  /// Source language code, or null when unknown.
  final String? from;

  /// The app language (translation target).
  final String to;
  final bool guessed;

  /// False when the text is already on screen (the photo callout).
  final bool showText;
  final ValueChanged<String> onLanguage;

  /// Receives the translation once it is ready.
  final ValueChanged<String>? onTranslated;

  @override
  ConsumerState<TranslationCard> createState() => _TranslationCardState();
}

class _TranslationCardState extends ConsumerState<TranslationCard> {
  TranslationState _state = TranslationState.checking;
  String? _translation;
  List<String> _missing = const [];

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final from = widget.from;
    if (from == null) {
      return _set(ScriptCounts.of(widget.text).letters == 0 ? TranslationState.numbers : TranslationState.unknown);
    }
    if (from == widget.to) return _set(TranslationState.same);
    if (!SignTranslator.supports(from) || !SignTranslator.supports(widget.to)) {
      return _set(TranslationState.unsupported);
    }
    _set(TranslationState.checking);
    try {
      _missing = await ref.read(signTranslatorProvider).missingPacks(from, widget.to);
    } catch (_) {
      return _set(TranslationState.failed);
    }
    if (_missing.isNotEmpty) return _set(TranslationState.needsPack);
    await _translate();
  }

  Future<void> _download() async {
    _set(TranslationState.downloading);
    try {
      await ref.read(signTranslatorProvider).download(_missing);
    } catch (_) {
      return _set(TranslationState.failed);
    }
    _missing = const [];
    await _translate();
  }

  Future<void> _translate() async {
    _set(TranslationState.translating);
    try {
      _translation = await ref.read(signTranslatorProvider).translate(widget.text, from: widget.from!, to: widget.to);
      _set(TranslationState.done);
      if (mounted) widget.onTranslated?.call(_translation!);
    } catch (_) {
      _set(TranslationState.failed);
    }
  }

  void _set(TranslationState s) {
    if (mounted) setState(() => _state = s);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium;
    final from = widget.from;
    final korean = from == 'ko';
    final packs = _missing.map((c) => languageNameIn(context.lang, c)).join(context.t(' and '));
    final body = switch (_state) {
      TranslationState.checking || TranslationState.translating => const LinearProgressIndicator(),
      TranslationState.done => Text(_translation ?? '', style: theme.textTheme.titleLarge),
      TranslationState.same => Text(context.t('Already in your language'), style: muted),
      TranslationState.numbers => Text(context.t('Numbers only, nothing to translate'), style: muted),
      TranslationState.unknown => Text(context.t("We couldn't tell the language. Choose it above."), style: muted),
      TranslationState.unsupported =>
        Text(context.t("Translation from {from} isn't available yet.", {'from': languageNameIn(context.lang, from ?? '')}), style: muted),
      TranslationState.needsPack => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            context.t('To translate, download the {packs} language pack once (about 30 MB each). After that it works offline.',
                {'packs': packs}),
            style: muted,
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(onPressed: _download, icon: const Icon(Icons.download), label: Text(context.t('Download'))),
        ]),
      TranslationState.downloading => Row(children: [
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Expanded(child: Text(context.t('Downloading {packs}…', {'packs': packs}), style: muted)),
        ]),
      TranslationState.failed => Row(children: [
          Expanded(child: Text(context.t("Couldn't translate. Check your connection and try again."), style: muted)),
          TextButton(onPressed: _start, child: Text(context.t('Retry'))),
        ]),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.showText) Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.text, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                if (korean) ...[
                  const SizedBox(height: 4),
                  Text(const Romanizer().romanize(widget.text),
                      style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.secondary)),
                ],
              ]),
            ),
            if (korean)
              IconButton.filledTonal(
                tooltip: context.t('Play pronunciation'),
                icon: const Icon(Icons.volume_up),
                onPressed: () => ref.read(pronouncerProvider).speak(widget.text),
              ),
          ]),
          if (_state != TranslationState.numbers) ...[
            if (widget.showText) const SizedBox(height: 6),
            PopupMenuButton<String>(
              tooltip: context.t('Change the language'),
              onSelected: widget.onLanguage,
              itemBuilder: (_) => [
                for (final e in languageNames.entries)
                  if (SignTranslator.supports(e.key)) PopupMenuItem(value: e.key, child: Text(e.value)),
              ],
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.translate, size: 16, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    from == null
                        ? context.t('Choose the language')
                        : context.t(widget.guessed ? '{from} (guess) → {to}' : '{from} → {to}',
                            {'from': languageNameIn(context.lang, from), 'to': languageNameIn(context.lang, widget.to)}),
                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                Icon(Icons.arrow_drop_down, size: 18, color: theme.colorScheme.onSurfaceVariant),
              ]),
            ),
          ],
          const Divider(height: 20),
          body,
          if (korean) WordBreakdown(widget.text),
        ]),
      ),
    );
  }
}
