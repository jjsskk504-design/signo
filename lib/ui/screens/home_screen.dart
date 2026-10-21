import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../l10n/keep_words.dart';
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
import 'home_stats.dart';
import 'search_page.dart';
import 'session_screen.dart';
import 'tabs.dart';
import 'wordbook_page.dart';
import '../widgets/brand.dart';
import '../widgets/card_faces.dart' show signAreas, signFocus;
import '../widgets/photo_fill.dart';
import '../widgets/signboard.dart';

/// SCR-02: the app's tabs: home, study, camera, word book and profile. The
/// camera opens over them, full screen.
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
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _tab < _camera ? _tab : _tab - 1,
        children: [
          _HomeTab(onProfile: () => _go(4), onStudy: () => _go(1)),
          const StudyTab(),
          const WordbookPage(),
          const ProfileTab(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.brightness == Brightness.dark ? const Color(0xFF0D110E) : scheme.surfaceContainerLowest,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: scheme.onSurface.withValues(alpha: .1))),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 20, offset: Offset(0, -4))],
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: Colors.transparent,
            indicatorColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            height: 68,
            iconTheme: WidgetStateProperty.resolveWith(
              (s) => IconThemeData(color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant),
            ),
            labelTextStyle: WidgetStateProperty.resolveWith(
              (s) => Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
                  ),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _go,
            destinations: [
              NavigationDestination(
                  key: const ValueKey('tab-home'),
                  icon: const Icon(Icons.home_outlined),
                  selectedIcon: const Icon(Icons.home_rounded),
                  label: context.t('Home')),
              NavigationDestination(
                  key: const ValueKey('tab-study'),
                  icon: const Icon(Icons.style_outlined),
                  selectedIcon: const Icon(Icons.style_rounded),
                  label: context.t('Study')),
              NavigationDestination(
                  key: const ValueKey('tab-camera'), icon: const Icon(Icons.photo_camera_outlined), label: context.t('Camera')),
              NavigationDestination(
                  key: const ValueKey('tab-wordbook'),
                  icon: const Icon(Icons.menu_book_outlined),
                  selectedIcon: const Icon(Icons.menu_book_rounded),
                  label: context.t('Word book')),
              NavigationDestination(
                  key: const ValueKey('tab-profile'),
                  icon: const Icon(Icons.person_outline_rounded),
                  selectedIcon: const Icon(Icons.person_rounded),
                  label: context.t('Profile')),
            ],
          ),
        ),
      ),
    );
  }
}

/// The home tab (FR-PRG-01): the app's name, today's sign with the woman
/// looking at it, today's goal, streak, level and signs collected, the
/// camera and swipe study as two big actions, and categories to study next.
class _HomeTab extends ConsumerWidget {
  const _HomeTab({required this.onProfile, required this.onStudy});

  final VoidCallback onProfile;

  /// Opens the study tab ("see all" categories).
  final VoidCallback onStudy;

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
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  children: [
                    const _Header(),
                    const SizedBox(height: 16),
                    const _TodayCard(),
                    const SizedBox(height: 12),
                    const HomeFigures(),
                    const SizedBox(height: 12),
                    const _HomeActions(),
                    const SizedBox(height: 22),
                    RecommendedCategories(decks: decks, onSeeAll: onStudy),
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

/// The app's mark and name with its line, and search. (The profile is in
/// the bottom tabs.)
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -.8, height: 1.1);
    return Row(children: [
      const BrandLogo(key: ValueKey('brand-logo'), size: 56),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(
            TextSpan(style: name, children: [
              const TextSpan(text: 'Sign'),
              TextSpan(text: 'o', style: TextStyle(color: scheme.primary)),
            ]),
            semanticsLabel: 'Signo',
          ),
          const SizedBox(height: 2),
          Text(context.t('Read the signs of the world'), style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        ]),
      ),
      SizedBox.square(
        dimension: 54,
        child: IconButton(
          tooltip: context.t('Search signs'),
          style: IconButton.styleFrom(
            backgroundColor: scheme.onSurface.withValues(alpha: .06),
            side: BorderSide(color: scheme.onSurface.withValues(alpha: .16)),
          ),
          icon: const Icon(Icons.search_rounded, size: 26),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchPage())),
        ),
      ),
    ]);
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

/// Starts today's study, or a few more signs once it is done.
void _startStudy(BuildContext context, WidgetRef ref) {
  final stats = ref.read(homeStatsProvider);
  final session = ref.read(sessionProvider.notifier);
  if (stats.dueCount > 0 || stats.newRemainingToday > 0) {
    openSession(context, session.start, emptyMessage: context.t('Nothing to study right now.'));
  } else {
    openSession(context, session.startExtra, emptyMessage: context.t("You've seen every sign. Come back for your next review!"));
  }
}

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
        border: Border.all(color: Colors.white.withValues(alpha: .12)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: AspectRatio(
          key: const ValueKey('today-frame'),
          // A fixed frame, so the card keeps its size as the sign changes.
          aspectRatio: 1.04,
          child: LayoutBuilder(builder: (context, box) {
            final geometry = todayGeometry(ref, next, box.biggest);
            final startLabel = hasWork ? context.t('Start swiping') : context.t('Learn more signs');
            return Stack(fit: StackFit.expand, children: [
              ColoredBox(color: scheme.surfaceContainerHigh),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                // Both pictures fill the frame while they cross-fade (the default
                // layout lets a photo shrink to its pixels).
                layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
                child: _NextSignPicture(key: ValueKey(next?.id), card: next, geometry: geometry),
              ),
              // A soft black shade under the words at the bottom.
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [.5, .78, 1],
                      colors: [Color(0x00000000), Color(0x8C000000), Color(0xE6000000)],
                    ),
                  ),
                ),
              ),
              // The words at the bottom right, clear of her (she stands at the
              // bottom left) and of the arrow.
              Positioned(
                key: const ValueKey('today-words'),
                left: geometry.wordsLeft,
                right: _TodayArrow.room,
                bottom: 18,
                child: _TodayWords(hasWork: hasWork, todo: todo),
              ),
              // The whole picture is the button: a tap starts today's study.
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: startLabel,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(key: const ValueKey('today-start'), onTap: () => _startStudy(context, ref)),
                  ),
                ),
              ),
              // The arrow does the same, over the picture.
              Positioned(
                right: 14,
                bottom: 16,
                child: _TodayArrow(label: startLabel, onPressed: () => _startStudy(context, ref)),
              ),
              Positioned(
                top: 14,
                left: 14,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
                  decoration: ShapeDecoration(
                      color: scheme.brightness == Brightness.dark ? AppTheme.lime : scheme.primary, shape: const StadiumBorder()),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.track_changes_rounded, size: 16, color: scheme.onPrimary),
                    const SizedBox(width: 5),
                    Text(context.t("Today's sign"),
                        style: theme.textTheme.labelMedium?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
              if (next != null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: PopupMenuButton<void>(
                    icon: const Icon(Icons.more_vert_rounded,
                        color: Colors.white, shadows: [Shadow(color: Color(0x99000000), blurRadius: 6)]),
                    itemBuilder: (_) => [
                      PopupMenuItem<void>(
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CardDetailPage(cardId: next.id))),
                        child: Text(context.t('See this sign')),
                      ),
                    ],
                  ),
                ),
            ]);
          }),
        ),
      ),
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

/// How today's card lays out its picture in a card of a given size: the
/// scene (at its own shape across the top) or the sign's own photo with her
/// in front, where the sign is (for the scan corners) and where the words
/// may start so they keep clear of her.
class TodayGeometry {
  const TodayGeometry({this.scene, this.sceneRect, this.photo, this.keep, this.companion, this.layout, this.sign, this.wordsLeft = 18});

  final SignScene? scene;
  final Rect? sceneRect;
  final SignPhoto? photo;
  final List<List<NRect>>? keep;
  final SceneCompanion? companion;
  final CompanionLayout? layout;

  /// The sign in the card, for the scan corners; null when unknown.
  final Rect? sign;

  /// Where the words at the bottom start: right of her, or the card's own
  /// margin where nothing of her is beside them.
  final double wordsLeft;

  /// The words' height that the card keeps free below a scene.
  static const wordsRoom = 92.0;
}

/// [card]'s picture laid out in a card of [size] (see [TodayGeometry]).
TodayGeometry todayGeometry(WidgetRef ref, SignCard? card, Size size) {
  if (card == null) return const TodayGeometry();
  const margin = 18.0, gap = 12.0;
  Rect box(Rect frame, List<double> b) =>
      Rect.fromLTWH(frame.left + b[0] * frame.width, frame.top + b[1] * frame.height, b[2] * frame.width, b[3] * frame.height);

  final scene = ref.watch(scenesProvider).valueOrNull?[card.id];
  if (scene != null) {
    // The scene at its own shape across the card, at the top: with room
    // below it the words go there, else beside her.
    final width = math.min(size.width, size.height * scene.aspectRatio);
    final rect = Rect.fromLTWH((size.width - width) / 2, 0, width, width / scene.aspectRatio);
    final below = rect.bottom <= size.height - TodayGeometry.wordsRoom;
    final right = scene.figureRight;
    return TodayGeometry(
      scene: scene,
      sceneRect: rect,
      sign: scene.sign == null ? null : box(rect, scene.sign!),
      wordsLeft: below || right == null ? margin : math.max(margin, rect.left + right * rect.width + gap),
    );
  }

  final photo = card.photo == null ? null : ref.watch(photoProvider(card.photo!));
  final companion = ref.watch(companionProvider).valueOrNull;
  final keep = photo == null ? null : signFocus(card, photo);
  if (companion == null) {
    Rect? sign;
    if (photo != null) {
      final shown = PhotoFill.place(photo, size, fill: true, minShown: 0, keep: keep);
      final boxes = [
        for (final b in signAreas(card, photo)) box(shown, [b.left, b.top, b.width, b.height])
      ];
      sign = boxes.isEmpty ? null : boxes.reduce((a, b) => a.expandToInclude(b));
    }
    return TodayGeometry(photo: photo, keep: keep, sign: sign);
  }
  // She keeps to the bottom-left corner here, the words beside her.
  final layout =
      companionLayout(companion, photo, size, keep: keep, sign: photo == null ? const [] : signAreas(card, photo), mirror: false);
  return TodayGeometry(
    photo: photo,
    keep: keep,
    companion: companion,
    layout: layout,
    sign: layout.sign,
    wordsLeft: math.max(margin, layout.height * companion.aspectRatio + gap),
  );
}

/// The picture of the sign to read next, as [geometry] lays it out: its
/// scene, or the sign's own photo filling the frame with the same woman cut
/// out in front of it; lime scan corners round the sign. Nothing to study:
/// just the frame.
class _NextSignPicture extends StatelessWidget {
  const _NextSignPicture({super.key, required this.card, required this.geometry});

  final SignCard? card;
  final TodayGeometry geometry;

  @override
  Widget build(BuildContext context) {
    final card = this.card;
    if (card == null) return const SizedBox.expand();
    final g = geometry;
    final corners =
        g.sign == null ? null : Positioned.fromRect(rect: g.sign!.inflate(10), child: const ScanCorners(key: ValueKey('today-scan-frame')));
    final scene = g.scene;
    if (scene != null) {
      return Stack(fit: StackFit.expand, children: [
        Positioned.fromRect(
          rect: g.sceneRect!,
          child: Image.asset(
            scene.asset,
            fit: BoxFit.fill,
            semanticLabel: context.t('Someone looking at the sign {text}', {'text': card.textKo}),
            // A scene that fails to load falls back to the sign itself.
            errorBuilder: (context, error, stack) => Signboard(card: card),
          ),
        ),
        if (corners != null) corners,
      ]);
    }
    final photo = g.photo;
    final companion = g.companion;
    final layout = g.layout;
    if (companion == null || layout == null) {
      return Stack(fit: StackFit.expand, children: [
        if (photo != null) PhotoFill(photo: photo, fill: true, minShown: 0, keep: g.keep) else Signboard(card: card),
        if (corners != null) corners,
      ]);
    }
    return Stack(fit: StackFit.expand, children: [
      if (photo != null)
        PhotoFill(photo: photo, padding: layout.room, fill: layout.fill, minShown: 0, keep: g.keep)
      else
        Padding(padding: layout.room, child: Signboard(card: card)),
      if (corners != null) corners,
      // She stands at the bottom-left corner looking up at the sign.
      Positioned(
        key: const ValueKey('scene-companion'),
        left: 0,
        bottom: 0,
        height: layout.height,
        width: layout.height * companion.aspectRatio,
        child: ExcludeSemantics(
          child: Image.asset(companion.asset, fit: BoxFit.fill, errorBuilder: (context, error, stack) => const SizedBox.shrink()),
        ),
      ),
    ]);
  }
}

/// Lime scan corners round a sign, with a soft glow, as the camera frames
/// a sign it reads.
class ScanCorners extends StatelessWidget {
  const ScanCorners({super.key});

  static const lime = Color(0xFFB9F64A);

  @override
  Widget build(BuildContext context) => const IgnorePointer(child: CustomPaint(painter: _CornersPainter()));
}

class _CornersPainter extends CustomPainter {
  const _CornersPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final arm = math.min(30.0, size.shortestSide * .3), r = math.min(10.0, arm * .4);
    final path = Path();
    void corner(Offset at, double dx, double dy) {
      path
        ..moveTo(at.dx, at.dy + dy * arm)
        ..lineTo(at.dx, at.dy + dy * r)
        ..quadraticBezierTo(at.dx, at.dy, at.dx + dx * r, at.dy)
        ..lineTo(at.dx + dx * arm, at.dy);
    }

    corner(Offset.zero, 1, 1);
    corner(Offset(size.width, 0), -1, 1);
    corner(Offset(0, size.height), 1, -1);
    corner(Offset(size.width, size.height), -1, -1);
    Paint stroke(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      path,
      stroke(7)
        ..color = ScanCorners.lime.withValues(alpha: .55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(path, stroke(4)..color = ScanCorners.lime);
  }

  @override
  bool shouldRepaint(_CornersPainter old) => false;
}

/// The day's words on today's card: how many signs to read, or that today's
/// study is done with "done" in lime, and a line under it. Smaller on a
/// narrow card, so they fit beside her.
class _TodayWords extends StatelessWidget {
  const _TodayWords({required this.hasWork, required this.todo});

  final bool hasWork;
  final int todo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final scale = w >= 220 ? 1.0 : (w >= 160 ? .86 : .74);
      final title =
          theme.textTheme.headlineSmall!.copyWith(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 25 * scale, height: 1.2);
      final line = theme.textTheme.bodyMedium!.copyWith(color: Colors.white.withValues(alpha: .84), fontSize: 13 * math.max(scale, .86), letterSpacing: -.2);
      // Japanese and Chinese run the words together; the others take a space.
      final joined = const {'ja', 'zh'}.contains(context.lang.split('-').first);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (hasWork)
          Text(keepWords(context.tn(todo, '{n} sign to read today', '{n} signs to read today')), style: title, maxLines: 2)
        else
          Text.rich(
            TextSpan(style: title, children: [
              TextSpan(text: keepWords(context.t("Today's study is"))),
              TextSpan(text: '${joined ? '' : ' '}${keepWords(context.t('done!'))}', style: const TextStyle(color: ScanCorners.lime)),
              WidgetSpan(alignment: PlaceholderAlignment.top, child: _Sparkle(size: title.fontSize! * .8)),
            ]),
            semanticsLabel: context.t("Today's study is done!"),
            maxLines: 2,
          ),
        const SizedBox(height: 6),
        Text(
          hasWork
              ? keepWords(context.t('Read the signs around you and learn what they mean!'))
              : keepWords(context.t('Come back tomorrow, or learn a few more.')),
          style: line,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
      ]);
    });
  }
}

/// Three short lime strokes beside "done!".
class _Sparkle extends StatelessWidget {
  const _Sparkle({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: Size.square(size), painter: const _SparklePainter()));
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final paint = Paint()
      ..color = ScanCorners.lime
      ..strokeWidth = s * .12
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(s * .15, s * .1), Offset(s * .3, s * .45), paint);
    canvas.drawLine(Offset(s * .5, s * .2), Offset(s * .7, s * .5), paint);
    canvas.drawLine(Offset(s * .55, s * .72), Offset(s * .95, s * .6), paint);
  }

  @override
  bool shouldRepaint(_SparklePainter old) => false;
}

/// The round arrow at today's card's bottom right: see-through black, a
/// thin light edge, a white arrow.
class _TodayArrow extends StatelessWidget {
  const _TodayArrow({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  /// The room the words leave for it on the right.
  static const room = 78.0;

  @override
  Widget build(BuildContext context) => Material(
        key: const ValueKey('today-arrow'),
        color: Colors.black.withValues(alpha: .38),
        shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: .55), width: 1.2)),
        child: IconButton(
          tooltip: label,
          iconSize: 26,
          padding: const EdgeInsets.all(12),
          icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white),
          onPressed: onPressed,
        ),
      );
}

/// How the woman and a card's own sign photo share a card of [size]. The photo is cropped to fill the card as far as it can with the
/// text in [keep] in view ([fill]; see [PhotoFill.keep]); where it still
/// leaves room, a narrower photo moves right ([room]) and a wider one goes to
/// the top. She stands full size beside a photo with room enough for her,
/// else smaller in front of it, shrinking to keep herself and her question
/// mark clear of its readable areas when she can; at the bottom-left corner,
/// or the bottom-right one facing left ([mirror]) where that hides none of
/// its text, or none of the sign's own ([sign]). [height] is hers.
/// How [companionLayout] places her and the photo; [sign] is where the
/// card's own sign is drawn (null without a photo).
typedef CompanionLayout = ({EdgeInsets room, bool fill, double height, bool mirror, Rect? sign});

CompanionLayout companionLayout(
  SceneCompanion companion,
  SignPhoto? photo,
  Size size, {
  List<List<NRect>>? keep,
  List<NRect> sign = const [],
  bool? mirror,
}) {
  final beside = EdgeInsets.only(left: size.width * companion.photoLeft);
  if (photo == null) {
    return (room: beside, fill: false, height: size.height * companion.heightShare, mirror: false, sign: null);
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
    // [mirror] false keeps her at the bottom-left corner come what may.
    if (mirror != false && !clearOf(areas, share, false)) {
      final other = fit(true);
      if (clearOf(areas, other, true) || (!clearOf(signs, share, false) && clearOf(signs, other, true))) {
        right = true;
        share = other;
      }
    }
  }

  final signRect = signs.isEmpty ? null : signs.reduce((a, b) => a.expandToInclude(b));
  return (room: room, fill: true, height: size.height * share, mirror: right, sign: signRect);
}
