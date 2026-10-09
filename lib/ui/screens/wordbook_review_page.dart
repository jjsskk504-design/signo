import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/romanizer.dart';
import '../../l10n/strings.dart';
import '../../models/word_entry.dart';
import '../../state/tts.dart';
import '../../state/wordbook.dart';
import '../widgets/word_widgets.dart';

/// Reviews saved words: the sign photo first, so the learner recalls the
/// word, then the word and meaning, then "I knew it" or "I didn't".
/// Misses are counted, so frequently missed words come first next time.
class WordbookReviewPage extends ConsumerStatefulWidget {
  const WordbookReviewPage({super.key, required this.words});

  /// In review order.
  final List<WordEntry> words;

  @override
  ConsumerState<WordbookReviewPage> createState() => _WordbookReviewPageState();
}

class _WordbookReviewPageState extends ConsumerState<WordbookReviewPage> {
  int _index = 0;
  bool _revealed = false;
  int _knew = 0;

  void _answer(bool knew) {
    ref.read(wordbookProvider.notifier).review(widget.words[_index].id, knew: knew);
    setState(() {
      if (knew) _knew++;
      _index++;
      _revealed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = widget.words.length;
    if (_index >= total) return _Done(knew: _knew, total: total);
    final e = widget.words[_index];
    final korean = RegExp('[가-힣]').hasMatch(e.text);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('Review')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(6),
          child: LinearProgressIndicator(value: _index / total),
        ),
        actions: [
          Center(child: Text('${_index + 1} / $total', style: theme.textTheme.labelLarge)),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: WordPicture(key: ValueKey('picture-${e.id}'), entry: e),
                  ),
                ),
                const SizedBox(height: 16),
                if (!_revealed) ...[
                  Text(context.t('What does the sign say, and what does it mean?'),
                      textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text(context.t('Show the meaning')),
                    onPressed: () => setState(() => _revealed = true),
                  ),
                ] else ...[
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Flexible(
                      child: Text(e.text, textAlign: TextAlign.center, style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    if (korean)
                      IconButton(
                        tooltip: context.t('Play pronunciation'),
                        icon: const Icon(Icons.volume_up),
                        onPressed: () => ref.read(pronouncerProvider).speak(e.text),
                      ),
                  ]),
                  if (korean)
                    Text(const Romanizer().romanize(e.text),
                        textAlign: TextAlign.center, style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 6),
                  Text(e.meaning.isEmpty ? '—' : e.meaning, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.close),
                        label: Text(context.t("I didn't know")),
                        onPressed: () => _answer(false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.check),
                        label: Text(context.t('I knew it')),
                        onPressed: () => _answer(true),
                      ),
                    ),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Done extends StatelessWidget {
  const _Done({required this.knew, required this.total});

  final int knew;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('👏', style: TextStyle(fontSize: 56)),
            const SizedBox(height: 12),
            Text(context.t('Review done'), style: theme.textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(context.t('You knew {knew} of {total}.', {'knew': knew, 'total': total}), style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(context.t('Words you missed come first next time.'), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 24),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.t('Back to my word book'))),
          ]),
        ),
      ),
    );
  }
}
