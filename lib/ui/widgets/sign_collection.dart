import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/my_signs_repository.dart';
import '../../l10n/strings.dart';
import '../../models/deck.dart';
import '../../models/sign_card.dart';
import '../../models/sign_photo.dart';
import '../../scan/scan_page.dart';
import '../../state/providers.dart';
import '../screens/collected_page.dart';
import '../theme.dart';
import '../screens/deck_page.dart';
import 'photo_image.dart';

/// One collected sign: studied at least once, or photographed (My Signs).
class CollectedSign {
  const CollectedSign({required this.card, required this.deckId, this.collectedOn, this.lastStudied});

  final SignCard card;

  /// The sign's deck; [MySignsRepository.deckId] for photographed signs.
  final String deckId;

  /// The day it was first studied, or when it was photographed. Null when
  /// the first study is older than the kept study history.
  final DateTime? collectedOn;
  final DateTime? lastStudied;

  bool get mine => deckId == MySignsRepository.deckId;

  /// For sorting by date: when collected, else when last studied.
  DateTime? get when => collectedOn ?? lastStudied;
}

/// Every collected sign: the learner's photographed signs, then the deck
/// signs studied at least once.
final collectedSignsProvider = Provider<List<CollectedSign>>((ref) {
  final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
  final progress = ref.watch(progressProvider);
  final log = progress.log;
  // The first day each sign appears in the study history.
  final first = <String, String>{};
  for (final e in log.words.entries) {
    for (final id in e.value) {
      final seen = first[id];
      if (seen == null || e.key.compareTo(seen) < 0) first[id] = e.key;
    }
  }
  return [
    for (final s in ref.watch(mySignsProvider))
      CollectedSign(
          card: s.card, deckId: MySignsRepository.deckId, collectedOn: s.created, lastStudied: progress.of(s.card.id).lastReviewedAt),
    for (final d in decks)
      for (final c in d.cards)
        if (!progress.of(c.id).isNew || log.everStudied.contains(c.id))
          CollectedSign(
            card: c,
            deckId: d.id,
            collectedOn: first[c.id] == null ? null : DateTime.parse(first[c.id]!),
            lastStudied: progress.of(c.id).lastReviewedAt,
          ),
  ];
});

/// The totals of [collectedSignsProvider].
class Collection {
  const Collection({
    required this.collected,
    required this.thisWeek,
    required this.perDeck,
    required this.officialTotal,
    required this.officialCollected,
  });

  /// Studied signs from the decks plus My Signs.
  final int collected;

  /// Collected for the first time in the last seven days (today included).
  final int thisWeek;

  /// Deck id → its studied signs.
  final Map<String, int> perDeck;
  final int officialTotal;
  final int officialCollected;

  double get overall => officialTotal == 0 ? 0 : officialCollected / officialTotal;

  int categoriesStarted(Iterable<Deck> decks) => decks.where((d) => (perDeck[d.id] ?? 0) > 0).length;
}

final collectionProvider = Provider<Collection>((ref) {
  final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
  final list = ref.watch(collectedSignsProvider);
  final now = ref.watch(clockProvider)();
  final weekStart = DateTime(now.year, now.month, now.day - 6);
  final perDeck = {for (final d in decks) d.id: 0};
  for (final s in list) {
    if (!s.mine) perDeck[s.deckId] = (perDeck[s.deckId] ?? 0) + 1;
  }
  final officialCollected = list.where((s) => !s.mine).length;
  return Collection(
    collected: list.length,
    thisWeek: list.where((s) => s.collectedOn != null && !s.collectedOn!.isBefore(weekStart)).length,
    perDeck: perDeck,
    officialTotal: decks.fold(0, (n, d) => n + d.cards.length),
    officialCollected: officialCollected,
  );
});

/// Colours of the collection: the given dark palette, with a light
/// counterpart when the phone is in light mode.
class CollectionPalette {
  const CollectionPalette({
    required this.dark,
    required this.card,
    required this.border,
    required this.accent,
    required this.text,
    required this.muted,
    required this.track,
  });

  final bool dark;
  final Color card;
  final Color border;
  final Color accent;
  final Color text;
  final Color muted;
  final Color track;

  static CollectionPalette of(BuildContext context) => Theme.of(context).brightness == Brightness.dark
      ? const CollectionPalette(
          dark: true,
          card: Color(0xFF131815),
          border: Color(0xFF242C27),
          accent: AppTheme.lime,
          text: Color(0xFFF3F5F2),
          muted: Color(0xFF9BA59E),
          track: Color(0xFF29322C),
        )
      : const CollectionPalette(
          dark: false,
          card: Colors.white,
          border: Color(0xFFDCE4DE),
          accent: Color(0xFF16A34A),
          text: Color(0xFF121412),
          muted: Color(0xFF5F665F),
          track: Color(0xFFE3E9E4),
        );
}

/// Icon, colour and the card whose photo stands for each category.
const categoryLook = <String, (IconData, Color, String)>{
  'spots': (Icons.place_rounded, Color(0xFFFF7AB2), 'spot-gwangjang-mayak'),
  'food': (Icons.restaurant, Color(0xFFF2994A), 'food-keopi'),
  'menu': (Icons.receipt_long, Color(0xFF5B9CF6), 'menu-menyu'),
  'transit': (Icons.directions_subway_filled, Color(0xFFF2615B), 'transit-jihacheol'),
  'notices': (Icons.warning_rounded, Color(0xFFF6C744), 'notice-churipgeumji'),
  'pay': (Icons.credit_card, Color(0xFFA27BF5), 'pay-kadeugyeolje'),
  'services': (Icons.storefront, Color(0xFF4EDB68), 'svc-pyeonuijeom'),
  'medical': (Icons.local_pharmacy, Color(0xFF4FD1C5), 'med-yakguk'),
  'travel': (Icons.luggage, Color(0xFF59C3F5), 'trv-hotel'),
};

/// Each category's own neon colour, for its card's edge and glow, its icon
/// and its words; no two alike.
const categoryEdge = <String, Color>{
  'spots': Color(0xFF65F542), // neon green
  'food': Color(0xFFFFC83D), // gold
  'menu': Color(0xFF36A8FF), // blue
  'transit': Color(0xFFFF5B62), // coral red
  'notices': Color(0xFFC65CFF), // purple
  'pay': Color(0xFFFF8A3D), // orange
  'services': Color(0xFFFF5FB4), // pink
  'medical': Color(0xFF2EE6C5), // mint
  'travel': Color(0xFF8F9BFF), // periwinkle
};

void _openScan(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ScanPage()));

/// "My sign collection": the totals, then the categories (folded into the
/// quick study card, or one card per category and My Signs). [summary] and
/// [categories] show one part only: home has the totals, the study tab the
/// categories.
class SignCollection extends ConsumerStatefulWidget {
  const SignCollection({super.key, required this.decks, this.summary = true, this.categories = true});

  final List<Deck> decks;
  final bool summary;
  final bool categories;

  @override
  ConsumerState<SignCollection> createState() => _SignCollectionState();
}

class _SignCollectionState extends ConsumerState<SignCollection> {
  /// The one value the categories follow: every category card, or folded
  /// into the quick study card in their place (never both, never neither).
  /// Folded when the app starts; kept while the study tab stays open, as
  /// the other tabs keep theirs. Only the arrow changes it.
  bool _folded = true;

  @override
  Widget build(BuildContext context) {
    final p = CollectionPalette.of(context);
    final theme = Theme.of(context);
    final c = ref.watch(collectionProvider);
    final decks = widget.decks;
    final (label, arrow) = _folded ? (context.t('Show categories'), Icons.expand_more) : (context.t('Show less'), Icons.expand_less);
    final still = MediaQuery.disableAnimationsOf(context);
    final narrow = MediaQuery.sizeOf(context).width < 380;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.summary) ...[
        Row(children: [
          Expanded(
            // One line always; it shrinks a little on the smallest phones.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: _TwoToneTitle(context.t('My sign collection'), size: narrow ? 26 : 30, p: p),
            ),
          ),
          const SizedBox(width: 12),
          _AddButton(p: p, onTap: () => _openScan(context)),
        ]),
        const SizedBox(height: 4),
        Text(context.t('Collect the signs you find on the street.'), style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
        const SizedBox(height: 16),
        _Summary(collection: c, decks: decks, p: p),
        ],
        if (widget.summary && widget.categories) const SizedBox(height: 26),
        if (widget.categories) ...[
        Row(children: [
          Icon(Icons.grid_view_rounded, color: p.accent, size: 30),
          const SizedBox(width: 12),
          Expanded(
              child: Text(context.t('Categories'),
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: p.text, letterSpacing: -.5))),
          TextButton(
            key: const ValueKey('collection-overview'),
            style: TextButton.styleFrom(foregroundColor: p.text, padding: const EdgeInsets.symmetric(horizontal: 8)),
            onPressed: () => showCategoryProgress(context),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(context.t('See all'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 24, color: p.text),
            ]),
          ),
          // Fold the cards into one summary card, and back.
          IconButton(
            key: const ValueKey('collection-all'),
            tooltip: label,
            style: IconButton.styleFrom(
              backgroundColor: p.text.withValues(alpha: .06),
              side: BorderSide(color: p.text.withValues(alpha: .14)),
            ),
            icon: Icon(arrow, size: 22, color: p.text),
            onPressed: () => setState(() => _folded = !_folded),
          ),
        ]),
        // The cards, or the summary in their place, cross-fading while the
        // height follows, clipped so nothing below is covered as it moves.
        // With reduced motion they simply swap.
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: ClipRect(
            child: _Resize(
              still: still,
              child: AnimatedSwitcher(
                duration: still ? Duration.zero : const Duration(milliseconds: 220),
                // The old one fades out quickly, so the two barely overlap.
                reverseDuration: still ? Duration.zero : const Duration(milliseconds: 90),
                layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, if (current != null) current]),
                child: _folded
                    ? _QuickStudy(key: const ValueKey('categories-summary'), decks: decks, collection: c, p: p)
                    : Column(key: const ValueKey('categories-list'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (final d in decks)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 16), child: _CategoryCard(deck: d, collected: c.perDeck[d.id] ?? 0, p: p)),
                        _MySignsCard(p: p),
                      ]),
              ),
            ),
          ),
        ),
        ],
      ],
    );
  }
}

/// The categories folded (how the study tab opens): "바로 학습하기" with the
/// first four categories as large tiles that start their study at once, a
/// "+n 더보기" tile for the rest, and the overall share with a lime bar.
/// Unfolding is the arrow's job alone; nothing here unfolds the list.
class _QuickStudy extends ConsumerWidget {
  const _QuickStudy({super.key, required this.decks, required this.collection, required this.p});

  final List<Deck> decks;
  final Collection collection;
  final CollectionPalette p;

  static const _shown = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final c = collection;
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final shown = decks.take(_shown).toList();
    final more = decks.length - shown.length;
    final tiles = <Widget>[
      for (final d in shown)
        _QuickTile(
          key: ValueKey('quick-${d.id}'),
          color: _colorOf(d.id, p),
          label: localized(d.title, lang),
          p: p,
          onTap: () => startDeckStudy(context, ref, d.id),
          child: Icon(categoryLook[d.id]?.$1 ?? Icons.style, size: 34, color: _colorOf(d.id, p)),
        ),
      if (more > 0)
        _QuickTile(
          key: const ValueKey('quick-more'),
          color: p.text,
          label: context.t('More'),
          p: p,
          onTap: () => _showAllCategories(context, decks),
          child: Text('+$more', style: theme.textTheme.headlineSmall?.copyWith(color: p.text, fontWeight: FontWeight.w900, height: 1)),
        ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: p.dark ? const Color(0xFF0D1410) : p.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.accent.withValues(alpha: p.dark ? .28 : .4), width: 1.2),
        boxShadow: [BoxShadow(color: p.accent.withValues(alpha: p.dark ? .1 : .06), blurRadius: 16)],
      ),
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.t('Study right away'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: p.text)),
            const SizedBox(height: 2),
            Text(context.t('Choose a category to start studying at once.'), style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
          ]),
        ),
        const SizedBox(height: 14),
        Row(children: [
          for (final (i, t) in tiles.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: t)],
        ]),
        const SizedBox(height: 14),
        Divider(height: 1, color: p.text.withValues(alpha: .1)),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: context.t('Collected overall'), style: TextStyle(color: p.text, fontWeight: FontWeight.w800)),
              const TextSpan(text: '   '),
              TextSpan(text: '${(c.overall * 100).round()}%', style: TextStyle(color: p.accent, fontWeight: FontWeight.w900)),
              TextSpan(
                text: '  ·  ${context.tn(c.officialTotal, '{collected} / {n} sign', '{collected} / {n} signs', {'collected': c.officialCollected})}',
                style: TextStyle(color: p.muted),
              ),
            ]),
            key: const ValueKey('quick-share'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: 10),
        _LimeBar(value: c.overall, p: p, height: 8),
      ]),
    );
  }
}

Color _colorOf(String deckId, CollectionPalette p) => categoryEdge[deckId] ?? categoryLook[deckId]?.$2 ?? p.accent;

/// One category of the quick study: its icon large over its name, on a dark
/// tile tinted and edged with its colour. A tap starts its study.
class _QuickTile extends StatelessWidget {
  const _QuickTile({super.key, required this.color, required this.label, required this.p, required this.onTap, required this.child});

  final Color color;
  final String label;
  final CollectionPalette p;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: Color.alphaBlend(color.withValues(alpha: p.dark ? .1 : .08), p.dark ? const Color(0xFF0D1410) : p.card),
        shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: color.withValues(alpha: p.dark ? .6 : .7), width: 1.4)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: color.withValues(alpha: .2),
          child: SizedBox(
            height: 92,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
              child: Column(children: [
                Expanded(child: Center(child: child)),
                const SizedBox(height: 6),
                // On a narrow tile only the name's first part ("음식점" of
                // "음식점·카페"), so it stays readable; screen readers get all.
                LayoutBuilder(builder: (context, box) {
                  final shown = box.maxWidth < 84 ? label.split(RegExp(r'\s*[·&]\s*')).first : label;
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(shown, maxLines: 1, style: TextStyle(color: p.text, fontWeight: FontWeight.w800, fontSize: 14, height: 1.2)),
                  );
                }),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// "더보기": every category, to pick one and study it at once.
Future<void> _showAllCategories(BuildContext context, List<Deck> decks) {
  final p = CollectionPalette.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: p.dark ? const Color(0xFF111512) : null,
    builder: (sheet) => Consumer(builder: (sheet, ref, _) {
      final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
      final theme = Theme.of(sheet);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(sheet.t('Choose a category'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: p.text)),
            const SizedBox(height: 2),
            Text(sheet.t('Its study starts at once.'), style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (_, box) {
              const gap = 8.0;
              final perRow = box.maxWidth >= 520 ? 5 : 3;
              final w = (box.maxWidth - gap * (perRow - 1)) / perRow;
              return Wrap(spacing: gap, runSpacing: gap, children: [
                for (final d in decks)
                  SizedBox(
                    width: w,
                    child: _QuickTile(
                      key: ValueKey('quick-all-${d.id}'),
                      color: _colorOf(d.id, p),
                      label: localized(d.title, lang),
                      p: p,
                      onTap: () {
                        Navigator.of(sheet).pop();
                        startDeckStudy(context, ref, d.id);
                      },
                      child: Icon(categoryLook[d.id]?.$1 ?? Icons.style, size: 34, color: _colorOf(d.id, p)),
                    ),
                  ),
              ]);
            }),
          ]),
        ),
      );
    }),
  );
}

/// [child] growing and shrinking to its height, from the top; at once when
/// [still] (a zero-length AnimatedSize trips over its own layout).
class _Resize extends StatelessWidget {
  const _Resize({required this.still, required this.child});

  final bool still;
  final Widget child;

  @override
  Widget build(BuildContext context) => still
      ? child
      : AnimatedSize(duration: const Duration(milliseconds: 280), curve: Curves.easeInOut, alignment: Alignment.topCenter, child: child);
}

/// The totals on a softly lit card: the photo stack and the signs collected
/// (with this week's new ones) above a thin rule, then the categories
/// started and the overall share. The upper half opens the list of collected
/// signs, the lower half the categories.
class _Summary extends ConsumerWidget {
  const _Summary({required this.collection, required this.decks, required this.p});

  final Collection collection;
  final List<Deck> decks;
  final CollectionPalette p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final c = collection;
    final started = c.categoriesStarted(decks);
    final percent = '${(c.overall * 100).round()}%';
    final more = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.text.withValues(alpha: .06),
        border: Border.all(color: p.text.withValues(alpha: .1)),
      ),
      child: Icon(Icons.chevron_right_rounded, size: 22, color: p.text),
    );
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        gradient: p.dark
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF16261A), Color(0xFF0F1712), Color(0xFF0C120E)],
              )
            : null,
        color: p.dark ? null : p.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.accent.withValues(alpha: p.dark ? .32 : .45)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Tap(
          key: const ValueKey('collected-open'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CollectedPage())),
          child: Row(children: [
            SizedBox(
              width: 84 * 1.3,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _PhotoStack(size: 84, sparkle: p.accent),
                const SizedBox(height: 4),
                // As wide as the stack: a long caption shrinks to fit.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Transform.flip(flipY: true, child: Icon(Icons.subdirectory_arrow_right_rounded, size: 16, color: p.accent)),
                    const SizedBox(width: 2),
                    Text(context.t('All the signs you collected'),
                        maxLines: 1, style: theme.textTheme.labelSmall?.copyWith(color: p.accent, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.inventory_2_rounded, size: 18, color: p.accent),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(context.t('Signs collected so far'),
                        style: theme.textTheme.bodyMedium?.copyWith(color: p.text.withValues(alpha: .85), fontSize: 14)),
                  ),
                ]),
                const SizedBox(height: 2),
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text('${c.collected}',
                      style: TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w900,
                          color: p.text,
                          height: 1.15,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                  const SizedBox(width: 6),
                  Flexible(child: Text(context.t('signs'), style: theme.textTheme.titleMedium?.copyWith(color: p.muted))),
                ]),
                Row(children: [
                  Icon(Icons.arrow_upward_rounded, size: 18, color: p.accent),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(context.t('This week +{n}', {'n': c.thisWeek}),
                        style: theme.textTheme.titleSmall?.copyWith(color: p.accent, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ]),
            ),
            more,
          ]),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Divider(height: 12, thickness: 1, color: p.text.withValues(alpha: .08))),
        _Tap(
          key: const ValueKey('categories-open'),
          onTap: () => showCategoryProgress(context),
          child: IntrinsicHeight(
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p.accent.withValues(alpha: .14)),
                child: Icon(Icons.track_changes_rounded, color: p.accent, size: 24),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                // As many lines as it needs (longer languages, large text), never cut.
                Text(context.t('Categories collected'),
                    style: theme.textTheme.bodyMedium?.copyWith(color: p.text.withValues(alpha: .85))),
                Text.rich(maxLines: 1, TextSpan(children: [
                  TextSpan(text: '$started', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: p.text, height: 1.15)),
                  TextSpan(text: ' / ${decks.length}', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.muted, height: 1.15)),
                ])),
                ]),
              ),
              const SizedBox(width: 14),
              VerticalDivider(width: 1, thickness: 1, color: p.text.withValues(alpha: .1)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(context.t('Collected overall'),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(color: p.text.withValues(alpha: .85))),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _LimeBar(value: c.overall, p: p, height: 10)),
                    const SizedBox(width: 10),
                    Text(percent, style: theme.textTheme.titleMedium?.copyWith(color: p.accent, fontWeight: FontWeight.w900)),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// A rounded progress bar filled with the accent, a lime gradient in dark
/// mode.
class _LimeBar extends StatelessWidget {
  const _LimeBar({required this.value, required this.p, this.height = 8});

  final double value;
  final CollectionPalette p;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(color: p.track, borderRadius: BorderRadius.circular(99)),
      alignment: Alignment.centerLeft,
      child: value <= 0
          ? null
          : FractionallySizedBox(
              widthFactor: value.clamp(0.0, 1.0),
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: p.dark ? [AppTheme.limeDeep, AppTheme.lime] : [p.accent, p.accent]),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
    );
  }
}

/// The title with everything after its first word in the accent ("나의
/// 간판 도감"); a title without spaces stays one colour.
class _TwoToneTitle extends StatelessWidget {
  const _TwoToneTitle(this.text, {required this.size, required this.p});

  final String text;
  final double size;
  final CollectionPalette p;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: p.text, letterSpacing: -.5, height: 1.25);
    final cut = text.indexOf(' ');
    return Text.rich(
      cut < 0
          ? TextSpan(text: text, style: style)
          : TextSpan(style: style, children: [
              TextSpan(text: text.substring(0, cut + 1)),
              TextSpan(text: text.substring(cut + 1), style: TextStyle(color: p.accent)),
            ]),
      maxLines: 1,
    );
  }
}

/// "Add a sign": a lime button with the camera, the words and a chevron.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.p, required this.onTap});

  final CollectionPalette p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = scheme.onPrimary;
    final radius = BorderRadius.circular(18);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: p.accent.withValues(alpha: .28)),
      ),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(gradient: AppTheme.actionGradient(scheme), borderRadius: radius),
          child: InkWell(
            key: const ValueKey('collection-add'),
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.photo_camera_rounded, color: fg, size: 22),
                const SizedBox(width: 8),
                Text(context.t('Add a sign'),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg, fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, color: fg, size: 22),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A part of a card that opens something: a ripple and a roomy touch area.
class _Tap extends StatelessWidget {
  const _Tap({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(padding: const EdgeInsets.all(8), child: child),
      ),
    );
  }
}

/// Up to three real sign photos fanned out like prints: the learner's own
/// signs first, then studied ones, then each category's own photo.
class _PhotoStack extends ConsumerWidget {
  const _PhotoStack({required this.size, this.sparkle});

  final double size;

  /// Little stars around the prints, in this colour.
  final Color? sparkle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decks = ref.watch(decksProvider).valueOrNull ?? const <Deck>[];
    final progress = ref.watch(progressProvider);
    final mine = [...ref.watch(mySignsProvider)]..sort((a, b) => b.created.compareTo(a.created));
    final keys = <String>[
      for (final s in mine)
        if (s.card.photo != null) s.card.photo!,
      for (final d in decks)
        for (final card in d.cards)
          if (card.photo != null && !progress.of(card.id).isNew) card.photo!,
      for (final look in categoryLook.values)
        if (_photoKeyOf(decks, look.$3) case final key?) key,
    ];
    final photos = <SignPhoto>[];
    for (final k in keys) {
      final p = ref.watch(photoProvider(k));
      if (p != null && !photos.contains(p)) photos.add(p);
      if (photos.length == 3) break;
    }
    if (photos.isEmpty) {
      return SizedBox.square(
          dimension: size, child: Icon(Icons.collections_outlined, size: size * .5, color: Theme.of(context).colorScheme.outline));
    }
    const angles = [-0.18, 0.16, 0.0];
    final shifts = [-size * .26, size * .26, 0.0];
    final star = sparkle;
    return SizedBox(
      width: size * 1.3,
      height: size,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        for (var i = 0; i < photos.length; i++)
          Transform.translate(
            offset: Offset(photos.length == 1 ? 0 : shifts[i], 0),
            child: Transform.rotate(angle: photos.length == 1 ? 0 : angles[i], child: _Print(photo: photos[i], size: size)),
          ),
        if (star != null) ...[
          Positioned(top: -6, right: 2, child: Icon(Icons.auto_awesome, size: 16, color: star)),
          Positioned(top: size * .32, right: -8, child: Icon(Icons.auto_awesome, size: 11, color: star.withValues(alpha: .8))),
          Positioned(bottom: 4, left: -6, child: Icon(Icons.circle, size: 4, color: star.withValues(alpha: .7))),
        ],
      ]),
    );
  }
}

String? _photoKeyOf(List<Deck> decks, String cardId) {
  for (final d in decks) {
    for (final c in d.cards) {
      if (c.id == cardId) return c.photo;
    }
  }
  return null;
}

/// One photo in the stack: a small print with a white edge.
class _Print extends StatelessWidget {
  const _Print({required this.photo, required this.size});

  final SignPhoto photo;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size * .7,
      height: size * .88,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F4F0),
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(5), child: PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 240)),
    );
  }
}

/// A category: its icon, name, signs collected out of the category's signs
/// and a bar, over the category's own sign photo fading in from the right.
class _CategoryCard extends ConsumerWidget {
  const _CategoryCard({required this.deck, required this.collected, required this.p});

  final Deck deck;
  final int collected;
  final CollectionPalette p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final look = categoryLook[deck.id];
    final cardId = look?.$3;
    final photoCard =
        deck.cards.where((c) => c.id == cardId && c.photo != null).firstOrNull ?? deck.cards.where((c) => c.photo != null).firstOrNull;
    final photo = photoCard == null ? null : ref.watch(photoProvider(photoCard.photo!));
    final total = deck.cards.length;
    final share = total == 0 ? 0.0 : collected / total;
    return _Tile(
      key: ValueKey('category-card-${deck.id}'),
      p: p,
      photo: photo,
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DeckPage(deckId: deck.id))),
      icon: look?.$1 ?? Icons.style,
      color: categoryEdge[deck.id] ?? look?.$2 ?? p.accent,
      edge: categoryEdge[deck.id] ?? look?.$2 ?? p.accent,
      body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(localized(deck.title, lang),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: p.text, letterSpacing: -.3)),
        const SizedBox(height: 2),
        Text(context.tn(collected, '{n} sign / goal {total}', '{n} signs / goal {total}', {'total': total}),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _LimeBar(value: share, p: p)),
          const SizedBox(width: 12),
          Text('${(share * 100).round()}%',
              style: theme.textTheme.titleMedium?.copyWith(color: p.accent, fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: 12),
        _WordChips(
          words: [for (final c in deck.cards) c.textKo],
          p: p,
          icon: look?.$1,
          color: categoryEdge[deck.id] ?? look?.$2 ?? p.accent,
        ),
      ]),
    );
  }
}

/// A category's main words as small pills, as many as fit on one line,
/// then "+n" for the rest.
class _WordChips extends StatelessWidget {
  const _WordChips({required this.words, required this.p, this.icon, this.color});

  final List<String> words;
  final CollectionPalette p;

  /// The category's icon before each word, in [color]; the pills' edge is
  /// a faint [color] too.
  final IconData? icon;
  final Color? color;

  static const _gap = 8.0, _pad = 12.0, _icon = 15.0, _iconGap = 5.0;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: p.text.withValues(alpha: .82), fontWeight: FontWeight.w600, height: 1.3);
    final scale = MediaQuery.textScalerOf(context);
    double width(String s) {
      final painter = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, textScaler: scale, maxLines: 1)
        ..layout();
      final w = painter.width + _pad * 2 + 2; // and the 1px border on each side
      painter.dispose();
      return w;
    }

    final tint = color;
    // A word's pill; "+n" has no icon.
    double wordWidth(String s) => width(s) + (icon == null ? 0 : _icon + _iconGap + 2);
    Widget pill(String s, {bool word = true}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: _pad, vertical: 6),
          decoration: BoxDecoration(
            color: p.dark ? Colors.black.withValues(alpha: .28) : p.text.withValues(alpha: .05),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: tint == null ? p.text.withValues(alpha: .12) : tint.withValues(alpha: .35)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (word && icon != null) ...[Icon(icon, size: _icon, color: tint ?? p.accent), const SizedBox(width: _iconGap)],
            Text(s, maxLines: 1, softWrap: false, style: style),
          ]),
        );

    return LayoutBuilder(builder: (context, box) {
      final shown = <String>[];
      var used = 0.0;
      for (var i = 0; i < words.length; i++) {
        final rest = words.length - i - 1;
        final next = used + (shown.isEmpty ? 0 : _gap) + wordWidth(words[i]);
        final room = rest > 0 ? box.maxWidth - _gap - width('+$rest') : box.maxWidth;
        if (next > room) break;
        shown.add(words[i]);
        used = next;
      }
      final rest = words.length - shown.length;
      if (shown.isEmpty && rest > 0 && width('+$rest') > box.maxWidth) return const SizedBox.shrink();
      // A gap between the pills, none after the last.
      return Row(children: [
        for (var i = 0; i < shown.length; i++) ...[if (i > 0) const SizedBox(width: _gap), pill(shown[i])],
        if (rest > 0) ...[if (shown.isNotEmpty) const SizedBox(width: _gap), pill('+$rest', word: false)],
      ]);
    });
  }
}

/// My Signs: the learner's own photos. Empty, it asks for a first photo and
/// the whole card opens the camera; otherwise it opens the deck, and the
/// dashed box adds another.
class _MySignsCard extends ConsumerWidget {
  const _MySignsCard({required this.p});

  final CollectionPalette p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final deck = ref.watch(myDeckProvider);
    final empty = deck.cards.isEmpty;
    return _Tile(
      p: p,
      photo: null,
      onTap: empty
          ? () => _openScan(context)
          : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DeckPage(deckId: MySignsRepository.deckId))),
      icon: Icons.photo_camera,
      color: p.muted,
      edge: p.accent.withValues(alpha: .5),
      trailing: _AddBox(p: p, onTap: () => _openScan(context)),
      body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(localized(deck.title, lang), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
        const SizedBox(height: 2),
        Text(
          empty
              ? context.t('Add your own cards from signs you photograph.')
              : context.tn(deck.cards.length, '{n} sign you saved', '{n} signs you saved'),
          style: theme.textTheme.bodySmall?.copyWith(color: p.muted, fontSize: 13),
        ),
      ]),
    );
  }
}

/// The shared layout of a category row: dark glass edged in [edge] with a
/// soft glow of it, the icon and [body] at the left, the category's photo
/// filling the right side and fading into the card, a round arrow on it.
/// The whole card opens it; under the mouse (or keyboard focus) its edge
/// brightens and it lifts a little, and pressed it sinks a little.
class _Tile extends StatefulWidget {
  const _Tile(
      {super.key,
      required this.p,
      required this.photo,
      required this.onTap,
      required this.icon,
      required this.color,
      required this.body,
      required this.edge,
      this.trailing});

  final CollectionPalette p;
  final SignPhoto? photo;
  final VoidCallback onTap;
  final IconData icon;
  final Color color;
  final Color edge;
  final Widget body;
  final Widget? trailing;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hover = false;
  bool _focus = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final photo = widget.photo;
    final edge = widget.edge;
    final color = widget.color;
    final trailing = widget.trailing;
    final lit = _hover || _focus || _pressed;
    final still = MediaQuery.disableAnimationsOf(context);
    final motion = still ? Duration.zero : const Duration(milliseconds: 240);
    final radius = BorderRadius.circular(24);
    final ground = p.dark ? const Color(0xFF0D1410) : p.card;
    final lift = still ? 0.0 : (_pressed ? -1.0 : (lit ? -3.0 : 0.0));
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: TweenAnimationBuilder<double>(
      tween: Tween(end: lift),
      duration: motion,
      curve: Curves.easeOut,
      builder: (context, dy, child) => Transform.translate(offset: Offset(0, dy), child: child),
      child: AnimatedScale(
        scale: still || !_pressed ? 1 : .985,
        duration: still ? Duration.zero : const Duration(milliseconds: 120),
        child: AnimatedContainer(
          duration: motion,
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(color: edge.withValues(alpha: lit ? .55 : (p.dark ? .32 : .18)), blurRadius: lit ? 26 : 18),
              BoxShadow(color: Color(p.dark ? 0x40000000 : 0x14000000), blurRadius: lit ? 24 : 18, offset: Offset(0, lit ? 12 : 8)),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: edge.withValues(alpha: lit ? 1 : .9), width: 2),
          ),
          child: Material(
            color: ground,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: radius),
            child: Ink(
              decoration: BoxDecoration(
                // A faint wash of the edge colour from the top left; a touch
                // stronger when lit.
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const [0, .55, 1],
                  colors: [
                    edge.withValues(alpha: p.dark ? (lit ? .22 : .16) : (lit ? .12 : .08)),
                    edge.withValues(alpha: p.dark ? .05 : .02),
                    Colors.black.withValues(alpha: p.dark ? .25 : 0),
                  ],
                ),
              ),
              child: InkWell(
                onTap: widget.onTap,
                onFocusChange: (on) => setState(() => _focus = on),
                onHighlightChanged: (on) => setState(() => _pressed = on),
                mouseCursor: SystemMouseCursors.click,
                child: LayoutBuilder(builder: (context, box) {
                  // Small phones: a smaller icon and photo, so the counts keep their room.
                  final small = box.maxWidth < 330;
                  // The icon: large on a wide card, smaller on a phone so the words keep room.
                  final icon = small ? 50.0 : (box.maxWidth < 480 ? 58.0 : 72.0);
                  // A phone-width card gives the photo less, so the counts stay whole.
                  // Whole pixels: a fractional edge shows as a faint line on the web.
                  final photoWidth = (box.maxWidth * (box.maxWidth < 420 ? .3 : .4)).roundToDouble();
                  return Stack(children: [
                    // Faint light lines sweeping across the card's middle.
                    Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _CardLight(edge, dark: p.dark)))),
                    if (photo != null) ...[
                      Positioned(
                        top: 0,
                        bottom: 0,
                        right: 0,
                        width: photoWidth,
                        // A little darker in dark mode, so the photo stays behind the
                        // text: a shade over it, not a colour filter, which in the web
                        // build tinted the whole list behind the cards too.
                        // The photo itself fades out towards the text, so the
                        // card's own tinted glass shows through with no seam.
                        child: ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [Color(0x00FFFFFF), Color(0x00FFFFFF), Color(0x99FFFFFF), Color(0xFFFFFFFF)],
                            stops: [0, .08, .3, .58],
                          ).createShader(bounds),
                          child: Stack(fit: StackFit.expand, children: [
                            PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 500),
                            if (p.dark) const ColoredBox(color: Color(0x1F000000)),
                          ]),
                        ),
                      ),
                    ],
                    Padding(
                      padding: EdgeInsets.fromLTRB(small ? 14 : 20, 16, 12, 16),
                      child: Row(children: [
                        Container(
                          width: icon,
                          height: icon,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [color.withValues(alpha: p.dark ? .3 : .2), color.withValues(alpha: p.dark ? .12 : .08)],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: color.withValues(alpha: .55), width: 1.4),
                            boxShadow: [BoxShadow(color: color.withValues(alpha: .25), blurRadius: 12)],
                          ),
                          child: Icon(widget.icon, color: color, size: icon * .53),
                        ),
                        SizedBox(width: small ? 12 : 18),
                        Expanded(child: widget.body),
                        // Keep the text and the percentage on the plain part of the
                        // card: up to the photo, which the arrow sits on.
                        SizedBox(width: trailing == null ? math.max(12.0, photoWidth - 46) : 12),
                        if (trailing != null) trailing,
                        const SizedBox(width: 4),
                        // The arrow: a button of its own doing what the card does,
                        // so a tap on it opens the category once.
                        Material(
                          color: photo == null ? Colors.transparent : const Color(0x99000000),
                          shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: photo == null ? 0 : .5), width: 1.4)),
                          child: InkResponse(
                            onTap: widget.onTap,
                            radius: 24,
                            child: SizedBox.square(
                              dimension: small ? 40 : 46,
                              child: Icon(Icons.chevron_right_rounded, size: 28, color: photo == null ? p.muted : Colors.white),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ]);
                }),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// A few faint lines of [color] sweeping down across a card, like light on
/// glass.
class _CardLight extends CustomPainter {
  _CardLight(this.color, {required this.dark});

  final Color color;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    for (var i = 0; i < 3; i++) {
      final dx = i * w * .035;
      final path = Path()
        ..moveTo(w * .32 + dx, -2)
        ..cubicTo(w * .46 + dx, h * .08, w * .52 + dx, h * .5, w * .7 + dx, h * .62);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = LinearGradient(colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: (dark ? .28 : .16) - i * .07),
            color.withValues(alpha: 0),
          ]).createShader(Rect.fromLTWH(w * .3, 0, w * .45, h)),
      );
    }
  }

  @override
  bool shouldRepaint(_CardLight old) => old.color != color || old.dark != dark;
}

/// A dashed square with a camera and a plus: add a photo of a sign.
class _AddBox extends StatelessWidget {
  const _AddBox({required this.p, required this.onTap});

  final CollectionPalette p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: context.t('Add a sign'),
      child: InkWell(
        key: const ValueKey('collection-add-mine'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: CustomPaint(
          painter: _Dashes(color: p.accent.withValues(alpha: .7)),
          child: SizedBox.square(dimension: 64, child: Icon(Icons.add_a_photo_outlined, color: p.accent, size: 26)),
        ),
      ),
    );
  }
}

class _Dashes extends CustomPainter {
  const _Dashes({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)));
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}
