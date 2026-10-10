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

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: context.t('End session'),
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: _ProgressBar(done: answered, total: total),
          actions: [
            IconButton(
              tooltip: context.t('Undo last swipe'),
              icon: const Icon(Icons.undo),
              onPressed: session.canUndo ? _undo : null,
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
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
                                return FlipCard(showBack: false, front: CardFront(card: card), back: CardBack(card: card));
                              }
                            : null,
                        cardBuilder: (context, i, showBack) {
                          final card = session.queue[i];
                          return FlipCard(
                            showBack: showBack,
                            front: CardFront(card: card),
                            back: CardBack(card: card),
                          );
                        },
                      ),
                    ),
                  ),
                  _AnswerButtons(
                    onUnknown: _deck.back,
                    onFlip: _deck.flip,
                    onKnown: () => _deck.swipe(known: true),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.t('{done} of {total} cards', {'done': done, 'total': total}),
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: total == 0 ? 0 : done / total, minHeight: 8),
            ),
          ),
          const SizedBox(width: 12),
          Text('$done / $total', style: Theme.of(context).textTheme.labelLarge),
        ],
      ),
    );
  }
}

/// FR-SWP-06 / NFR-UX-01: every swipe is also a button. NFR-UX-04: colour
/// plus icon plus text.
class _AnswerButtons extends StatelessWidget {
  const _AnswerButtons({required this.onUnknown, required this.onFlip, required this.onKnown});

  final VoidCallback onUnknown;
  final VoidCallback onFlip;
  final VoidCallback onKnown;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: _BigButton(color: unknownColor, icon: Icons.replay, label: context.t('Again'), onPressed: onUnknown),
          ),
          const SizedBox(width: 12),
          IconButton.outlined(
            tooltip: context.t('Flip card'),
            iconSize: 28,
            padding: const EdgeInsets.all(14),
            icon: const Icon(Icons.flip),
            onPressed: onFlip,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _BigButton(color: knownColor, icon: Icons.check, label: context.t('Got it'), onPressed: onKnown),
          ),
        ],
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.color, required this.icon, required this.label, required this.onPressed});

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      icon: Icon(icon),
      label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
      onPressed: onPressed,
    );
  }
}
