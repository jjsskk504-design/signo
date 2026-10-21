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

    final answered = session.results.length;
    final total = answered + session.queue.length;
    final known = session.results.where((r) => r.known).length;
    final replay = session.reviewIds.length;
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final decks = [...?ref.watch(decksProvider).valueOrNull, ref.watch(myDeckProvider)];
    final current = session.current;
    final deck = current == null ? null : decks.where((d) => d.id == current.deckId).firstOrNull;
    final short = MediaQuery.sizeOf(context).height < 700;
    final safe = MediaQuery.paddingOf(context);
    // The photo runs under the top bar and the answer panel; the cards keep
    // their own content clear of both.
    final insets = EdgeInsets.only(top: safe.top + _TopBar.height, bottom: safe.bottom + _AnswerPanel.heightFor(short) + 18);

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
                      categoryIcon: categoryLook[deck?.id]?.$1 ?? Icons.photo_camera_rounded,
                      replay: replay,
                      known: known,
                      onClose: () => Navigator.of(context).pop(),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: safe.bottom + 12,
                    child: _AnswerPanel(
                      short: short,
                      onReplay: _deck.back,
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

/// Over the top of the photo: close, a lime progress bar and the count, the
/// sign's category as a chip, and two badges at the screen's edges counting
/// this session's cards looked at again (left, like its button; each card
/// once) and Know its (right).
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.done,
    required this.total,
    required this.category,
    required this.categoryIcon,
    required this.replay,
    required this.known,
    required this.onClose,
  });

  /// Height below the status bar.
  static const height = 134.0;

  final int done;
  final int total;
  final String category;
  final IconData categoryIcon;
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
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 16, 0),
            child: Row(children: [
              IconButton(
                tooltip: context.t('End session'),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: .45),
                  side: BorderSide(color: Colors.white.withValues(alpha: .14)),
                ),
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
                onPressed: onClose,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PassThrough(
                  child: Semantics(
                    container: true,
                    label: context.t('{done} of {total} cards', {'done': done, 'total': total}),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : (done / total).clamp(0.0, 1.0),
                        minHeight: 7,
                        color: AppTheme.lime,
                        backgroundColor: Colors.white.withValues(alpha: .22),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ExcludeSemantics(
                child: Text('$done/$total',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      shadows: shadow,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    )),
              ),
            ]),
          ),
          const SizedBox(height: 6),
          _PassThrough(
            child: Center(
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 5, 14, 5),
                decoration: ShapeDecoration(
                  color: Colors.black.withValues(alpha: .5),
                  shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: .16))),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(categoryIcon, size: 16, color: AppTheme.lime),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _PassThrough(
            child: Row(children: [
              _CountBadge(
                left: true,
                icon: Icons.replay_rounded,
                count: replay,
                label: context.t('Go back: {n}', {'n': replay}),
              ),
              const Spacer(),
              _CountBadge(
                left: false,
                icon: Icons.check_rounded,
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

/// A count sticking out from the left or right edge of the screen: Go backs
/// on dark glass at the left, Know its in lime at the right.
class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.left, required this.icon, required this.count, required this.label});

  final bool left;
  final IconData icon;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(99);
    final fg = left ? Colors.white : AppTheme.onLime;
    final number = Text('$count',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ));
    final mark = Icon(icon, size: 17, color: left ? AppTheme.lime : fg);
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(left ? 12 : 14, 6, left ? 14 : 12, 6),
        decoration: BoxDecoration(
          color: left ? Colors.black.withValues(alpha: .55) : AppTheme.lime,
          border: left ? Border.all(color: Colors.white.withValues(alpha: .14)) : null,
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

/// FR-SWP-06 / NFR-UX-01: the swipes are buttons too, in a dark panel that
/// asks whether the sign was remembered: 다시 보기 (back to the card before,
/// like a right swipe) on the left, Know it (like a left swipe) in lime on
/// the right, and the answer (the flip) between. NFR-UX-04: colour plus mark plus text.
class _AnswerPanel extends StatelessWidget {
  const _AnswerPanel({required this.short, required this.onReplay, required this.onFlip, required this.onKnown});

  /// A short screen: slightly smaller buttons.
  final bool short;
  final VoidCallback onReplay;
  final VoidCallback onFlip;
  final VoidCallback onKnown;

  static double _buttons(bool short) => short ? 70 : 84;

  /// The panel's height, for the cards to keep their content above it.
  static double heightFor(bool short) => _buttons(short) + 64;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: heightFor(short),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: const Color(0xE60E110F),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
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
        const Spacer(),
        SizedBox(
          height: _buttons(short),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _PanelAnswer(lime: false, label: context.t('Go back'), onTap: onReplay)),
            const SizedBox(width: 10),
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox.square(
                dimension: short ? 46 : 52,
                child: IconButton.outlined(
                  tooltip: context.t('Flip card'),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: .06),
                    side: BorderSide(color: Colors.white.withValues(alpha: .22), width: 1.2),
                  ),
                  icon: const Icon(Icons.fact_check_outlined, size: 22),
                  onPressed: onFlip,
                ),
              ),
              const SizedBox(height: 4),
              ExcludeSemantics(
                child: Text(context.t('Show answer'),
                    style: theme.textTheme.labelSmall?.copyWith(color: Colors.white.withValues(alpha: .7), fontWeight: FontWeight.w600)),
              ),
            ]),
            const SizedBox(width: 10),
            Expanded(child: _PanelAnswer(lime: true, label: context.t('Know it'), onTap: onKnown)),
          ]),
        ),
      ]),
    );
  }
}

/// A tall answer button: Go back outlined in lime, Know it filled with lime.
class _PanelAnswer extends StatelessWidget {
  const _PanelAnswer({required this.lime, required this.label, required this.onTap});

  final bool lime;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    final mark = lime
        ? Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(color: AppTheme.onLime, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, size: 20, color: AppTheme.lime),
          )
        : const Icon(Icons.replay_rounded, size: 28, color: AppTheme.lime);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: lime ? AppTheme.actionGradient(Theme.of(context).colorScheme) : null,
          color: lime ? null : Colors.black.withValues(alpha: .35),
          borderRadius: radius,
          border: lime ? null : Border.all(color: AppTheme.lime.withValues(alpha: .7), width: 1.4),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            mark,
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: lime ? AppTheme.onLime : Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ]),
        ),
      ),
    );
  }
}
