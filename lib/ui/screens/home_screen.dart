import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/my_signs_repository.dart';
import '../../l10n/strings.dart';
import '../../models/deck.dart';
import '../../models/sign_card.dart';
import '../../models/sign_photo.dart';
import '../../scan/scan_page.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../theme.dart';
import '../widgets/marker_text.dart';
import '../widgets/photo_image.dart';
import 'card_photo_page.dart';
import 'deck_page.dart';
import 'search_page.dart';
import 'session_screen.dart';
import 'settings_sheet.dart';

/// SCR-02, home. Ordered by what people come for:
/// 1. reading a sign now (camera or a photo they already have),
/// 2. trying that on real street photos (also the whole demo on the web),
/// 3. today's study, in one line,
/// 4. the decks, as a quiet list.
/// Once the read actions scroll away, a "Read a sign" button stays at hand.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scroll = ScrollController();
  bool _showRead = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final show = _scroll.offset > 260;
      if (show != _showRead) setState(() => _showRead = show);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final decks = ref.watch(decksProvider);
    return Scaffold(
      floatingActionButton: cameraReadingAvailable
          ? AnimatedScale(
              scale: _showRead ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: FloatingActionButton.extended(
                heroTag: 'read',
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                elevation: 2,
                onPressed: () => _openCamera(context),
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(context.t('Read a sign')),
              ),
            )
          : null,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppTheme.maxContentWidth),
            child: decks.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => _LoadError(onRetry: () => ref.invalidate(decksProvider)),
              data: (decks) => CustomScrollView(
                controller: _scroll,
                slivers: [
                  const _TopBar(),
                  const SliverToBoxAdapter(child: _ReadHero()),
                  const SliverToBoxAdapter(child: _RealSigns()),
                  const SliverToBoxAdapter(child: _Today()),
                  SliverToBoxAdapter(child: _SectionLabel(context.t('Decks'))),
                  SliverList.list(children: [
                    _DeckRow(deck: ref.watch(myDeckProvider)),
                    for (final deck in decks) _DeckRow(deck: deck),
                  ]),
                  const SliverToBoxAdapter(child: SizedBox(height: 96)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void _openCamera(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ScanPage()));

/// Opens the session screen if [start] produced a queue, otherwise shows
/// [emptyMessage].
void openSession(BuildContext context, bool Function() start, {required String emptyMessage}) {
  if (start()) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SessionScreen()));
  } else {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(emptyMessage)));
  }
}

/// Wordmark and the two global tools, pinned so search and settings stay at
/// hand while scrolling.
class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      titleSpacing: AppTheme.gutter,
      title: Row(children: [
        Semantics(
          header: true,
          label: 'SignSwipe',
          child: ExcludeSemantics(
            child: Text.rich(TextSpan(children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: MarkerText('Sign', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -.6)),
              ),
              TextSpan(text: 'Swipe', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -.6)),
            ])),
          ),
        ),
      ]),
      actions: [
        IconButton(
          tooltip: context.t('Search signs'),
          icon: const Icon(Icons.search),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchPage())),
        ),
        IconButton(
          tooltip: context.t('Settings'),
          icon: const Icon(Icons.tune),
          onPressed: () => showSettingsSheet(context),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

/// The promise of the app in one line, and the two ways to keep it. On the
/// web there is no camera reading, so it says so and points at the real
/// photos below instead of showing buttons that can't work.
class _ReadHero extends StatelessWidget {
  const _ReadHero();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppTheme.gutter, AppTheme.s4, AppTheme.gutter, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('Tap any word on a sign.'), style: theme.textTheme.headlineMedium),
        const SizedBox(height: AppTheme.s2),
        Text(
          context.t('Take or choose a photo, then tap the text you want: the meaning appears right beside it.'),
          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppTheme.s5),
        if (cameraReadingAvailable)
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _openCamera(context),
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(context.t('Take a photo')),
              ),
            ),
            const SizedBox(width: AppTheme.s3),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => readPhotoFromGallery(context),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(context.t('Choose a photo')),
              ),
            ),
          ])
        else
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.smartphone, size: 18, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: AppTheme.s2),
            Expanded(
              child: Text(
                context.t('Reading your own photos works in the Android and iOS app. Here, try it on the real signs below.'),
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ]),
      ]),
    );
  }
}

/// Real street photos to explore right away: the first thing a new user can
/// do without a camera, and a showcase of what photo analysis does. Each
/// photo is shown whole at its own shape.
class _RealSigns extends ConsumerWidget {
  const _RealSigns();

  static const _height = 172.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = ref.watch(photosProvider).valueOrNull;
    final cards = ref.watch(allCardsProvider);
    if (photos == null || photos.isEmpty) return const SizedBox.shrink();
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final theme = Theme.of(context);
    // The richest photos first: more text to tap.
    final items = <_RealSign>[];
    for (final p in photos.values) {
      final card = _RealSign.cardFor(p, cards);
      if (card != null) items.add(_RealSign(p, card));
    }
    items.sort((a, b) => b.photo.areas.length.compareTo(a.photo.areas.length));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionLabel(context.t('Try it on real signs')),
      SizedBox(
        height: _height + 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
          itemCount: items.length,
          separatorBuilder: (context, index) => const SizedBox(width: AppTheme.s3),
          itemBuilder: (context, i) {
            final photo = items[i].photo, card = items[i].card;
            final double width = (_height * photo.width / photo.height).clamp(108.0, 250.0);
            final title = lang == 'ko' ? card.textKo : localized(card.meaning, lang).split(RegExp(r'[,—(]')).first.trim();
            return Semantics(
              button: true,
              label: '$title, ${context.tn(photo.areas.length, '{n} text to tap', '{n} texts to tap')}',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTheme.radius),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => CardPhotoPage(card: card, photo: photo, hideAnswer: false),
                )),
                child: SizedBox(
                  width: width,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _PhotoFrame(photo: photo, width: width, height: _height),
                    const SizedBox(height: AppTheme.s2),
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    Text(
                      context.tn(photo.areas.length, '{n} text to tap', '{n} texts to tap'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

/// A real photo with the study card it best stands for.
class _RealSign {
  const _RealSign(this.photo, this.card);

  final SignPhoto photo;
  final SignCard card;

  /// The card whose sign is the photo's biggest text (the pharmacy photo is
  /// "Pharmacy", not the small "Pull" on its door).
  static SignCard? cardFor(SignPhoto photo, List<SignCard> cards) {
    SignCard? best;
    var bestSize = -1.0;
    for (final c in cards) {
      if (c.photo != photo.key) continue;
      final ko = c.textKo.replaceAll(' ', '');
      var size = 0.0;
      for (final a in photo.areas) {
        final t = a.text?.replaceAll(' ', '') ?? '';
        if (t.contains(ko)) size = size > a.box.width * a.box.height ? size : a.box.width * a.box.height;
      }
      if (size > bestSize) {
        bestSize = size;
        best = c;
      }
    }
    return best;
  }
}

/// A photo whole (letterboxed in its slot, never cropped) on a dark mat.
class _PhotoFrame extends StatelessWidget {
  const _PhotoFrame({required this.photo, required this.width, required this.height});

  final SignPhoto photo;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radius),
      child: SizedBox(
        width: width,
        height: height,
        child: ColoredBox(color: const Color(0xFF1B1A16), child: PhotoImage(photo)),
      ),
    );
  }
}

/// Today's study in one compact block: how many signs, a thin progress line
/// and one action. The streak rides along as a small note.
class _Today extends ConsumerWidget {
  const _Today();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(homeStatsProvider);
    final goal = ref.watch(settingsProvider.select((s) => s.sessionSize));
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final session = ref.read(sessionProvider.notifier);
    final todo = stats.dueCount + stats.newRemainingToday;
    final hasWork = todo > 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _SectionLabel(
        context.t('Today'),
        trailing: stats.streak > 0
            ? Text(context.tn(stats.streak, '{n} day streak', '{n} day streak'), style: AppTheme.kicker(context).copyWith(letterSpacing: .2))
            : null,
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (hasWork) ...[
            Text('$todo', style: theme.textTheme.displaySmall),
            const SizedBox(width: AppTheme.s3),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                hasWork ? context.tn(todo, 'sign to read', 'signs to read') : context.t("Today's study is done!"),
                style: theme.textTheme.titleMedium,
              ),
              Text(
                hasWork
                    ? context.t('{due} to review · {fresh} new', {'due': stats.dueCount, 'fresh': stats.newRemainingToday})
                    : context.t('Come back tomorrow, or learn a few more.'),
                style: muted,
              ),
            ]),
          ),
          const SizedBox(width: AppTheme.s3),
          hasWork
              ? FilledButton(
                  onPressed: () => openSession(context, session.start, emptyMessage: context.t('Nothing to study right now.')),
                  child: Text(context.t('Start')),
                )
              : OutlinedButton(
                  onPressed: () => openSession(
                    context,
                    session.startExtra,
                    emptyMessage: context.t("You've seen every sign. Come back for your next review!"),
                  ),
                  child: Text(context.t('Learn more')),
                ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppTheme.gutter, AppTheme.s3, AppTheme.gutter, 0),
        child: Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(value: (stats.reviewsToday / goal).clamp(0.0, 1.0)),
            ),
          ),
          const SizedBox(width: AppTheme.s2),
          Text('${stats.reviewsToday}/$goal', style: muted?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    ]);
  }
}

/// A small spaced-capitals label over a section, with a hairline above it.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppTheme.gutter, AppTheme.s5, AppTheme.gutter, AppTheme.s3),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Divider(),
        const SizedBox(height: AppTheme.s3),
        Row(children: [
          Expanded(child: Semantics(header: true, child: Text(text.toUpperCase(), style: AppTheme.kicker(context)))),
          if (trailing != null) trailing!,
        ]),
      ]),
    );
  }
}

/// A deck as one quiet row: icon, name, size and how much is learned.
class _DeckRow extends ConsumerWidget {
  const _DeckRow({required this.deck});

  final Deck deck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mastery = ref.watch(deckMasteryProvider(deck.id));
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final theme = Theme.of(context);
    final mine = deck.id == MySignsRepository.deckId;
    final subtitle = mine
        ? (deck.cards.isEmpty
            ? context.t('Signs you save from photos land here')
            : context.tn(deck.cards.length, '{n} sign you saved', '{n} signs you saved'))
        : context.t('{n} signs', {'n': deck.cards.length});
    final percent = (mastery * 100).round();
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DeckPage(deckId: deck.id))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter, vertical: AppTheme.s3),
        child: Row(children: [
          SizedBox(width: 40, child: Text(deck.icon, style: const TextStyle(fontSize: 26), textAlign: TextAlign.center)),
          const SizedBox(width: AppTheme.s3),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(localized(deck.title, lang), style: theme.textTheme.titleMedium),
              Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ]),
          ),
          if (!(mine && deck.cards.isEmpty)) ...[
            const SizedBox(width: AppTheme.s2),
            _Mastery(value: mastery, label: '$percent%'),
          ],
          const SizedBox(width: AppTheme.s1),
          Icon(Icons.chevron_right, color: theme.colorScheme.outline),
        ]),
      ),
    );
  }
}

/// How much of a deck is learned, as a short bar with its number.
class _Mastery extends StatelessWidget {
  const _Mastery({required this.value, required this.label});

  final double value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 44,
          child: ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: value, minHeight: 3)),
        ),
        const SizedBox(width: AppTheme.s2),
        SizedBox(
          width: 36,
          child: Text(label,
              textAlign: TextAlign.end,
              style: theme.textTheme.labelMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      ]),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.s6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.t('Could not load signs.'), style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: AppTheme.s3),
          OutlinedButton(onPressed: onRetry, child: Text(context.t('Retry'))),
        ]),
      ),
    );
  }
}
