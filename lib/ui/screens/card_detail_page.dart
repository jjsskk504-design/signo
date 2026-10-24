import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/my_signs_repository.dart';
import '../../domain/pronunciation.dart';
import '../../domain/romanizer.dart';
import '../../models/sign_card.dart';
import '../../scan/sign_language.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../../state/tts.dart';
import '../../state/wordbook.dart';
import '../theme.dart';
import '../../domain/study_stats.dart';
import '../widgets/card_faces.dart' show signFocus;
import '../widgets/difficulty_library.dart' show difficultyWords;
import '../widgets/photo_fill.dart';
import '../widgets/photo_image.dart';
import '../widgets/sign_editor_sheet.dart';
import '../widgets/sign_info.dart';
import '../widgets/signboard.dart';
import '../widgets/word_widgets.dart';
import 'card_photo_page.dart';
import 'session_screen.dart';

/// A sign on its own page (from the dictionary, a deck or the home card):
/// its photo with a way into photo analysis, the sign and its sound, tags,
/// the meaning and pronunciation, word-by-word breakdown and tip, saving it
/// to the word book, related signs from the same category, and studying it.
/// My Signs can be edited or deleted from the menu.
class CardDetailPage extends ConsumerWidget {
  const CardDetailPage({super.key, required this.cardId});

  final String cardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = ref.watch(allCardsProvider);
    final card = cards.where((c) => c.id == cardId).firstOrNull;
    if (card == null) return const Scaffold(body: SizedBox.shrink());
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    final p = ref.watch(progressProvider.select((s) => s.of(card.id)));
    final now = ref.watch(clockProvider)();
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final decks = [...?ref.watch(decksProvider).valueOrNull, ref.watch(myDeckProvider)];
    final deck = decks.where((d) => d.id == card.deckId).firstOrNull;
    final isMine = card.deckId == MySignsRepository.deckId;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final related = [for (final c in cards) if (c.deckId == card.deckId && c.id != card.id) c];

    String nextReview() {
      final due = p.dueAt;
      if (p.isNew || due == null) return context.t('Not studied yet');
      if (!due.isAfter(now)) return context.t('Due for review now');
      final d = due.difference(now);
      if (d.inDays >= 1) return context.tn(d.inDays, 'Next review in {n} day', 'Next review in {n} days');
      if (d.inHours >= 1) return context.t('Next review in {n} h', {'n': d.inHours});
      return context.t('Next review in {n} min', {'n': d.inMinutes.clamp(1, 59)});
    }

    // The photo when it has readable areas to explore.
    final explorable = photo != null && photo.areas.isNotEmpty ? photo : null;
    void explore() => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => CardPhotoPage(card: card, photo: explorable!, hideAnswer: false),
        ));

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (explorable != null || isMine)
            PopupMenuButton<VoidCallback>(
              icon: const Icon(Icons.more_horiz_rounded),
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                if (explorable != null)
                  PopupMenuItem(value: explore, child: Text(context.t('Explore photo · {n}', {'n': explorable.areas.length}))),
                if (isMine) ...[
                  PopupMenuItem(value: () => _edit(context, ref, card), child: Text(context.t('Edit'))),
                  PopupMenuItem(value: () => _delete(context, ref, card), child: Text(context.t('Delete'))),
                ],
              ],
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              SizedBox(
                height: 210,
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    flex: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: GestureDetector(
                        onTap: explorable != null ? explore : null,
                        child: photo != null
                            ? PhotoFill(photo: photo, fill: true, minShown: 0, keep: signFocus(card, photo))
                            : Signboard(card: card),
                      ),
                    ),
                  ),
                  if (explorable != null) ...[
                    const SizedBox(width: 8),
                    // A way into photo analysis, showing the rest of the photo.
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Material(
                          color: Colors.black,
                          child: InkWell(
                            onTap: explore,
                            child: Stack(fit: StackFit.expand, children: [
                              Opacity(opacity: .5, child: PhotoImage(explorable, fit: BoxFit.cover, cacheWidth: 240)),
                              Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(Icons.search_rounded, color: scheme.brightness == Brightness.dark ? AppTheme.lime : Colors.white),
                                const SizedBox(height: 4),
                                Text('${explorable.areas.length}',
                                    style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                              ]),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 18),
              Row(children: [
                Flexible(
                  child: Text(card.textKo, style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: context.t('Play pronunciation'),
                  icon: const Icon(Icons.volume_up_rounded),
                  onPressed: () => ref.read(pronouncerProvider).speak(card.textKo),
                ),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (deck != null) _Tag(localized(deck.title, lang)),
                _LevelTag(card: card),
                StatusChip(statusOf(p)),
                Text(nextReview(), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ]),
              const SizedBox(height: 14),
              _MeaningCard(card: card),
              SignInfo(card: card, header: false, center: false),
              const SizedBox(height: 14),
              _SaveButton(card: card),
              if (related.isNotEmpty) ...[
                const SizedBox(height: 24),
                _RelatedSigns(card: card, related: related),
              ],
              const SizedBox(height: 18),
              _LimeButton(
                key: const ValueKey('study-this'),
                label: context.t('Study this word'),
                trailing: Icons.chevron_right_rounded,
                onPressed: () {
                  if (ref.read(sessionProvider.notifier).startWith([card, ...related.take(4)])) {
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SessionScreen()));
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, SignCard card) async {
    final lang = targetLanguageFor(ref.read(settingsProvider).uiLanguage);
    final draft = await showSignEditor(
      context,
      korean: card.textKo,
      meaning: localized(card.meaning, lang),
      title: context.t('Edit sign'),
    );
    if (draft == null) return;
    ref.read(mySignsProvider.notifier).update(card.copyWith(
          textKo: draft.korean,
          romanization: const Romanizer().romanize(draft.korean),
          meaning: {...card.meaning, lang: draft.meaning}..removeWhere((_, v) => v.isEmpty),
        ));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, SignCard card) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.t('Delete “{text}”?', {'text': card.textKo})),
        content: Text(context.t('The card, its photo and its review history will be deleted.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.t('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.t('Delete'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    ref.read(mySignsProvider.notifier).remove(card.id);
    Navigator.of(context).pop();
  }
}

/// The sign's difficulty as a tag; a tap lets the learner change it.
class _LevelTag extends ConsumerWidget {
  const _LevelTag({required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final level = ref.watch(cardLevelsProvider)[card.id] ?? card.level;
    final now = SignDifficulty.ofLevel(level);
    return Material(
      key: const ValueKey('level-tag'),
      color: scheme.surfaceContainerHigh,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () async {
          final picked = await showDialog<SignDifficulty>(
            context: context,
            builder: (context) => SimpleDialog(
              title: Text(context.t('Difficulty')),
              children: [
                for (final d in SignDifficulty.values)
                  SimpleDialogOption(
                    key: ValueKey('level-${d.name}'),
                    onPressed: () => Navigator.of(context).pop(d),
                    child: Row(children: [
                      Icon(d == now ? Icons.radio_button_checked : Icons.radio_button_off, color: scheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(context.t(difficultyWords(d).$1), style: Theme.of(context).textTheme.titleSmall),
                          Text(context.t(difficultyWords(d).$2), style: Theme.of(context).textTheme.bodySmall),
                        ]),
                      ),
                    ]),
                  ),
              ],
            ),
          );
          if (picked != null) ref.read(signLevelsProvider.notifier).set(card.id, picked.level);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.signal_cellular_alt_rounded, size: 14, color: scheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(context.t(difficultyWords(now).$1), style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            Icon(Icons.arrow_drop_down_rounded, size: 18, color: scheme.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

/// A small grey tag under the sign.
class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(color: scheme.surfaceContainerHigh, shape: const StadiumBorder()),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
    );
  }
}

/// The meaning, with a copy button, and the pronunciation syllable by
/// syllable with its reading and sound.
class _MeaningCard extends ConsumerWidget {
  const _MeaningCard({required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meaning = localized(card.meaning, lang);
    final spoken = card.pronunciation ?? const Pronunciation().of(card.textKo);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(context.t('Meaning'), style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800)),
          const Spacer(),
          IconButton(
            tooltip: MaterialLocalizations.of(context).copyButtonLabel,
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: meaning.isEmpty
                ? null
                : () {
                    Clipboard.setData(ClipboardData(text: '${card.textKo} — $meaning'));
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(context.t('Copied')), duration: const Duration(seconds: 1)));
                  },
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Text(
            meaning.isEmpty ? context.t('No meaning yet') : meaning,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: meaning.isEmpty ? scheme.onSurfaceVariant : null,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Divider(height: 1, color: scheme.outlineVariant),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.t('Pronunciation'), style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text('[$spoken]', style: theme.textTheme.titleMedium),
              Text(card.romanization, style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary, letterSpacing: .4)),
            ]),
          ),
          IconButton(
            tooltip: context.t('Play pronunciation'),
            icon: const Icon(Icons.volume_up_rounded),
            onPressed: () => ref.read(pronouncerProvider).speak(card.textKo),
          ),
        ]),
      ]),
    );
  }
}

/// Saves the sign to the word book, or shows that it is there.
class _SaveButton extends ConsumerWidget {
  const _SaveButton({required this.card});

  final SignCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = 'card:${card.id}';
    final saved = ref.watch(wordbookProvider.select((l) => l.any((e) => e.id == id)));
    void toggle() {
      final nowSaved = ref.read(wordbookProvider.notifier).toggle(
            wordFromCard(card, ref.read(settingsProvider).uiLanguage, ref.read(clockProvider)()),
          );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(context.t(nowSaved ? 'Saved to my word book' : 'Removed from my word book')),
        ));
    }

    if (saved) {
      return OutlinedButton.icon(
        key: const ValueKey('save-word'),
        icon: const Icon(Icons.check_rounded),
        label: Text(context.t('In my word book')),
        onPressed: toggle,
      );
    }
    return _LimeButton(key: const ValueKey('save-word'), label: context.t('Add to my word book'), leading: Icons.add_rounded, onPressed: toggle);
  }
}

/// Signs from the same category, four at a time, the open one outlined.
class _RelatedSigns extends ConsumerStatefulWidget {
  const _RelatedSigns({required this.card, required this.related});

  final SignCard card;
  final List<SignCard> related;

  @override
  ConsumerState<_RelatedSigns> createState() => _RelatedSignsState();
}

class _RelatedSignsState extends ConsumerState<_RelatedSigns> {
  static const _perPage = 4;
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _turn(int by) => _pages.animateToPage(_page + by, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final signs = [widget.card, ...widget.related];
    final pages = (signs.length + _perPage - 1) ~/ _perPage;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(context.t('More signs like this'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        Text('${_page + 1}/$pages', style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
        IconButton(
          tooltip: MaterialLocalizations.of(context).previousPageTooltip,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: _page > 0 ? () => _turn(-1) : null,
        ),
        IconButton(
          tooltip: MaterialLocalizations.of(context).nextPageTooltip,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: _page < pages - 1 ? () => _turn(1) : null,
        ),
      ]),
      const SizedBox(height: 8),
      SizedBox(
        height: 116,
        child: PageView.builder(
          controller: _pages,
          itemCount: pages,
          onPageChanged: (p) => setState(() => _page = p),
          itemBuilder: (context, p) => Row(children: [
            for (var i = 0; i < _perPage; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: p * _perPage + i < signs.length ? _RelatedTile(card: signs[p * _perPage + i], open: p == 0 && i == 0) : const SizedBox(),
              ),
            ],
          ]),
        ),
      ),
    ]);
  }
}

class _RelatedTile extends ConsumerWidget {
  const _RelatedTile({required this.card, required this.open});

  final SignCard card;

  /// The sign whose page this is.
  final bool open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final key = card.photo;
    final photo = key == null ? null : ref.watch(photoProvider(key));
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: open ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CardDetailPage(cardId: card.id))),
      child: Column(children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: open ? scheme.primary : scheme.outlineVariant, width: open ? 2 : 1),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: photo != null ? PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 240) : Signboard(card: card, compact: true),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(card.textKo, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelMedium),
      ]),
    );
  }
}

/// A wide button in the lime gradient (the primary colour in light mode).
class _LimeButton extends StatelessWidget {
  const _LimeButton({super.key, required this.label, required this.onPressed, this.leading, this.trailing});

  final String label;
  final VoidCallback onPressed;
  final IconData? leading;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(18);
    return Material(
      color: Colors.transparent,
      child: Ink(
        height: 54,
        decoration: BoxDecoration(gradient: AppTheme.actionGradient(scheme), borderRadius: radius),
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (leading != null) ...[Icon(leading, color: scheme.onPrimary), const SizedBox(width: 6)],
            Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.w800)),
            if (trailing != null) ...[const SizedBox(width: 4), Icon(trailing, color: scheme.onPrimary)],
          ]),
        ),
      ),
    );
  }
}
