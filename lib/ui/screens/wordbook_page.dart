import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../models/word_entry.dart';
import '../../state/wordbook.dart';
import '../widgets/chip_label.dart';
import '../widgets/word_widgets.dart';
import 'wordbook_review_page.dart';

/// "내 단어장": every saved word with its sign, meaning and how well it is
/// known. Search, filter by status, review the unknown ones or everything
/// with frequently missed words first, and unsave.
class WordbookPage extends ConsumerStatefulWidget {
  const WordbookPage({super.key});

  @override
  ConsumerState<WordbookPage> createState() => _WordbookPageState();
}

class _WordbookPageState extends ConsumerState<WordbookPage> {
  final _search = TextEditingController();
  WordStatus? _filter;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _review(List<WordEntry> words) {
    if (words.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.t('No words to review here.'))));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WordbookReviewPage(words: reviewOrder(words))));
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(wordbookProvider);
    final theme = Theme.of(context);
    final q = _search.text.trim().toLowerCase();
    final counts = {for (final s in WordStatus.values) s: all.where((e) => e.status == s).length};
    final shown = [
      for (final e in all)
        if ((_filter == null || e.status == _filter) &&
            (q.isEmpty || e.text.toLowerCase().contains(q) || e.meaning.toLowerCase().contains(q)))
          e,
    ];
    final unknown = all.where((e) => e.status == WordStatus.unknown).toList();

    return Scaffold(
      appBar: AppBar(title: Text(context.t('My word book'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: all.isEmpty
              ? const _Empty()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.psychology_alt_outlined),
                          label: FittedBox(child: Text(context.t('Review unknown words · {n}', {'n': unknown.length}))),
                          onPressed: () => _review(unknown),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.replay),
                      label: Text(context.t('Review all, most missed first')),
                      onPressed: () => _review(all),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: context.t('Search saved words'),
                        border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
                        isDense: true,
                        suffixIcon: q.isEmpty
                            ? null
                            : IconButton(
                                tooltip: context.t('Clear'),
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(_search.clear),
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      ChoiceChip(
                        label: ChipLabel(context.t('All · {n}', {'n': all.length})),
                        selected: _filter == null,
                        onSelected: (_) => setState(() => _filter = null),
                      ),
                      for (final s in WordStatus.values)
                        ChoiceChip(
                          label: ChipLabel('${context.t(WordStatusChip.label(s))} · ${counts[s]}'),
                          selected: _filter == s,
                          onSelected: (_) => setState(() => _filter = _filter == s ? null : s),
                        ),
                    ]),
                    const SizedBox(height: 12),
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Text(context.t('No saved words match.'), textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                      ),
                    for (final e in shown) ...[_WordTile(entry: e), const SizedBox(height: 8)],
                  ],
                ),
        ),
      ),
    );
  }
}

class _WordTile extends ConsumerWidget {
  const _WordTile({required this.entry});

  final WordEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WordbookReviewPage(words: [entry]))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(width: 76, height: 60, child: WordPicture(entry: entry, outline: false)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(entry.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text(entry.meaning.isEmpty ? '—' : entry.meaning,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 4),
                Row(children: [
                  WordStatusChip(entry.status),
                  if (entry.wrong > 0) ...[
                    const SizedBox(width: 6),
                    Text(context.tn(entry.wrong, 'Missed {n} time', 'Missed {n} times'), style: theme.textTheme.labelSmall),
                  ],
                ]),
              ]),
            ),
            WordStarButton(id: entry.id, entry: () => entry),
          ]),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.star_outline_rounded, size: 56, color: Color(0xFFF5B400)),
        const SizedBox(height: 12),
        Text(context.t('No saved words yet'), style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(
          context.t('Tap ☆ on a card, on text in photo analysis or on a community post to save the word here with its sign.'),
          style: theme.textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
      ]),
    );
  }
}
