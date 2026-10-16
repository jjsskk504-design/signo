import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../l10n/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../../state/swipe_sound.dart';
import '../../state/tts.dart';
import '../../models/sign_card.dart';
import '../theme.dart';
import '../widgets/card_faces.dart';
import '../widgets/flip_card.dart';
import '../widgets/swipe_deck.dart';
import 'result_view.dart';

const knownColor = AppTheme.known;
const unknownColor = AppTheme.unknown;

/// SCR-03: the swipe study screen. Shows [ResultView] once the queue is empty.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key});

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  final _deck = SwipeDeckController();
  final _focus = FocusNode();

  /// How often a right swipe went back to a card this session; with the
  /// Replay answers it makes the left badge.
  int _back = 0;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _onCommit(bool known) {
    ref.read(swipeSoundProvider).play(known: known);
    if (ref.read(settingsProvider).haptics) HapticFeedback.lightImpact();
  }

  void _onSwiped(bool known, bool flipped) {
    ref.read(sessionProvider.notifier).answer(known: known, flipped: flipped);
  }

  void _onFlip(bool showBack) {
    final card = ref.read(sessionProvider)?.current;
    if (showBack && card != null && ref.read(settingsProvider).autoPlayAudio) {
      ref.read(pronouncerProvider).speak(card.textKo);
    }
  }

  void _undo() {
    final undone = ref.read(sessionProvider.notifier).undo();
    if (undone != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _deck.animateIn(fromKnown: undone.known));
    }
  }

  /// A right swipe: don't move on; bring back the previous card,
  /// sliding in from the side it left on, to look at it once more.
  void _previous() {
    if (!(ref.read(sessionProvider)?.canUndo ?? false)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.t('This is the first card.')), duration: const Duration(seconds: 1)));
      return;
    }
    ref.read(swipeSoundProvider).play(known: false);
    if (ref.read(settingsProvider).haptics) HapticFeedback.lightImpact();
    setState(() => _back++);
    // The deck has already slid the previous card into place.
    ref.read(sessionProvider.notifier).undo();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _deck.swipe(known: true);
      case LogicalKeyboardKey.arrowRight:
        _deck.back();
      case LogicalKeyboardKey.space:
      case LogicalKeyboardKey.enter:
        _deck.flip();
      case LogicalKeyboardKey.keyZ:
        _undo();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session == null) {
      return Scaffold(body: Center(child: Text(context.t('No session in progress'))));
    }
    if (session.isFinished) {
      return ResultView(session: session);
    }

    final answered = session.results.length;
    final total = answered + session.queue.length;
    final known = session.results.where((r) => r.known).length;
    final replay = session.results.length - known + _back;
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final decks = [...?ref.watch(decksProvider).valueOrNull, ref.watch(myDeckProvider)];
    final current = session.current;
    final deck = current == null ? null : decks.where((d) => d.id == current.deckId).firstOrNull;
    final short = MediaQuery.sizeOf(context).height < 700;
    final safe = MediaQuery.paddingOf(context);
    // The photo runs under the top bar and the buttons; the cards keep their
    // own content clear of both.
    final insets = EdgeInsets.only(top: safe.top + _TopBar.height, bottom: safe.bottom + (short ? 92 : 108));

    return Theme(
      data: AppTheme.study(lang),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: ConstrainedBox(
                // On a wide screen, a phone-shaped column in the middle.
                constraints: const BoxConstraints(maxWidth: 480),
                child: Stack(fit: StackFit.expand, children: [
                  SwipeDeck(
                    controller: _deck,
                    itemCount: session.queue.length,
                    topKey: answered,
                    onSwiped: _onSwiped,
                    onCommit: _onCommit,
                    onFlip: _onFlip,
                    onBack: _previous,
                    previousBuilder: session.canUndo
                        ? (context) {
                            final card = session.history.last.result.card;
                            return FlipCard(
                              showBack: false,
                              front: CardFront(card: card, insets: insets),
                              back: CardBack(card: card, insets: insets),
                            );
                          }
                        : null,
                    cardBuilder: (context, i, showBack) {
                      final card = session.queue[i];
                      return FlipCard(
                        showBack: showBack,
                        front: CardFront(card: card, insets: insets),
                        back: CardBack(card: card, insets: insets),
                      );
                    },
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _TopBar(
                      done: answered,
                      total: total,
                      category: deck == null ? '' : localized(deck.title, lang),
                      replay: replay,
                      known: known,
                      onClose: () => Navigator.of(context).pop(),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: safe.bottom + (short ? 10 : 16),
                    child: _AnswerButtons(
                      short: short,
                      side: 16,
                      onReplay: _deck.dontKnow,
                      onFlip: _deck.flip,
                      onKnown: () => _deck.swipe(known: true),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Over the top of the photo: close, a thin progress bar and the count, the
/// sign's category, and two badges at the screen's edges counting this
/// session's Replays (left, like its button: Replay answers and swipes back
/// to the previous card) and Know its (right).
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.done,
    required this.total,
    required this.category,
    required this.replay,
    required this.known,
    required this.onClose,
  });

  /// Height below the status bar.
  static const height = 112.0;

  final int done;
  final int total;
  final String category;
  final int replay;
  final int known;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const shadow = [Shadow(color: Color(0x99000000), blurRadius: 6)];
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: height,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconButton(
              tooltip: context.t('End session'),
              icon: const Icon(Icons.close, color: Colors.white, size: 26, shadows: shadow),
              onPressed: onClose,
            ),
            Expanded(
              child: _PassThrough(
                child: Semantics(
                  container: true,
                  label: context.t('{done} of {total} cards', {'done': done, 'total': total}),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : (done / total).clamp(0.0, 1.0),
                      minHeight: 4,
                      color: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: .28),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            ExcludeSemantics(
              child: Text('$done/$total',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    shadows: shadow,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )),
            ),
            const SizedBox(width: 16),
          ]),
          _PassThrough(
            child: Text(
              category,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(color: Colors.white.withValues(alpha: .85), shadows: shadow),
            ),
          ),
          const SizedBox(height: 10),
          _PassThrough(
            child: Row(children: [
              _CountBadge(
                left: true,
                color: unknownColor,
                icon: Icons.replay,
                count: replay,
                label: context.t('Replay: {n}', {'n': replay}),
              ),
              const Spacer(),
              _CountBadge(
                left: false,
                color: knownColor,
                icon: Icons.check,
                count: known,
                label: context.t('Know it: {n}', {'n': known}),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Shows its child, also to screen readers, but lets touches through to the
/// photo underneath so a swipe can start anywhere.
class _PassThrough extends SingleChildRenderObjectWidget {
  const _PassThrough({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPassThrough();
}

class _RenderPassThrough extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => false;
}

/// A count sticking out from the left or right edge of the screen.
class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.left, required this.color, required this.icon, required this.count, required this.label});

  final bool left;
  final Color color;
  final IconData icon;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(99);
    final number = Text('$count',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ));
    final mark = Icon(icon, size: 17, color: Colors.white);
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(left ? 12 : 14, 6, left ? 14 : 12, 6),
        decoration: BoxDecoration(
          color: color,
          borderRadius: left ? const BorderRadius.horizontal(right: round) : const BorderRadius.horizontal(left: round),
          boxShadow: const [BoxShadow(color: Color(0x4D000000), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: left ? [mark, const SizedBox(width: 4), number] : [number, const SizedBox(width: 4), mark],
        ),
      ),
    );
  }
}

/// FR-SWP-06 / NFR-UX-01: the answers are buttons too: Replay (don't know
/// yet: the card comes back at the end) on the left and O (know it, like a
/// left swipe) on the right, with the flip between. NFR-UX-04: colour plus
/// mark plus text.
class _AnswerButtons extends StatelessWidget {
  const _AnswerButtons({required this.short, required this.side, required this.onReplay, required this.onFlip, required this.onKnown});

  /// A short screen: slightly smaller buttons.
  final bool short;

  /// Left and right margin, the same as the card's.
  final double side;
  final VoidCallback onReplay;
  final VoidCallback onFlip;
  final VoidCallback onKnown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = short ? 58.0 : 66.0;
    // The flip button is a step smaller than the two answers, level with them.
    final flip = size - 16;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: side),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _RoundAnswer(color: unknownColor, size: size, icon: Icons.replay, label: context.t('Replay'), onPressed: onReplay),
          Padding(
            padding: EdgeInsets.only(top: (size - flip) / 2),
            child: SizedBox.square(
              dimension: flip,
              child: IconButton.outlined(
                tooltip: context.t('Flip card'),
                iconSize: 22,
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  foregroundColor: scheme.onSurface,
                  side: BorderSide(color: scheme.outline.withValues(alpha: .7), width: 1.2),
                ),
                icon: const Icon(Icons.flip),
                onPressed: onFlip,
              ),
            ),
          ),
          _RoundAnswer(color: knownColor, size: size, icon: Icons.circle_outlined, label: context.t('Know it'), onPressed: onKnown),
        ],
      ),
    );
  }
}

/// A round answer button with its mark (replay or O) and a small label under it;
/// the label answers too.
class _RoundAnswer extends StatelessWidget {
  const _RoundAnswer({required this.color, required this.size, required this.icon, required this.label, required this.onPressed});

  final Color color;
  final double size;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox.square(
          dimension: size,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              shape: const CircleBorder(),
              padding: EdgeInsets.zero,
              elevation: 3,
              shadowColor: Colors.black54,
            ),
            onPressed: onPressed,
            child: Icon(icon, size: size * .5, weight: 700),
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: onPressed,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.white.withValues(alpha: .85), fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }
}
