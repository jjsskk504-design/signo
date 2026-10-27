import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../scan/scan_page.dart';
import '../../state/providers.dart';
import '../../models/sign_card.dart';
import '../../models/sign_photo.dart';
import '../../models/sign_scene.dart';
import '../../scan/quality/frame_analyzer.dart' show NRect;
import '../../state/session_controller.dart';
import '../theme.dart';
import 'card_detail_page.dart';
import 'community/community_page.dart';
import 'home_stats.dart';
import 'search_page.dart';
import 'session_screen.dart';
import 'study_plan_sheet.dart';
import '../../state/header_quote.dart';
import '../widgets/sign_collection.dart';
import 'tabs.dart';
import '../widgets/brand.dart';
import '../widgets/card_faces.dart' show signAreas, signFocus;
import '../widgets/photo_fill.dart';
import '../widgets/signboard.dart';

/// SCR-02: the app's tabs: home, study, the camera, the community and me
/// (the profile); the word book opens from study and from me. The camera
/// opens over them, full screen.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _camera = 2;
  int _tab = 0;

  void _go(int tab) {
    if (tab == _camera) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ScanPage()));
      return;
    }
    // Coming back to home: another quote under the name.
    if (tab == 0 && _tab != 0) ref.read(headerQuoteProvider.notifier).next();
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _tab < _camera ? _tab : _tab - 1,
        children: [
          for (final (i, page) in [
            (0, _HomeTab(onProfile: () => _go(4))),
            (1, StudyTab(onCommunity: () => _go(3))),
            (3, CommunityPage(onStudy: () => _go(1), active: _tab == 3)),
            (4, ProfileTab(onCommunity: () => _go(3))),
          ])
            // The tabs out of sight keep their place but stop animating.
            TickerMode(enabled: _tab == i, child: page),
        ],
      ),
      bottomNavigationBar: _TabBar(selected: _tab, onSelect: _go),
    );
  }
}

/// The tab bar: home, study, community and me on a dark rounded bar, with
/// the camera as a round lime button raised in the middle.
class _TabBar extends StatelessWidget {
  const _TabBar({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  /// The camera button's size, and how far it rises above the bar.
  static const _camera = 66.0, _rise = 22.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    Widget item(int index, String key, IconData icon, IconData selectedIcon, String label) => Expanded(
          child: _TabItem(
            key: ValueKey(key),
            icon: icon,
            selectedIcon: selectedIcon,
            label: context.t(label),
            selected: selected == index,
            onTap: () => onSelect(index),
          ),
        );
    return Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF0D110E) : scheme.surfaceContainerLowest,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: scheme.onSurface.withValues(alpha: .1))),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 20, offset: Offset(0, -4))],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(children: [
              item(0, 'tab-home', Icons.home_outlined, Icons.home_rounded, 'Home'),
              item(1, 'tab-study', Icons.menu_book_outlined, Icons.menu_book_rounded, 'Study'),
              // Room for the camera button above.
              const SizedBox(width: _camera + 16),
              item(3, 'tab-community', Icons.groups_outlined, Icons.groups_rounded, 'Community'),
              item(4, 'tab-profile', Icons.person_outline_rounded, Icons.person_rounded, 'Me'),
            ]),
          ),
        ),
      ),
      Positioned(
        top: -_rise,
        child: Semantics(
          button: true,
          label: context.t('Camera'),
          excludeSemantics: true,
          child: Material(
            key: const ValueKey('tab-camera'),
            shape: CircleBorder(side: BorderSide(color: dark ? const Color(0xFF0D110E) : scheme.surface, width: 5)),
            color: Colors.transparent,
            clipBehavior: Clip.antiAlias,
            elevation: 6,
            shadowColor: scheme.primary.withValues(alpha: .6),
            child: Ink(
              width: _camera,
              height: _camera,
              decoration: BoxDecoration(shape: BoxShape.circle, gradient: AppTheme.actionGradient(scheme)),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => onSelect(2),
                child: Icon(Icons.photo_camera_rounded, size: 30, color: scheme.onPrimary),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// One place on the tab bar: its icon over its name, lime when open.
class _TabItem extends StatelessWidget {
  const _TabItem({super.key, required this.icon, required this.selectedIcon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(selected ? selectedIcon : icon, color: color, size: 26),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label,
                maxLines: 1,
                style: theme.textTheme.labelSmall?.copyWith(color: color, fontWeight: selected ? FontWeight.w800 : FontWeight.w500, fontSize: 12)),
          ),
        ]),
      ),
    );
  }
}

/// The home tab (FR-PRG-01): the app's name, today's sign with the woman
/// looking at it, today's goal, streak, level and signs collected, the
/// camera and swipe study as two big actions, and the signs by difficulty.
class _HomeTab extends ConsumerWidget {
  const _HomeTab({required this.onProfile});

  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decks = ref.watch(decksProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: DecoratedBox(
        decoration: AppTheme.page(Theme.of(context).colorScheme),
        child: SafeArea(
          bottom: false,
          child: decks.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('${context.t('Could not load signs.')}\n$e', textAlign: TextAlign.center)),
            data: (decks) => Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  key: const ValueKey('home-list'),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  children: [
                    _Header(onProfile: onProfile),
                    const SizedBox(height: 16),
                    const _TodayCard(),
                    const SizedBox(height: 12),
                    const HomeFigures(),
                    const SizedBox(height: 12),
                    const _HomeActions(),
                    const SizedBox(height: 30),
                    SignCollection(decks: decks, categories: false),
                    const SizedBox(height: 16),
                    const StudyStatsCard(),
                    const SizedBox(height: 16),
                    const ReadSignButton(),
                    const SizedBox(height: 12),
                    const WordbookLink(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The app's mark and name with a quote under it that changes with each
/// visit, search and the profile, over a lime curve sweeping down from the
/// left.
class _Header extends ConsumerWidget {
  const _Header({required this.onProfile});

  final VoidCallback onProfile;

  /// The two round buttons' size.
  static const button = 54.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final quote = context.t(studyQuotes[ref.watch(headerQuoteProvider)]);
    return LayoutBuilder(builder: (context, box) {
      // On a phone the quote takes the width under the name and the buttons
      // (up to two lines); on a wider screen one line beside them.
      final wide = box.maxWidth >= 520;
      final mark = wide ? 64.0 : 56.0;
      final name = theme.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w900,
        letterSpacing: -1,
        height: 1.05,
        fontSize: wide ? 38 : 32,
      );
      final line = _HeaderQuote(text: quote, lines: wide ? 1 : 2);
      final buttons = Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox.square(
          dimension: button,
          child: IconButton(
            tooltip: context.t('Search signs'),
            style: IconButton.styleFrom(
              backgroundColor: Colors.black.withValues(alpha: .28),
              side: BorderSide(color: scheme.onSurface.withValues(alpha: .22), width: 1.3),
            ),
            icon: const Icon(Icons.search_rounded, size: 28),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchPage())),
          ),
        ),
        const SizedBox(width: 12),
        Tooltip(
          message: context.t('Profile'),
          child: InkResponse(
            onTap: onProfile,
            radius: button / 2,
            child: Container(
              width: button,
              height: button,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: .28),
                border: Border.all(color: scheme.primary, width: 2),
                boxShadow: [BoxShadow(color: scheme.primary.withValues(alpha: .22), blurRadius: 14)],
              ),
              child: Icon(Icons.person_rounded, color: scheme.primary, size: 30),
            ),
          ),
        ),
      ]);
      return Stack(clipBehavior: Clip.none, children: [
        const Positioned(left: -16, right: -16, top: -12, bottom: -18, child: HeaderGlow(key: ValueKey('header-glow'))),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              BrandLogo(key: const ValueKey('brand-logo'), size: mark),
              SizedBox(width: wide ? 20 : 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      TextSpan(style: name, children: [
                        const TextSpan(text: 'Sign'),
                        TextSpan(text: 'o', style: TextStyle(color: scheme.primary)),
                      ]),
                      semanticsLabel: 'Signo',
                    ),
                  ),
                  if (wide) ...[const SizedBox(height: 4), line],
                ]),
              ),
              const SizedBox(width: 12),
              buttons,
            ]),
            if (!wide) Padding(padding: EdgeInsets.only(left: mark + 14, top: 6), child: line),
          ]),
        ),
      ]);
    });
  }
}

/// The header's quote between lime quotation marks, at a fixed height of
/// [lines] lines so the header never jumps, fading from one to the next.
class _HeaderQuote extends StatelessWidget {
  const _HeaderQuote({required this.text, required this.lines});

  final String text;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface.withValues(alpha: .82), height: 1.35, fontSize: 14);
    final mark = TextStyle(color: scheme.primary, fontWeight: FontWeight.w900, fontSize: 18, height: 1);
    final height = (style?.fontSize ?? 14) * (style?.height ?? 1.35) * MediaQuery.textScalerOf(context).scale(1) * lines + 2;
    return SizedBox(
      key: const ValueKey('header-quote'),
      height: height,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, if (current != null) current]),
        child: Text.rich(
          key: ValueKey(text),
          TextSpan(style: style, children: [
            TextSpan(text: '“ ', style: mark),
            TextSpan(text: text),
            TextSpan(text: ' ”', style: mark),
          ]),
          semanticsLabel: text,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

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

/// Today's study, or a few more signs once it is done: first the plan
/// (the signs, today's goal and a goal time), then the study itself.
void _startStudy(BuildContext context, WidgetRef ref) => showStudyPlanSheet(context);

/// Today's sign (C-25), as large as the column: the sign to read next, as a
/// scene of someone looking at it when there is one
/// (assets/content/scenes.json), else as its own photo with her in front;
/// over it the day's count and a button to start.
class _TodayCard extends ConsumerWidget {
  const _TodayCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(homeStatsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasWork = stats.dueCount > 0 || stats.newRemainingToday > 0;
    // With every sign studied, the one due back soonest rather than an
    // empty frame.
    final next = ref.watch(nextCardProvider) ?? ref.watch(upcomingCardProvider);
    final todo = stats.dueCount + stats.newRemainingToday;

    return Container(
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: scheme.primary.withValues(alpha: .55), width: 1.2),
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: scheme.primary.withValues(alpha: .10), blurRadius: 18)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: AspectRatio(
          key: const ValueKey('today-frame'),
          // A fixed frame, so the card keeps its size as the sign changes.
          aspectRatio: 1.2,
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: scheme.surfaceContainerHigh),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              // Both pictures fill the frame while they cross-fade (the default
              // layout lets a photo shrink to its pixels).
              layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
              child: _NextSignPicture(key: ValueKey(next?.id), card: next),
            ),
            // A shade under the words at the bottom.
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [.45, .75, 1],
                    colors: [Color(0x00000000), Color(0x99000000), Color(0xE6000000)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              // Room for the arrow on the right.
              right: 84,
              bottom: 18,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    _TodayTitle(
                      text: hasWork ? context.tn(todo, '{n} sign to read today', '{n} signs to read today') : context.t("Today's study is done!"),
                      count: hasWork ? todo : null,
                      style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 26, height: 1.2),
                      accent: AppTheme.lime,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      hasWork
                          ? context.t('Read the signs around you and learn what they mean!')
                          : context.t('Come back tomorrow, or learn a few more.'),
                      style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: .86), height: 1.3),
                    ),
                  ]),
                ),
              ]),
            ),
            // The whole picture is the button: a tap starts today's study.
            Positioned.fill(
              child: Semantics(
                button: true,
                label: hasWork ? context.t('Start swiping') : context.t('Learn more signs'),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(key: const ValueKey('today-start'), onTap: () => _startStudy(context, ref)),
                ),
              ),
            ),
            // The arrow does the same, over the picture.
            Positioned(
              right: 16,
              bottom: 18,
              child: SizedBox.square(
                dimension: 58,
                child: Material(
                  color: Colors.black.withValues(alpha: .35),
                  shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: .6), width: 1.5)),
                  child: IconButton(
                    tooltip: hasWork ? context.t('Start swiping') : context.t('Learn more signs'),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 28),
                    onPressed: () => _startStudy(context, ref),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 16,
              left: 16,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 7, 14, 7),
                decoration: ShapeDecoration(
                    color: scheme.brightness == Brightness.dark ? AppTheme.lime : scheme.primary, shape: const StadiumBorder()),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.track_changes_rounded, size: 18, color: scheme.onPrimary),
                  const SizedBox(width: 6),
                  Text(context.t("Today's sign"),
                      style: theme.textTheme.labelLarge?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
            if (next != null)
              Positioned(
                top: 6,
                right: 6,
                child: PopupMenuButton<void>(
                  icon:
                      const Icon(Icons.more_vert_rounded, color: Colors.white, shadows: [Shadow(color: Color(0x99000000), blurRadius: 6)]),
                  itemBuilder: (_) => [
                    PopupMenuItem<void>(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CardDetailPage(cardId: next.id))),
                      child: Text(context.t('See this sign')),
                    ),
                  ],
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Today's line in white with its count ("5개", "5 signs") in lime; the
/// whole line in white when there is no count in it.
class _TodayTitle extends StatelessWidget {
  const _TodayTitle({required this.text, required this.count, required this.style, required this.accent});

  final String text;
  final int? count;
  final TextStyle? style;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final n = count;
    // The count and the word after it, if it sits at the end ("간판 5개"),
    // else the number alone.
    final match = n == null ? null : (RegExp('$n\\S*\$').firstMatch(text) ?? RegExp('$n').firstMatch(text));
    if (match == null) return Text(text, style: style);
    return Text.rich(
      TextSpan(style: style, children: [
        TextSpan(text: text.substring(0, match.start)),
        TextSpan(text: match.group(0), style: TextStyle(color: accent)),
        TextSpan(text: text.substring(match.end)),
      ]),
      semanticsLabel: text,
    );
  }
}

/// The camera and swipe study, as two big actions under today's sign.
class _HomeActions extends ConsumerWidget {
  const _HomeActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(homeStatsProvider);
    final hasWork = stats.dueCount > 0 || stats.newRemainingToday > 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _ActionTile(
        lime: true,
        icon: Icons.photo_camera_rounded,
        title: context.t('Scan a sign'),
        subtitle: context.t('Read it straight from a photo'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanPage())),
      ),
      const SizedBox(height: 10),
      _ActionTile(
        lime: false,
        icon: Icons.library_add_check_outlined,
        title: hasWork ? context.t('Start swiping') : context.t('Learn more signs'),
        subtitle: hasWork
            ? context.t('{due} to review · {fresh} new', {'due': stats.dueCount, 'fresh': stats.newRemainingToday})
            : context.t('Learn words from signs'),
        onTap: () => _startStudy(context, ref),
      ),
    ]);
  }
}

/// A big action: an icon in a rounded square, a title and a line, and a
/// chevron; lime for the main one.
class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.lime, required this.icon, required this.title, required this.subtitle, required this.onTap});

  final bool lime;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = lime ? scheme.onPrimary : scheme.onSurface;
    final radius = BorderRadius.circular(20);
    // The glow sits outside the button, so the ink layer does not cut it off.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          if (lime) BoxShadow(color: scheme.primary.withValues(alpha: .22), blurRadius: 24, spreadRadius: -2, offset: const Offset(0, 6))
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: lime ? AppTheme.actionGradient(scheme) : null,
            color: lime ? null : scheme.surfaceContainerLowest,
            borderRadius: radius,
            border: lime ? null : Border.all(color: scheme.onSurface.withValues(alpha: .1)),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: lime ? scheme.onPrimary.withValues(alpha: .1) : scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(14),
                    border: lime ? Border.all(color: scheme.onPrimary.withValues(alpha: .25), width: 1.4) : null,
                  ),
                  child: Icon(icon, color: fg, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: theme.textTheme.titleMedium?.copyWith(color: fg, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: fg.withValues(alpha: .72))),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: fg, size: 28),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The picture of the sign to read next: its scene when there is one, else
/// the sign's own photo filling the frame with the same woman cut out in
/// front of it. Nothing to study: just the frame.
class _NextSignPicture extends ConsumerWidget {
  const _NextSignPicture({super.key, required this.card});

  final SignCard? card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = this.card;
    if (card == null) return const SizedBox.expand();
    final scene = ref.watch(scenesProvider).valueOrNull?[card.id];
    if (scene == null) {
      final photo = card.photo == null ? null : ref.watch(photoProvider(card.photo!));
      final companion = ref.watch(companionProvider).valueOrNull;
      final keep = photo == null ? null : signFocus(card, photo);
      if (companion == null) {
        return photo != null ? PhotoFill(photo: photo, fill: true, minShown: 0, keep: keep) : Signboard(card: card);
      }
      return LayoutBuilder(builder: (context, box) {
        final layout = companionLayout(companion, photo, box.biggest, keep: keep, sign: photo == null ? const [] : signAreas(card, photo));
        final mark = companion.mark;
        return Stack(fit: StackFit.expand, children: [
          if (photo != null)
            PhotoFill(photo: photo, padding: layout.room, fill: layout.fill, minShown: 0, keep: keep)
          else
            Padding(padding: layout.room, child: Signboard(card: card)),
          // She stands at a bottom corner looking up at the sign: the left
          // one, or the right one facing left where that hides less of it.
          Positioned(
            key: const ValueKey('scene-companion'),
            left: layout.mirror ? null : 0,
            right: layout.mirror ? 0 : null,
            bottom: 0,
            height: layout.height,
            width: layout.height * companion.aspectRatio,
            child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
              ExcludeSemantics(
                child: Transform.flip(
                  flipX: layout.mirror,
                  child: Image.asset(
                    companion.asset,
                    fit: BoxFit.fill,
                    errorBuilder: (context, error, stack) => const SizedBox.shrink(),
                  ),
                ),
              ),
              if (mark != null) SceneQuestionMark(mark: layout.mirror ? SceneMark(x: 1 - mark.x, y: mark.y, size: mark.size) : mark),
            ]),
          ),
        ]);
      });
    }
    final mark = scene.mark;
    // The picture covers the frame (a 4:3 scene in the 1.2 frame would leave
    // bands above and below), cropped at the sides and kept to the top where
    // the sign hangs. It scales as one piece with the mark, so the mark lands
    // on the same spot of it at any card size.
    return ClipRect(
      child: FittedBox(
        key: const ValueKey('today-scene'),
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: scene.width.toDouble(),
          height: scene.height.toDouble(),
          child: Stack(fit: StackFit.expand, children: [
            Image.asset(
              scene.asset,
              fit: BoxFit.fill,
              semanticLabel: context.t('Someone looking at the sign {text}', {'text': card.textKo}),
              // A scene that fails to load falls back to the sign itself.
              errorBuilder: (context, error, stack) => Signboard(card: card),
            ),
            if (mark != null) SceneQuestionMark(mark: mark),
          ]),
        ),
      ),
    );
  }
}

/// How the woman and a card's own sign photo share a card of [size]. The photo is cropped to fill the card as far as it can with the
/// text in [keep] in view ([fill]; see [PhotoFill.keep]); where it still
/// leaves room, a narrower photo moves right ([room]) and a wider one goes to
/// the top. She stands full size beside a photo with room enough for her,
/// else smaller in front of it, shrinking to keep herself and her question
/// mark clear of its readable areas when she can; at the bottom-left corner,
/// or the bottom-right one facing left ([mirror]) where that hides none of
/// its text, or none of the sign's own ([sign]). [height] is hers.
({EdgeInsets room, bool fill, double height, bool mirror}) companionLayout(
  SceneCompanion companion,
  SignPhoto? photo,
  Size size, {
  List<List<NRect>>? keep,
  List<NRect> sign = const [],
}) {
  final beside = EdgeInsets.only(left: size.width * companion.photoLeft);
  if (photo == null) {
    return (room: beside, fill: false, height: size.height * companion.heightShare, mirror: false);
  }
  var room = EdgeInsets.zero;
  var fullSize = false;
  var shown = PhotoFill.place(photo, size, fill: true, minShown: 0, keep: keep);
  if (shown.width < size.width - 1) {
    final free = size.width - shown.width;
    fullSize = free >= beside.left;
    room = fullSize ? beside : EdgeInsets.only(left: free);
  } else if (shown.height < size.height - 1) {
    room = EdgeInsets.only(bottom: size.height - shown.height);
  }
  if (room != EdgeInsets.zero) shown = PhotoFill.place(photo, size, padding: room, fill: true, minShown: 0, keep: keep);
  Rect drawn(NRect box) => Rect.fromLTWH(
      shown.left + box.left * shown.width, shown.top + box.top * shown.height, box.width * shown.width, box.height * shown.height);
  final areas = [for (final a in photo.areas) drawn(a.box)];
  final signs = [for (final box in sign) drawn(box)];

  Rect herAt(double share, bool right) {
    final height = size.height * share, width = height * companion.aspectRatio;
    return Rect.fromLTWH(right ? size.width - width : 0, size.height - height, width, height);
  }

  bool clearOf(List<Rect> rects, double share, bool right) {
    final her = herAt(share, right);
    if (rects.any(her.overlaps)) return false;
    final mark = companion.mark;
    if (mark == null) return true;
    final glyph = mark.size * her.height;
    final x = right ? 1 - mark.x : mark.x;
    final markRect = Rect.fromCenter(center: her.topLeft + Offset(x * her.width, mark.y * her.height), width: glyph * .6, height: glyph);
    return !rects.any(markRect.overlaps);
  }

  // Down to her least size, and a little smaller still where that alone
  // keeps her clear; where nothing does, her least size.
  double fit(bool right) {
    var share = companion.overHeightShare;
    final floor = companion.minHeightShare * .75;
    while (share > floor && !clearOf(areas, share, right)) {
      share -= .02;
    }
    return clearOf(areas, share, right) ? share : math.max(share, companion.minHeightShare);
  }

  var right = false;
  var share = companion.heightShare;
  if (!fullSize) {
    share = fit(false);
    if (!clearOf(areas, share, false)) {
      final other = fit(true);
      if (clearOf(areas, other, true) || (!clearOf(signs, share, false) && clearOf(signs, other, true))) {
        right = true;
        share = other;
      }
    }
  }

  return (room: room, fill: true, height: size.height * share, mirror: right);
}

/// The white question mark beside her head, placed by [SceneMark] in
/// shares of the picture (a scene, or her cut-out picture), with a soft shadow so it reads on bright
/// backgrounds too. It pops in when a scene appears.
class SceneQuestionMark extends StatelessWidget {
  const SceneQuestionMark({super.key, required this.mark});

  final SceneMark mark;

  /// The question-mark glyph is this share of its icon's height.
  static const _glyphShare = .72;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = mark.size * box.maxHeight / _glyphShare;
      // The mark may sit just outside the picture it is placed on.
      return Stack(clipBehavior: Clip.none, children: [
        Positioned(
          key: const ValueKey('scene-mark'),
          left: mark.x * box.maxWidth - size / 2,
          top: mark.y * box.maxHeight - size / 2,
          width: size,
          height: size,
          child: ExcludeSemantics(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 450),
              curve: Curves.easeOutBack,
              builder: (context, t, child) => Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.scale(scale: .6 + .4 * t, child: child),
              ),
              child: Icon(
                Icons.question_mark_rounded,
                size: size,
                color: Colors.white,
                shadows: const [Shadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 1))],
              ),
            ),
          ),
        ),
      ]);
    });
  }
}
