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
          card: Color(0xFF171C19),
          border: Color(0xFF29332D),
          accent: Color(0xFF4EDB68),
          text: Color(0xFFF2F4F1),
          muted: Color(0xFF9BA59E),
          track: Color(0xFF2A332D),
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
  'food': (Icons.restaurant, Color(0xFFF2994A), 'food-keopi'),
  'menu': (Icons.receipt_long, Color(0xFF5B9CF6), 'menu-menyu'),
  'transit': (Icons.directions_subway_filled, Color(0xFFF2615B), 'transit-jihacheol'),
  'notices': (Icons.warning_rounded, Color(0xFFF6C744), 'notice-churipgeumji'),
  'pay': (Icons.credit_card, Color(0xFFA27BF5), 'pay-kadeugyeolje'),
  'services': (Icons.storefront, Color(0xFF4EDB68), 'svc-pyeonuijeom'),
  'medical': (Icons.local_pharmacy, Color(0xFF4FD1C5), 'med-yakguk'),
  'travel': (Icons.luggage, Color(0xFF59C3F5), 'trv-hotel'),
};

void _openScan(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ScanPage()));

/// "My sign collection" (home): the totals, then one card per category and
/// My Signs. The first six categories show until "See all".
class SignCollection extends ConsumerStatefulWidget {
  const SignCollection({super.key, required this.decks});

  final List<Deck> decks;

  @override
  ConsumerState<SignCollection> createState() => _SignCollectionState();
}

class _SignCollectionState extends ConsumerState<SignCollection> {
  static const _shown = 6;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final p = CollectionPalette.of(context);
    final theme = Theme.of(context);
    final c = ref.watch(collectionProvider);
    final decks = widget.decks;
    final visible = _all ? decks : decks.take(_shown);
    final narrow = MediaQuery.sizeOf(context).width < 380;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
            // One line always; it shrinks a little on the smallest phones.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                context.t('My sign collection'),
                maxLines: 1,
                style: theme.textTheme.headlineSmall?.copyWith(fontSize: narrow ? 24 : 28, fontWeight: FontWeight.w800, color: p.text),
              ),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            key: const ValueKey('collection-add'),
            style: OutlinedButton.styleFrom(
              backgroundColor: p.dark ? const Color(0xFF15301E) : p.accent.withValues(alpha: .08),
              foregroundColor: p.text,
              side: BorderSide(color: p.accent.withValues(alpha: .6)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              minimumSize: const Size(0, 46),
              textStyle: theme.textTheme.labelLarge?.copyWith(fontSize: 14),
            ),
            icon: Icon(Icons.photo_camera, color: p.accent, size: 20),
            label: Text(context.t('Add a sign')),
            onPressed: () => _openScan(context),
          ),
        ]),
        const SizedBox(height: 4),
        Text(context.t('Collect the signs you find on the street.'), style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
        const SizedBox(height: 16),
        _Summary(collection: c, decks: decks, p: p),
        const SizedBox(height: 26),
        Row(children: [
          Expanded(
              child:
                  Text(context.t('Categories'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: p.text))),
          if (decks.length > _shown)
            TextButton(
              key: const ValueKey('collection-all'),
              style: TextButton.styleFrom(foregroundColor: p.muted),
              onPressed: () => setState(() => _all = !_all),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(_all ? context.t('Show less') : context.t('See all')),
                const SizedBox(width: 2),
                Icon(_all ? Icons.expand_less : Icons.chevron_right, size: 20),
              ]),
            ),
        ]),
        const SizedBox(height: 8),
        for (final d in visible)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: _CategoryCard(deck: d, collected: c.perDeck[d.id] ?? 0, p: p)),
        _MySignsCard(p: p),
      ],
    );
  }
}

/// The totals: signs collected (with this week's new ones) above a thin
/// rule, then the categories started and the overall share. The upper half
/// opens the list of collected signs, the lower half the categories.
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
    Widget label(IconData icon, String text) => Row(children: [
          Icon(icon, size: 17, color: p.muted),
          const SizedBox(width: 6),
          Flexible(child: Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: p.muted, fontSize: 14))),
        ]);
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(value: c.overall, minHeight: 8, color: p.accent, backgroundColor: p.track),
    );
    final overallRow = Row(children: [
      Expanded(child: Text(context.t('Collected overall'), style: theme.textTheme.bodyMedium?.copyWith(color: p.muted))),
      Text(percent, style: theme.textTheme.titleMedium?.copyWith(color: p.accent, fontWeight: FontWeight.w800)),
    ]);
    final count = Text.rich(TextSpan(children: [
      TextSpan(text: '$started', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: p.text, height: 1.1)),
      TextSpan(text: ' / ${decks.length}', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: p.muted, height: 1.1)),
    ]));

    final more = Icon(Icons.chevron_right, size: 24, color: p.muted);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Tap(
          key: const ValueKey('collected-open'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CollectedPage())),
          child: Row(children: [
            const _PhotoStack(size: 80),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                label(Icons.inventory_2_outlined, context.t('Signs collected so far')),
                const SizedBox(height: 2),
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text('${c.collected}',
                      style: TextStyle(
                          fontSize: 42,
                          fontWeight: FontWeight.w800,
                          color: p.text,
                          height: 1.1,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                  const SizedBox(width: 6),
                  Flexible(child: Text(context.t('signs'), style: theme.textTheme.titleMedium?.copyWith(color: p.muted))),
                ]),
                const SizedBox(height: 2),
                Row(children: [
                  Icon(Icons.arrow_upward_rounded, size: 17, color: p.accent),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(context.t('This week +{n}', {'n': c.thisWeek}),
                        style: theme.textTheme.bodyMedium?.copyWith(color: p.accent, fontWeight: FontWeight.w700)),
                  ),
                ]),
              ]),
            ),
            more,
          ]),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Divider(height: 12, thickness: 1, color: p.border)),
        _Tap(
          key: const ValueKey('categories-open'),
          onTap: () => showCategoryProgress(context),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Expanded(child: label(Icons.track_changes, context.t('Categories collected'))), more]),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              count,
              const SizedBox(width: 18),
              Expanded(child: Column(children: [overallRow, const SizedBox(height: 8), bar])),
            ]),
          ]),
        ),
      ]),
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
  const _PhotoStack({required this.size});

  final double size;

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
    return SizedBox(
      width: size * 1.15,
      height: size,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        for (var i = 0; i < photos.length; i++)
          Transform.translate(
            offset: Offset(photos.length == 1 ? 0 : shifts[i], 0),
            child: Transform.rotate(angle: photos.length == 1 ? 0 : angles[i], child: _Print(photo: photos[i], size: size)),
          ),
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
      p: p,
      photo: photo,
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DeckPage(deckId: deck.id))),
      icon: look?.$1 ?? Icons.style,
      color: look?.$2 ?? p.accent,
      body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(localized(deck.title, lang),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: p.text)),
        const SizedBox(height: 2),
        Text(context.t('{n} signs / goal {total}', {'n': collected, 'total': total}),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: p.muted, fontSize: 13)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: share, minHeight: 6, color: p.accent, backgroundColor: p.track),
            ),
          ),
          const SizedBox(width: 10),
          Text('${(share * 100).round()}%', style: theme.textTheme.labelLarge?.copyWith(color: p.accent, fontWeight: FontWeight.w800)),
        ]),
      ]),
    );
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

/// The shared layout of a category row.
class _Tile extends StatelessWidget {
  const _Tile(
      {required this.p,
      required this.photo,
      required this.onTap,
      required this.icon,
      required this.color,
      required this.body,
      this.trailing});

  final CollectionPalette p;
  final SignPhoto? photo;
  final VoidCallback onTap;
  final IconData icon;
  final Color color;
  final Widget body;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    return Material(
      color: p.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: p.border)),
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(builder: (context, box) {
          // Small phones: a smaller icon and photo, so the counts keep their room.
          final small = box.maxWidth < 330;
          final photoWidth = box.maxWidth * (small ? .32 : .38);
          return Stack(children: [
            if (photo != null) ...[
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: photoWidth,
                child: ColorFiltered(
                  // A little darker in dark mode, so the photo stays behind the text.
                  colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: p.dark ? .22 : 0), BlendMode.darken),
                  child: PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 400),
                ),
              ),
              // The photo fades into the card towards the text.
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: photoWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [p.card, p.card.withValues(alpha: .85), p.card.withValues(alpha: .3), p.card.withValues(alpha: 0)],
                      stops: const [0, .3, .7, 1],
                    ),
                  ),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
              child: Row(children: [
                Container(
                  width: small ? 44 : 52,
                  height: small ? 44 : 52,
                  decoration: BoxDecoration(color: color.withValues(alpha: p.dark ? .16 : .13), borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: color, size: small ? 23 : 27),
                ),
                SizedBox(width: small ? 12 : 14),
                Expanded(child: body),
                // Keep the text and the percentage on the plain part of the card.
                SizedBox(width: trailing == null ? photoWidth * (small ? .55 : .62) : 12),
                if (trailing != null) trailing!,
                const SizedBox(width: 4),
                Container(
                  width: 28,
                  height: 28,
                  decoration: photo == null ? null : const BoxDecoration(color: Color(0x59000000), shape: BoxShape.circle),
                  child: Icon(Icons.chevron_right, size: 22, color: photo == null ? p.muted : Colors.white),
                ),
              ]),
            ),
          ]);
        }),
      ),
    );
  }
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
