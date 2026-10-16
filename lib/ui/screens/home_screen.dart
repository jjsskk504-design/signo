import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../scan/scan_page.dart';
import '../../state/providers.dart';
import '../../models/sign_card.dart';
import '../../models/sign_photo.dart';
import '../../models/sign_scene.dart';
import '../../state/session_controller.dart';
import '../../state/wordbook.dart';
import 'community/community_page.dart';
import '../../domain/study_log.dart';
import 'progress_page.dart';
import 'wordbook_page.dart';
import 'search_page.dart';
import 'session_screen.dart';
import '../widgets/photo_fill.dart';
import '../widgets/signboard.dart';
import '../widgets/sign_collection.dart';
import 'settings_sheet.dart';

/// SCR-02: today's study, streak and deck list (FR-PRG-01, FR-DECK-03).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decks = ref.watch(decksProvider);
    // The sign collection's near-black page in dark mode.
    final page = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0B0E0C) : null;
    return Scaffold(
      backgroundColor: page,
      appBar: AppBar(
        backgroundColor: page,
        title: const Text('SignSwipe', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: context.t('Search signs'),
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchPage())),
          ),
          IconButton(
            tooltip: context.t('Settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showSettingsSheet(context),
          ),
        ],
      ),
      body: decks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('${context.t('Could not load signs.')}\n$e', textAlign: TextAlign.center)),
        data: (decks) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const _TodayCard(),
                const SizedBox(height: 16),
                const MissionCard(),
                const SizedBox(height: 10),
                const _MoreRow(),
                const SizedBox(height: 32),
                SignCollection(decks: decks),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The word book and the community, side by side under today's study.
class _MoreRow extends ConsumerWidget {
  const _MoreRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(wordbookProvider.select((l) => l.length));
    return Row(children: [
      Expanded(
        child: OutlinedButton.icon(
          key: const ValueKey('open-wordbook'),
          icon: const Icon(Icons.star_outline_rounded),
          label: FittedBox(child: Text(context.t('My word book · {n}', {'n': saved}))),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WordbookPage())),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: OutlinedButton.icon(
          key: const ValueKey('open-community'),
          icon: const Icon(Icons.groups_outlined),
          label: FittedBox(child: Text(context.t('Community'))),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CommunityPage())),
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

/// Today's study (C-25) as one rounded card: on top the sign to read next,
/// as a scene of someone looking at it when there is one
/// (assets/content/scenes.json), else as the sign's own photo; then the
/// count, review/new split, mission progress and bar. The actions follow.
class _TodayCard extends ConsumerWidget {
  const _TodayCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(homeStatsProvider);
    // The same unique-sign count as the daily mission, so the two agree.
    final mission = ref.watch(missionStatsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasWork = stats.dueCount > 0 || stats.newRemainingToday > 0;
    final session = ref.read(sessionProvider.notifier);
    final next = ref.watch(nextCardProvider);
    final todo = stats.dueCount + stats.newRemainingToday;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: .7)),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .07), blurRadius: 20, offset: const Offset(0, 6))],
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // A fixed 4:3 frame, so the card keeps its size as the sign
              // changes; the picture is shown whole inside it.
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Stack(fit: StackFit.expand, children: [
                    ColoredBox(color: scheme.surfaceContainerHigh),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      // Both pictures fill the frame while they cross-fade
                      // (the default layout lets a photo shrink to its pixels).
                      layoutBuilder: (current, previous) =>
                          Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
                      child: _NextSignPicture(key: ValueKey(next?.id), card: next),
                    ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Semantics(
                        label: context.t('{n} day streak', {'n': stats.streak}),
                        excludeSemantics: true,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: ShapeDecoration(color: Colors.black.withValues(alpha: .45), shape: const StadiumBorder()),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.local_fire_department,
                                size: 16, color: stats.studiedToday ? const Color(0xFFFF6A3D) : Colors.white70),
                            const SizedBox(width: 4),
                            Text('${stats.streak}',
                                style: theme.textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    hasWork ? context.tn(todo, '{n} sign to read today', '{n} signs to read today') : context.t("Today's study is done!"),
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Text(
                        hasWork
                            ? context.t('{due} to review · {fresh} new', {'due': stats.dueCount, 'fresh': stats.newRemainingToday})
                            : context.t('Come back tomorrow, or learn a few more.'),
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text('${mission.today.clamp(0, StudyLog.missionGoal)}/${StudyLog.missionGoal}',
                        style: theme.textTheme.titleMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: (mission.today / StudyLog.missionGoal).clamp(0.0, 1.0),
                      minHeight: 8,
                      color: scheme.primary,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        if (hasWork)
          FilledButton.icon(
            icon: const Icon(Icons.swipe),
            label: Text(context.t('Start swiping')),
            onPressed: () => openSession(context, session.start, emptyMessage: context.t('Nothing to study right now.')),
          )
        else
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: Text(context.t('Learn more signs')),
            onPressed: () => openSession(
              context,
              session.startExtra,
              emptyMessage: context.t("You've seen every sign. Come back for your next review!"),
            ),
          ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(context.t('Scan a sign')),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanPage())),
        ),
      ],
    );
  }
}

/// The picture of the sign to read next: its scene when there is one, else
/// the sign's own photo, whole and with a blur of it around, and the same
/// woman cut out in front of it. Nothing to study: just the frame.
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
      if (companion == null) return photo != null ? PhotoFill(photo: photo, fill: true) : Signboard(card: card);
      return LayoutBuilder(builder: (context, box) {
        final (:room, :fill, :height) = companionLayout(companion, photo, box.biggest);
        final mark = companion.mark;
        return Stack(fit: StackFit.expand, children: [
          if (photo != null)
            PhotoFill(photo: photo, padding: room, fill: fill)
          else
            Padding(padding: room, child: Signboard(card: card)),
          // She stands at the bottom-left corner, looking up at the sign.
          Positioned(
            key: const ValueKey('scene-companion'),
            left: 0,
            bottom: 0,
            height: height,
            width: height * companion.aspectRatio,
            child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
              ExcludeSemantics(
                child: Image.asset(
                  companion.asset,
                  fit: BoxFit.fill,
                  errorBuilder: (context, error, stack) => const SizedBox.shrink(),
                ),
              ),
              if (mark != null) SceneQuestionMark(mark: mark),
            ]),
          ),
        ]);
      });
    }
    final mark = scene.mark;
    // The picture at its own shape, so the mark lands on the same spot of it
    // at any card size.
    return Center(
      child: AspectRatio(
        aspectRatio: scene.aspectRatio,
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
    );
  }
}

/// How the woman and a card's own sign photo share a card of [size]. The
/// photo is cropped to fill the card as far as it can with its text in view
/// ([fill]); where it still leaves room, a narrower photo moves right
/// ([room]) and a wider one goes to the top. She stands at the bottom-left
/// corner: full size beside a photo with room enough for her, else smaller
/// in front of it, shrinking to keep herself and her question mark clear of
/// its readable areas when she can. [height] is hers.
({EdgeInsets room, bool fill, double height}) companionLayout(SceneCompanion companion, SignPhoto? photo, Size size) {
  final beside = EdgeInsets.only(left: size.width * companion.photoLeft);
  if (photo == null) return (room: beside, fill: false, height: size.height * companion.heightShare);
  var room = EdgeInsets.zero;
  var shown = PhotoFill.place(photo, size, fill: true);
  if (shown.width < size.width - 1) {
    final free = size.width - shown.width;
    if (free >= beside.left) return (room: beside, fill: true, height: size.height * companion.heightShare);
    room = EdgeInsets.only(left: free);
  } else if (shown.height < size.height - 1) {
    room = EdgeInsets.only(bottom: size.height - shown.height);
  }
  shown = PhotoFill.place(photo, size, padding: room, fill: true);
  final areas = [
    for (final a in photo.areas)
      Rect.fromLTWH(shown.left + a.box.left * shown.width, shown.top + a.box.top * shown.height, a.box.width * shown.width,
          a.box.height * shown.height),
  ];
  bool clear(double share) {
    final height = size.height * share;
    final her = Rect.fromLTWH(0, size.height - height, height * companion.aspectRatio, height);
    final mark = companion.mark;
    final glyph = mark == null ? 0.0 : mark.size * height;
    final markRect = mark == null
        ? Rect.zero
        : Rect.fromCenter(center: her.topLeft + Offset(mark.x * her.width, mark.y * her.height), width: glyph * .6, height: glyph);
    return !areas.any((a) => a.overlaps(her) || (mark != null && a.overlaps(markRect)));
  }

  var share = companion.overHeightShare;
  while (share > companion.minHeightShare && !clear(share)) {
    share -= .02;
  }
  return (room: room, fill: true, height: size.height * math.max(share, companion.minHeightShare));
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
