import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../../state/swipe_sound.dart';
import '../../state/tts.dart';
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

  /// "Again" (right swipe): don't move on; bring back the previous card,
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
    final stats = ref.watch(homeStatsProvider);
    final lang = ref.watch(settingsProvider.select((s) => s.uiLanguage));
    final screen = MediaQuery.sizeOf(context);
    final short = screen.height < 700;
    // Side margins: 16 px on small phones, 20 px on larger screens.
    final side = screen.width >= 400 ? 20.0 : 16.0;
    // Each card shows the count it will have once it is the top card.
    Widget header(int done) => _CardHeader(done: done, total: total, streak: stats.streak, lit: stats.studiedToday);

    return Theme(
      data: AppTheme.study(lang),
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          appBar: AppBar(
            toolbarHeight: short ? 48 : 56,
            centerTitle: true,
            // This context is outside the study theme: size only, colour from the app bar.
            title: Text(context.t('Sign study'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            leading: IconButton(
              tooltip: context.t('End session'),
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
            actions: [
              IconButton(
                tooltip: context.t('Undo last swipe'),
                icon: const Icon(Icons.undo),
                onPressed: session.canUndo ? _undo : null,
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side, short ? 4 : 8, side, 0),
                        child: SwipeDeck(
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
                                    front: CardFront(card: card, header: header(answered - 1)),
                                    back: CardBack(card: card, header: header(answered - 1)),
                                  );
                                }
                              : null,
                          cardBuilder: (context, i, showBack) {
                            final card = session.queue[i];
                            return FlipCard(
                              showBack: showBack,
                              front: CardFront(card: card, header: header(answered + i)),
                              back: CardBack(card: card, header: header(answered + i)),
                            );
                          },
                        ),
                      ),
                    ),
                    SizedBox(height: short ? 16 : 24),
                    _AnswerButtons(
                      short: short,
                      side: side,
                      onUnknown: _deck.back,
                      onFlip: _deck.flip,
                      onKnown: () => _deck.swipe(known: true),
                    ),
                    SizedBox(height: short ? 10 : 16),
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

/// Along the top of the card: the count and a bar for how far the session
/// has come, and the day streak.
class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.done, required this.total, required this.streak, required this.lit});

  final int done;
  final int total;
  final int streak;

  /// Studied today: the flame is lit.
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Semantics(
          label: context.t('{done} of {total} cards', {'done': done, 'total': total}),
          excludeSemantics: true,
          child: Text('$done / $total',
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              )),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : (done / total).clamp(0.0, 1.0),
              minHeight: 6,
              color: scheme.primary,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Semantics(
          label: context.t('{n} day streak', {'n': streak}),
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: ShapeDecoration(color: scheme.surfaceContainerHigh, shape: const StadiumBorder()),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.local_fire_department, size: 18, color: lit ? const Color(0xFFFF6A3D) : scheme.outline),
              const SizedBox(width: 3),
              Text('$streak', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ],
    );
  }
}

/// FR-SWP-06 / NFR-UX-01: every swipe is also a button. NFR-UX-04: colour
/// plus icon plus text.
class _AnswerButtons extends StatelessWidget {
  const _AnswerButtons({required this.short, required this.side, required this.onUnknown, required this.onFlip, required this.onKnown});

  /// A short screen: slightly smaller buttons.
  final bool short;

  /// Left and right margin, the same as the card's.
  final double side;
  final VoidCallback onUnknown;
  final VoidCallback onFlip;
  final VoidCallback onKnown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final height = short ? 52.0 : 58.0;
    // The flip button is a step smaller than the two answers.
    final flip = height - 8;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: side),
      child: Row(
        children: [
          Expanded(
            child: _BigButton(color: unknownColor, height: height, icon: Icons.replay, label: context.t('Again'), onPressed: onUnknown),
          ),
          SizedBox(width: short ? 10 : 12),
          SizedBox.square(
            dimension: flip,
            child: IconButton.outlined(
              tooltip: context.t('Flip card'),
              iconSize: 24,
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                foregroundColor: scheme.onSurface,
                side: BorderSide(color: scheme.outline.withValues(alpha: .7), width: 1.2),
              ),
              icon: const Icon(Icons.flip),
              onPressed: onFlip,
            ),
          ),
          SizedBox(width: short ? 10 : 12),
          Expanded(
            child: _BigButton(color: knownColor, height: height, icon: Icons.check, label: context.t('Got it'), onPressed: onKnown),
          ),
        ],
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.color, required this.height, required this.icon, required this.label, required this.onPressed});

  final Color color;
  final double height;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: Size.fromHeight(height),
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      icon: Icon(icon),
      label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
      onPressed: onPressed,
    );
  }
}
