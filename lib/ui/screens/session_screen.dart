import 'dart:async';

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
import '../widgets/sign_collection.dart' show categoryLook;
import '../widgets/card_faces.dart';
import '../widgets/flip_card.dart';
import '../widgets/swipe_deck.dart';
import '../widgets/word_widgets.dart';
import 'result_view.dart';


/// SCR-03: the swipe study screen. Shows [ResultView] once the queue is empty.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key});

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  final _deck = SwipeDeckController();
  final _focus = FocusNode();

  /// The study clock stops while the app is in the background.
  late final AppLifecycleListener _life;

  /// Redraws the time once a second.
  Timer? _tick;

  /// The goal time's notice was shown for this session.
  SessionState? _noticed;

  /// "이전 사진 보기": how many answered cards back the screen shows (0: the
  /// card to answer). Looking back only shows: no answer is taken back or
  /// given again, so the cards done stay as they are.
  int _peek = 0;

  /// The card looked back at shows its answer side.
  bool _peekFlipped = false;

  /// One card further back, while there is one.
  void _peekBack() {
    final s = ref.read(sessionProvider);
    if (s == null || _peek >= s.history.length) return;
    final card = s.history[s.history.length - 1 - _peek].result.card;
    ref.read(sessionProvider.notifier).lookedAgain(card.id);
    setState(() {
      _peek++;
      _peekFlipped = false;
    });
  }

  /// One card forward again: back to the card to answer at the end.
  void _peekForward() => setState(() {
        _peek = (_peek - 1).clamp(0, _peek);
        _peekFlipped = false;
      });

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onStateChange: (s) {
      final session = ref.read(sessionProvider.notifier);
      if (s == AppLifecycleState.resumed) {
        session.resume();
      } else if (s == AppLifecycleState.hidden || s == AppLifecycleState.paused) {
        session.pause();
      }
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _life.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTick() {
    final s = ref.read(sessionProvider);
    if (!mounted || s == null || s.isFinished || s.runningSince == null) return;
    setState(() {});
    final started = _noticed?.startedAt;
    if (s.reachedGoal(ref.read(clockProvider)()) && started != s.startedAt) {
      _noticed = s;
      _goalReached(s.goal!);
    }
  }

  /// The goal time is up: say so, and let the learner go on (without the
  /// countdown) or end here. Nothing is ended for them, no answer is given
  /// for them; every answer so far is kept either way.
  Future<void> _goalReached(Duration goal) async {
    if (ref.read(settingsProvider).haptics) HapticFeedback.mediumImpact();
    final stop = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        key: const ValueKey('goal-reached'),
        icon: const Icon(Icons.timer_rounded, color: AppTheme.lime),
        title: Text(context.t('Goal time reached!')),
        content: Text(context.t('You studied for your goal of {m} min. Keep going, or end here and see how it went.', {'m': goal.inMinutes})),
        actions: [
          TextButton(
            key: const ValueKey('goal-end'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.t('End studying')),
          ),
          FilledButton(
            key: const ValueKey('goal-keep-going'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.t('Keep studying without the timer')),
          ),
        ],
      ),
    );
    if (!mounted) return;
    final session = ref.read(sessionProvider.notifier);
    stop == true ? session.stop() : session.hideTimer();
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

  /// "다시 보기" (the button, a right swipe or →): don't move on; bring back
  /// the card seen just before, sliding in from the side it left on, to look
  /// at it once more. The deck animates; [SessionController.goBack] keeps
  /// the order and the count.
  void _previous() {
    if (!(ref.read(sessionProvider)?.canUndo ?? false)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(context.t('This is the first card.')),
          duration: const Duration(seconds: 1),
          // Above the answer panel, so the buttons stay in sight and in reach.
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(16, 0, 16, _AnswerPanel.heightFor(MediaQuery.sizeOf(context).height < 700) + 24),
        ));
      return;
    }
    ref.read(swipeSoundProvider).play(known: false);
    if (ref.read(settingsProvider).haptics) HapticFeedback.lightImpact();
    // The deck has already slid the previous card into place.
    ref.read(sessionProvider.notifier).goBack();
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
    final now = ref.watch(clockProvider)();

    final answered = session.results.length;
    final total = answered + session.queue.length;
    // A card looked back at, if any (never further back than there are).
    final peek = _peek.clamp(0, session.history.length);
    final peeked = peek == 0 ? null : session.history[session.history.length - peek].result.card;
    // The countdown, while there is a goal time and the learner has not
    // chosen to go on without it.
    final remaining = session.timerHidden ? null : session.remaining(now);
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final decks = [...?ref.watch(decksProvider).valueOrNull, ref.watch(myDeckProvider)];
    // The card on screen: the one looked back at, else the one to answer.
    final current = peeked ?? session.current;
    final deck = current == null ? null : decks.where((d) => d.id == current.deckId).firstOrNull;
    final short = MediaQuery.sizeOf(context).height < 700;
    final safe = MediaQuery.paddingOf(context);
    // The photo runs under the top bar and the answer panel; the cards keep
    // their own content clear of both.
    final insets = EdgeInsets.only(top: safe.top + _TopBar.heightFor(timer: remaining != null), bottom: safe.bottom + _AnswerPanel.heightFor(short) + 18);

    return Theme(
      // Notes (the word book star's, say) float above the answer panel, so
      // the buttons stay in sight and in reach.
      data: AppTheme.study(lang).copyWith(
        snackBarTheme: AppTheme.study(lang).snackBarTheme.copyWith(
              behavior: SnackBarBehavior.floating,
              insetPadding: EdgeInsets.fromLTRB(16, 0, 16, safe.bottom + _AnswerPanel.heightFor(short) + 24),
            ),
      ),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        // Leaving keeps what was studied: the session goes to the records.
        child: PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) ref.read(sessionProvider.notifier).leave();
          },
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
                  // The card looked back at, over the one to answer: its own
                  // photo, answer, category and photo analysis. A swipe left
                  // goes forward, right further back; nothing is answered.
                  if (peeked != null)
                    Positioned.fill(
                      child: GestureDetector(
                        key: const ValueKey('peek-card'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _peekFlipped = !_peekFlipped),
                        onHorizontalDragEnd: (d) => (d.primaryVelocity ?? 0) < 0 ? _peekForward() : _peekBack(),
                        child: ColoredBox(
                          color: Colors.black,
                          child: FlipCard(
                            key: ValueKey('peek-${peeked.id}'),
                            showBack: _peekFlipped,
                            front: CardFront(card: peeked, insets: insets),
                            back: CardBack(card: peeked, insets: insets),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _TopBar(
                      // Where the screen is (back with a look back); the bar
                      // keeps the cards done.
                      position: (answered + 1 - peek).clamp(1, total),
                      total: total,
                      done: answered,
                      category: deck == null ? '' : localized(deck.title, lang),
                      categoryIcon: categoryLook[deck?.id]?.$1 ?? Icons.photo_camera_rounded,
                      remaining: remaining,
                      onClose: () => Navigator.of(context).pop(),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: safe.bottom + 12,
                    child: _AnswerPanel(
                      short: short,
                      card: current,
                      // Looking back: forward again instead of answering.
                      onFlip: peeked != null ? () => setState(() => _peekFlipped = !_peekFlipped) : _deck.flip,
                      onKnown: peeked != null ? _peekForward : () => _deck.swipe(known: true),
                      onPrevious: peek < session.history.length ? _peekBack : null,
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// "02:05" or "1:02:05".
String clockText(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// Over the top of the photo, in one slim row: close at the left, the
/// sign's category as a small badge, and the progress ("3 / 10" over a lime
/// bar) at the right. With a goal time, the time left counts down in a chip
/// under it; without one, there is no clock at all.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.position,
    required this.total,
    required this.done,
    required this.category,
    required this.categoryIcon,
    required this.onClose,
    this.remaining,
  });

  /// Height below the status bar, with or without the countdown.
  static double heightFor({required bool timer}) => timer ? 104 : 66;

  /// The card being looked at, counting from 1, of [total].
  final int position;
  final int total;

  /// Cards answered: how far the bar is filled.
  final int done;
  final String category;
  final IconData categoryIcon;

  /// Goal time left; null shows no clock.
  final Duration? remaining;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final left = remaining;
    final glass = ShapeDecoration(
      color: Colors.black.withValues(alpha: .55),
      shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: .16))),
    );
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: heightFor(timer: left != null),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 0),
            child: Row(children: [
              IconButton(
                tooltip: context.t('End session'),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(48),
                  backgroundColor: Colors.black.withValues(alpha: .55),
                  side: BorderSide(color: Colors.white.withValues(alpha: .16)),
                ),
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
                onPressed: onClose,
              ),
              const SizedBox(width: 10),
              // The category, small, in the middle of what is left.
              Expanded(
                child: _PassThrough(
                  child: Center(
                    child: Container(
                      key: const ValueKey('session-category'),
                      padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
                      decoration: glass,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(categoryIcon, size: 16, color: AppTheme.lime),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _PassThrough(
                child: Semantics(
                  key: const ValueKey('session-progress'),
                  container: true,
                  label: context.t('Card {n} of {total}', {'n': position, 'total': total}),
                  excludeSemantics: true,
                  child: SizedBox(
                    width: 84,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          '$position / $total',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            shadows: const [Shadow(color: Color(0x99000000), blurRadius: 6)],
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: total == 0 ? 0 : (done / total).clamp(0.0, 1.0),
                          minHeight: 6,
                          color: AppTheme.lime,
                          backgroundColor: Colors.white.withValues(alpha: .25),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
          if (left != null) ...[
            const SizedBox(height: 8),
            _PassThrough(child: Center(child: _Countdown(left: left))),
          ],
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

/// The goal time left, "09:59", on dark glass; lime once it is up.
class _Countdown extends StatelessWidget {
  const _Countdown({required this.left});

  final Duration left;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final up = left == Duration.zero;
    return Semantics(
      key: const ValueKey('study-clock'),
      container: true,
      label: context.t('Time left {left}', {'left': clockText(left)}),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 5, 14, 5),
        decoration: ShapeDecoration(
          color: up ? AppTheme.lime.withValues(alpha: .18) : Colors.black.withValues(alpha: .55),
          shape: StadiumBorder(side: BorderSide(color: up ? AppTheme.lime : Colors.white.withValues(alpha: .16))),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.timer_outlined, size: 17, color: AppTheme.lime),
          const SizedBox(width: 6),
          Text(context.t('Time left'),
              style: theme.textTheme.labelMedium?.copyWith(color: Colors.white.withValues(alpha: .8), fontWeight: FontWeight.w600)),
          const SizedBox(width: 6),
          Text(
            clockText(left),
            key: const ValueKey('study-clock-time'),
            style: theme.textTheme.titleSmall?.copyWith(
              color: up ? AppTheme.lime : Colors.white,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ]),
      ),
    );
  }
}

/// FR-SWP-06 / NFR-UX-01: the answers as buttons, in a dark panel asking
/// whether the sign was remembered. The two that matter, side by side and
/// the same size: 이전 사진 보기 (the sign just studied, to look at again)
/// and 아는 간판 in lime (on to the next sign, like a left swipe). Smaller,
/// by the question: the star that keeps the sign in my word book, and the
/// answer (the flip). NFR-UX-04: colour plus mark plus text.
class _AnswerPanel extends StatelessWidget {
  const _AnswerPanel({
    required this.short,
    required this.card,
    required this.onFlip,
    required this.onKnown,
    required this.onPrevious,
  });

  /// A short screen: slightly smaller buttons.
  final bool short;

  /// The sign on screen, for the star; none between cards.
  final SignCard? card;
  final VoidCallback onFlip;
  final VoidCallback onKnown;

  /// Null on the first sign, with nothing before it: the button is off.
  final VoidCallback? onPrevious;

  static double _buttons(bool short) => short ? 66 : 80;

  /// The panel's height, for the cards to keep their content above it.
  static double heightFor(bool short) => _buttons(short) + 72;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget small({required Key key, required IconData icon, required String label, required VoidCallback onPressed, bool dim = false, bool iconOnly = false}) {
      final style = OutlinedButton.styleFrom(
        foregroundColor: Colors.white.withValues(alpha: dim ? .45 : 1),
        minimumSize: const Size(44, 40),
        padding: EdgeInsets.symmetric(horizontal: iconOnly ? 0 : 12),
        shape: const StadiumBorder(),
        side: BorderSide(color: Colors.white.withValues(alpha: .2)),
        backgroundColor: Colors.white.withValues(alpha: .05),
      );
      return Tooltip(
        message: label,
        child: OutlinedButton(
          key: key,
          style: style,
          onPressed: onPressed,
          child: iconOnly
              ? Icon(icon, size: 20)
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 17),
                  const SizedBox(width: 5),
                  Text(label, style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                ]),
        ),
      );
    }

    return Container(
      height: heightFor(short),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: const Color(0xE60E110F),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Column(children: [
        SizedBox(
          height: 40,
          child: Row(children: [
            // The sign into my word book (★ when it is there), in a ring.
            _StarRing(card: card),
            const SizedBox(width: 8),
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.psychology_rounded, size: 20, color: AppTheme.lime),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    context.t('Did you remember this sign?'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            // Smaller rather than crowding the question on a narrow phone.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: small(key: const ValueKey('answer-flip'), icon: Icons.fact_check_outlined, label: context.t('Show answer'), onPressed: onFlip),
              ),
            ),
          ]),
        ),
        const Spacer(),
        SizedBox(
          height: _buttons(short),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: _PanelAnswer(
                key: const ValueKey('answer-previous'),
                lime: false,
                label: context.t('See the previous photo'),
                hint: context.t('See the sign you just saw again'),
                short: short,
                onTap: onPrevious,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PanelAnswer(
                key: const ValueKey('answer-known'),
                lime: true,
                label: context.t('I know it'),
                hint: context.t('On to the next sign'),
                short: short,
                onTap: onKnown,
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// A tall answer button: 다시 학습하기 outlined in lime, 아는 간판 filled with
/// lime; its mark, its name and what it does.
class _PanelAnswer extends StatelessWidget {
  const _PanelAnswer({super.key, required this.lime, required this.label, required this.hint, required this.short, required this.onTap});

  final bool lime;
  final String label;
  final String hint;
  final bool short;

  /// Null: off, and dimmed.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(22);
    final mark = lime
        ? Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(color: AppTheme.onLime, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, size: 19, color: AppTheme.lime),
          )
        : const Icon(Icons.replay_rounded, size: 26, color: AppTheme.lime);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: '$label, $hint',
      excludeSemantics: true,
      child: Opacity(
        opacity: onTap == null ? .45 : 1,
        child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: lime ? AppTheme.actionGradient(theme.colorScheme) : null,
            color: lime ? null : Colors.black.withValues(alpha: .35),
            borderRadius: radius,
            border: lime ? null : Border.all(color: AppTheme.lime.withValues(alpha: .7), width: 1.4),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    mark,
                    SizedBox(height: short ? 3 : 5),
                    Text(
                      label,
                      maxLines: 1,
                      style: theme.textTheme.titleSmall?.copyWith(color: lime ? AppTheme.onLime : Colors.white, fontWeight: FontWeight.w800),
                    ),
                    if (!short)
                      Text(
                        hint,
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: lime ? AppTheme.onLime.withValues(alpha: .75) : Colors.white.withValues(alpha: .65),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// The word book star in a ring, for the sign on screen: ☆ saves it to my
/// word book, ★ (already there) takes it out again, as on the card's back.
class _StarRing extends StatelessWidget {
  const _StarRing({required this.card});

  final SignCard? card;

  @override
  Widget build(BuildContext context) {
    final c = card;
    return Container(
      key: const ValueKey('session-star'),
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: .05),
        border: Border.all(color: Colors.white.withValues(alpha: .28), width: 1.2),
      ),
      child: c == null
          ? null
          : Consumer(
              builder: (context, ref, _) => WordStarButton(
                id: 'card:${c.id}',
                color: Colors.white,
                entry: () => wordFromCard(c, ref.read(settingsProvider).uiLanguage, ref.read(clockProvider)()),
              ),
            ),
    );
  }
}
