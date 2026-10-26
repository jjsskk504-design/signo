import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/romanizer.dart';
import '../../l10n/strings.dart';
import '../../models/word_entry.dart';
import '../../state/providers.dart';
import '../../state/tts.dart';
import '../../state/wordbook.dart';
import '../theme.dart';
import '../widgets/word_widgets.dart';
import 'wordbook_review_page.dart';

/// "내 단어장": every saved word with its sign, meaning and how well it is
/// known. Search, filter by status, review the unknown ones or everything
/// with frequently missed words first, hear a word, and unsave.
class WordbookPage extends ConsumerStatefulWidget {
  const WordbookPage({super.key, this.pushed = false});

  /// Opened over the tabs (from study or the profile): a way back beside
  /// the title, and the page's own bottom edge.
  final bool pushed;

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
    final scheme = theme.colorScheme;
    final q = _search.text.trim().toLowerCase();
    final counts = {for (final s in WordStatus.values) s: all.where((e) => e.status == s).length};
    final shown = [
      for (final e in all)
        if ((_filter == null || e.status == _filter) &&
            (q.isEmpty || e.text.toLowerCase().contains(q) || e.meaning.toLowerCase().contains(q)))
          e,
    ];
    final unknown = all.where((e) => e.status == WordStatus.unknown).toList();
    final round = OutlineInputBorder(
      borderRadius: BorderRadius.circular(99),
      borderSide: BorderSide(color: scheme.onSurface.withValues(alpha: .25), width: 1.4),
    );

    final title = Text(context.t('My word book'), style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900));
    return Scaffold(
      backgroundColor: widget.pushed ? null : Colors.transparent,
      body: DecoratedBox(
        decoration: AppTheme.page(scheme),
        child: SafeArea(
          bottom: widget.pushed,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 14, 16, widget.pushed ? 24 : 100),
                children: [
                  if (widget.pushed)
                    Row(children: [
                      IconButton(
                        key: const ValueKey('wordbook-back'),
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 4),
                      Expanded(child: title),
                    ])
                  else
                    title,
                  const SizedBox(height: 16),
                  if (all.isEmpty)
                    const _Empty()
                  else ...[
                    _ReviewCard(
                      key: const ValueKey('review-unknown'),
                      lime: true,
                      icon: Icons.lightbulb_outline_rounded,
                      title: context.t('Review unknown words · {n}', {'n': unknown.length}),
                      subtitle: context.t('Only the words you have not learned yet'),
                      onTap: () => _review(unknown),
                    ),
                    const SizedBox(height: 12),
                    _ReviewCard(
                      key: const ValueKey('review-all'),
                      lime: false,
                      icon: Icons.sync_rounded,
                      title: context.t('Review all, most missed first'),
                      subtitle: context.t('Every word you have saved'),
                      onTap: () => _review(all),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.search_rounded)),
                        hintText: context.t('Search saved words'),
                        filled: true,
                        fillColor: scheme.onSurface.withValues(alpha: .03),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                        border: round,
                        enabledBorder: round,
                        focusedBorder: round.copyWith(borderSide: BorderSide(color: scheme.primary, width: 1.6)),
                        suffixIcon: q.isEmpty
                            ? null
                            : IconButton(
                                tooltip: context.t('Clear'),
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(_search.clear),
                              ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      _Filter(
                        label: context.t('All · {n}', {'n': all.length}),
                        selected: _filter == null,
                        onTap: () => setState(() => _filter = null),
                      ),
                      for (final s in WordStatus.values)
                        _Filter(
                          label: '${context.t(WordStatusChip.label(s))} · ${counts[s]}',
                          selected: _filter == s,
                          onTap: () => setState(() => _filter = _filter == s ? null : s),
                        ),
                    ]),
                    const SizedBox(height: 16),
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Text(context.t('No saved words match.'), textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                      ),
                    for (final e in shown) ...[_WordTile(entry: e), const SizedBox(height: 12)],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A review action as a wide card: lime for the unknown words, dark green
/// for everything.
class _ReviewCard extends StatelessWidget {
  const _ReviewCard({super.key, required this.lime, required this.icon, required this.title, required this.subtitle, required this.onTap});

  final bool lime;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final fg = lime ? scheme.onPrimary : scheme.onSurface;
    final radius = BorderRadius.circular(24);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [if (lime && dark) BoxShadow(color: scheme.primary.withValues(alpha: .22), blurRadius: 24, spreadRadius: -2, offset: const Offset(0, 6))],
      ),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: lime
                ? AppTheme.actionGradient(scheme)
                : (dark
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF15261A), Color(0xFF0E1611)],
                      )
                    : null),
            color: lime || dark ? null : scheme.surfaceContainerLowest,
            borderRadius: radius,
            border: lime ? null : Border.all(color: scheme.primary.withValues(alpha: .35), width: 1.2),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 12, 18),
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: lime ? scheme.onPrimary : scheme.onSurface.withValues(alpha: .04),
                    border: lime ? null : Border.all(color: scheme.onSurface.withValues(alpha: .2), width: 1.4),
                  ),
                  child: Icon(icon, color: lime ? scheme.primary : scheme.onSurface, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        maxLines: 2, style: theme.textTheme.titleMedium?.copyWith(color: fg, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 2),
                    Text(subtitle, maxLines: 2, style: theme.textTheme.bodyMedium?.copyWith(color: fg.withValues(alpha: .75))),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: fg, size: 30),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A filter pill; the chosen one is outlined and written in the accent.
class _Filter extends StatelessWidget {
  const _Filter({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = selected ? scheme.primary : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? scheme.primary.withValues(alpha: .1) : scheme.onSurface.withValues(alpha: .03),
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? scheme.primary : scheme.onSurface.withValues(alpha: .18),
            width: selected ? 2 : 1.2,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (selected) ...[Icon(Icons.check_rounded, size: 18, color: fg), const SizedBox(width: 6)],
              Text(label, maxLines: 1, style: theme.textTheme.labelLarge?.copyWith(color: fg, fontWeight: FontWeight.w800, height: 1.3)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A saved word as a wide card: its sign picture, the word with its sound,
/// reading and meaning and how well it is known, and the star and a chevron.
/// The card opens the word on its own to review.
class _WordTile extends ConsumerWidget {
  const _WordTile({required this.entry});

  final WordEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final card = entry.cardId == null ? null : ref.watch(allCardsProvider).where((c) => c.id == entry.cardId).firstOrNull;
    final reading = card?.romanization ?? const Romanizer().romanize(entry.text);
    void open() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WordbookReviewPage(words: [entry])));
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.primary.withValues(alpha: .22)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('word-${entry.id}'),
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(width: 104, height: 92, child: WordPicture(entry: entry, outline: false, fit: BoxFit.cover)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(entry.text,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 6),
                  SizedBox.square(
                    dimension: 34,
                    child: IconButton(
                      tooltip: context.t('Play pronunciation'),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.onSurface.withValues(alpha: .05),
                        side: BorderSide(color: scheme.onSurface.withValues(alpha: .15)),
                      ),
                      icon: const Icon(Icons.volume_up_rounded, size: 18),
                      onPressed: () => ref.read(pronouncerProvider).speak(entry.text),
                    ),
                  ),
                ]),
                if (reading.isNotEmpty)
                  Text(reading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
                Text(entry.meaning.isEmpty ? '—' : entry.meaning,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  WordStatusChip(entry.status),
                  if (entry.wrong > 0) Text(context.tn(entry.wrong, 'Missed {n} time', 'Missed {n} times'), style: theme.textTheme.labelSmall),
                ]),
              ]),
            ),
            WordStarButton(id: entry.id, entry: () => entry),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.onSurface.withValues(alpha: .04),
                border: Border.all(color: scheme.onSurface.withValues(alpha: .15)),
              ),
              child: Icon(Icons.chevron_right_rounded, color: scheme.onSurface),
            ),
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 48),
      child: Column(children: [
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
