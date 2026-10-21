import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/strings.dart';
import '../../models/deck.dart';
import '../../models/sign_card.dart';
import '../../scan/scan_page.dart';
import '../../state/providers.dart';
import '../widgets/chip_label.dart';
import '../widgets/photo_image.dart';
import '../widgets/sign_collection.dart';
import '../widgets/signboard.dart';
import 'card_detail_page.dart';

enum _Order { newest, oldest, name }

String _date(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

void _openScan(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ScanPage()));

/// Every sign the learner has collected ([collectedSignsProvider]), with a
/// search, a category filter and three orders. A sign opens its detail page.
class CollectedPage extends ConsumerStatefulWidget {
  const CollectedPage({super.key, this.category});

  /// A deck id (or My Signs) to start filtered to.
  final String? category;

  @override
  ConsumerState<CollectedPage> createState() => _CollectedPageState();
}

class _CollectedPageState extends ConsumerState<CollectedPage> {
  late String? _category = widget.category;
  final _search = TextEditingController();
  _Order _order = _Order.newest;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static int _compare(_Order order, CollectedSign a, CollectedSign b) {
    if (order == _Order.name) return a.card.textKo.compareTo(b.card.textKo);
    // Signs without a date go last either way.
    final x = a.when, y = b.when;
    if (x == null || y == null) return x == null ? (y == null ? a.card.textKo.compareTo(b.card.textKo) : 1) : -1;
    var c = order == _Order.newest ? y.compareTo(x) : x.compareTo(y);
    // The same day: the time it was last studied decides.
    if (c == 0 && a.lastStudied != null && b.lastStudied != null) {
      c = order == _Order.newest ? b.lastStudied!.compareTo(a.lastStudied!) : a.lastStudied!.compareTo(b.lastStudied!);
    }
    return c != 0 ? c : a.card.textKo.compareTo(b.card.textKo);
  }

  @override
  Widget build(BuildContext context) {
    final p = CollectionPalette.of(context);
    final theme = Theme.of(context);
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
    final myDeck = ref.watch(myDeckProvider);
    final all = ref.watch(collectedSignsProvider);
    final titles = {
      for (final d in [...decks, myDeck]) d.id: localized(d.title, lang)
    };
    final counts = <String, int>{};
    for (final s in all) {
      counts[s.deckId] = (counts[s.deckId] ?? 0) + 1;
    }
    final q = _search.text.trim().toLowerCase().replaceAll(' ', '');
    bool matches(CollectedSign s) =>
        q.isEmpty ||
        s.card.textKo.replaceAll(' ', '').toLowerCase().contains(q) ||
        s.card.romanization.replaceAll(' ', '').toLowerCase().contains(q) ||
        localized(s.card.meaning, lang).replaceAll(' ', '').toLowerCase().contains(q);
    final shown = [
      for (final s in all)
        if ((_category == null || s.deckId == _category) && matches(s)) s,
    ]..sort((a, b) => _compare(_order, a, b));
    final page = p.dark ? const Color(0xFF0B0E0C) : null;
    final orderLabel = {
      _Order.newest: context.t('Newest first'),
      _Order.oldest: context.t('Oldest first'),
      _Order.name: context.t('By name'),
    };

    Widget chip(String? id, String label) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            showCheckmark: false,
            selected: _category == id,
            label: ChipLabel(label),
            onSelected: (_) => setState(() => _category = id),
          ),
        );

    return Scaffold(
      backgroundColor: page,
      appBar: AppBar(backgroundColor: page, title: Text(context.t('My collected signs'))),
      body: all.isEmpty
          ? _Empty(p: p)
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                    child: Row(children: [
                      Expanded(
                        child: Text(context.t('Total {n}', {'n': all.length}),
                            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
                      ),
                      PopupMenuButton<_Order>(
                        key: const ValueKey('collected-order'),
                        tooltip: context.t('Sort'),
                        initialValue: _order,
                        onSelected: (o) => setState(() => _order = o),
                        itemBuilder: (_) => [for (final o in _Order.values) PopupMenuItem(value: o, child: Text(orderLabel[o]!))],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.swap_vert, size: 20, color: p.muted),
                            const SizedBox(width: 4),
                            Text(orderLabel[_order]!, style: theme.textTheme.labelLarge?.copyWith(color: p.muted)),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      key: const ValueKey('collected-search'),
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      style: TextStyle(color: p.text),
                      decoration: InputDecoration(
                        hintText: context.t('Search by name or text'),
                        hintStyle: TextStyle(color: p.muted),
                        prefixIcon: Icon(Icons.search, color: p.muted),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: context.t('Clear'),
                                icon: Icon(Icons.close, color: p.muted),
                                onPressed: () => setState(_search.clear),
                              ),
                        filled: true,
                        fillColor: p.card,
                        contentPadding: const EdgeInsets.symmetric(vertical: 14),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.border)),
                        focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.accent, width: 1.5)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(children: [
                      chip(null, context.t('All · {n}', {'n': all.length})),
                      for (final d in [...decks, myDeck]) chip(d.id, '${titles[d.id]} · ${counts[d.id] ?? 0}'),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: shown.isEmpty
                        ? Center(child: Text(context.t('No signs match.'), style: theme.textTheme.bodyLarge?.copyWith(color: p.muted)))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                            itemCount: shown.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, i) => _SignRow(sign: shown[i], category: titles[shown[i].deckId] ?? '', p: p),
                          ),
                  ),
                ]),
              ),
            ),
    );
  }
}

/// One collected sign: its photo, Korean and meaning, its category (or
/// "photographed by me") and the day it was collected.
class _SignRow extends ConsumerWidget {
  const _SignRow({required this.sign, required this.category, required this.p});

  final CollectedSign sign;
  final String category;
  final CollectionPalette p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final card = sign.card;
    final photo = card.photo == null ? null : ref.watch(photoProvider(card.photo!));
    final meaning = localized(card.meaning, lang);
    final look = categoryLook[sign.deckId];
    final collected = sign.collectedOn;
    final last = sign.lastStudied;
    final when = collected != null
        ? context.t('Collected {date}', {'date': _date(collected)})
        : last != null
            ? context.t('Last studied {date}', {'date': _date(last)})
            : null;
    return Material(
      color: p.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: p.border)),
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CardDetailPage(cardId: card.id))),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox.square(
                dimension: 76,
                child: photo != null ? PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 240) : Signboard(card: card, compact: true),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(card.textKo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(card.romanization,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: p.accent)),
                  ),
                ]),
                Text(meaning.isEmpty ? '—' : meaning,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _Tag(
                    icon: sign.mine ? Icons.photo_camera : look?.$1 ?? Icons.style,
                    color: sign.mine ? p.accent : look?.$2 ?? p.accent,
                    text: sign.mine ? context.t('Photographed by me') : category,
                    p: p,
                  ),
                  if (when != null) Text(when, style: theme.textTheme.bodySmall?.copyWith(color: p.muted)),
                ]),
              ]),
            ),
            Icon(Icons.chevron_right, color: p.muted),
          ]),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.color, required this.text, required this.p});

  final IconData icon;
  final Color color;
  final String text;
  final CollectionPalette p;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: p.dark ? .16 : .12), borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: p.text, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

/// Nothing collected yet: what collecting means and a way to add a sign.
class _Empty extends StatelessWidget {
  const _Empty({required this.p});

  final CollectionPalette p;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.collections_outlined, size: 56, color: p.muted),
          const SizedBox(height: 16),
          Text(context.t('No signs collected yet.'),
              textAlign: TextAlign.center, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
          const SizedBox(height: 6),
          Text(context.t('Study signs or photograph them, and they gather here.'),
              textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
          const SizedBox(height: 20),
          FilledButton.icon(
            icon: const Icon(Icons.photo_camera),
            label: Text(context.t('Add a sign')),
            onPressed: () => _openScan(context),
          ),
        ]),
      ),
    );
  }
}

/// How far each category has come, as a sheet; a category opens the
/// collected signs filtered to it.
Future<void> showCategoryProgress(BuildContext context) {
  final p = CollectionPalette.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: p.dark ? const Color(0xFF111512) : null,
    builder: (_) => const _CategorySheet(),
  );
}

class _CategorySheet extends ConsumerWidget {
  const _CategorySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = CollectionPalette.of(context);
    final theme = Theme.of(context);
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
    final myDeck = ref.watch(myDeckProvider);
    final c = ref.watch(collectionProvider);
    final nav = Navigator.of(context);
    void open(String id) {
      nav.pop();
      nav.push(MaterialPageRoute<void>(builder: (_) => CollectedPage(category: id)));
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .8,
      minChildSize: .4,
      maxChildSize: .95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          Text(context.t('Collection by category'),
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
          const SizedBox(height: 4),
          Text(context.t('{n} of {total} categories', {'n': c.categoriesStarted(decks), 'total': decks.length}),
              style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
          const SizedBox(height: 16),
          for (final d in decks)
            _CategoryRow(
              key: ValueKey('category-${d.id}'),
              icon: categoryLook[d.id]?.$1 ?? Icons.style,
              color: categoryLook[d.id]?.$2 ?? p.accent,
              title: localized(d.title, lang),
              collected: c.perDeck[d.id] ?? 0,
              total: d.cards.length,
              p: p,
              onTap: () => open(d.id),
            ),
          _CategoryRow(
            icon: Icons.photo_camera,
            color: p.muted,
            title: localized(myDeck.title, lang),
            collected: myDeck.cards.length,
            total: null,
            p: p,
            onTap: () => open(myDeck.id),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.collected,
    required this.total,
    required this.p,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final int collected;

  /// The category's signs; null for My Signs, which has no goal.
  final int? total;
  final CollectionPalette p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = this.total;
    final share = total == null || total == 0 ? 0.0 : collected / total;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: color.withValues(alpha: p.dark ? .16 : .13), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 23),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
                ),
                Text(
                  total == null ? context.tn(collected, '{n} sign you saved', '{n} signs you saved') : '${(share * 100).round()}%',
                  style: theme.textTheme.labelLarge?.copyWith(color: total == null ? p.muted : p.accent, fontWeight: FontWeight.w800),
                ),
              ]),
              if (total != null) ...[
                const SizedBox(height: 2),
                Text(context.tn(collected, '{n} sign / goal {total}', '{n} signs / goal {total}', {'total': total}),
                    style: theme.textTheme.bodySmall?.copyWith(color: p.muted)),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(value: share, minHeight: 6, color: p.accent, backgroundColor: p.track),
                ),
              ],
            ]),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right, color: p.muted),
        ]),
      ),
    );
  }
}
