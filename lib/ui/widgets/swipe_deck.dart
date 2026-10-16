import 'dart:math';

import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import '../theme.dart';

/// Lets buttons and keyboard shortcuts drive a [SwipeDeck] (FR-SWP-06).
class SwipeDeckController {
  _SwipeDeckState? _state;

  /// Flies the top card out to the left as known (got it).
  void swipe({required bool known}) => _state?._swipeProgrammatically(known);

  /// Asks for the previous card, as a right swipe does.
  void back() => _state?._goBack();

  /// Flies the top card out to the right as don't know (the X button); a
  /// right swipe still brings back the previous card.
  void dontKnow() => _state?._flyOutDontKnow();

  /// Toggles the top card between front and back.
  void flip() => _state?._toggleFlip();

  /// Animates a card back in from the side it left on (FR-SWP-07 undo).
  void animateIn({required bool fromKnown}) => _state?._animateIn(fromKnown);

  bool get isFlipped => _state?._flipped ?? false;
}

/// Tinder-style card stack (FR-SWP-03~05, PRD §8.1).
///
/// [itemCount] cards are available; [cardBuilder] builds card `i` where 0 is
/// the top card. Only the top three are rendered.
class SwipeDeck extends StatefulWidget {
  const SwipeDeck({
    super.key,
    required this.controller,
    required this.itemCount,
    required this.cardBuilder,
    required this.onSwiped,
    this.onCommit,
    this.onFlip,
    this.onBack,
    this.previousBuilder,
    this.topKey,
  });

  final SwipeDeckController controller;
  final int itemCount;
  final Widget Function(BuildContext context, int index, bool showBack) cardBuilder;

  /// Called after the fly-out animation. [flipped] tells whether the user
  /// looked at the back before answering (FR-SWP-08).
  final void Function(bool known, bool flipped) onSwiped;

  /// Called the moment a swipe is accepted, as the card starts to fly out —
  /// the place for feedback such as the page-turn sound and haptics.
  final ValueChanged<bool>? onCommit;
  final ValueChanged<bool>? onFlip;

  /// A right swipe: the top card stays and the previous one comes back.
  /// When set, right swipes never answer "don't know".
  final VoidCallback? onBack;

  /// The card before the top one, shown sliding in from the left while the
  /// user pulls right, like flipping back in a photo album. Null when there
  /// is none (then a right pull just springs back).
  final WidgetBuilder? previousBuilder;

  /// Changes whenever a different card becomes the top card, so the deck can
  /// reset its flip state.
  final Object? topKey;

  /// FR-SWP-05: distance threshold as a share of card width.
  static const distanceThreshold = 0.35;

  /// FR-SWP-05: fling velocity threshold in logical px/s.
  static const velocityThreshold = 900.0;

  static const maxRotation = 15 * pi / 180;

  static const topCardKey = ValueKey('swipe-deck-top');

  /// How far the top card has faded (0–1): starts after 15 % of the width
  /// and is fully transparent at the card's own width.
  static double fadeFor(double dx, double width) =>
      width <= 0 ? 0 : ((dx.abs() - .15 * width) / (.85 * width)).clamp(0.0, 1.0);

  @override
  State<SwipeDeck> createState() => _SwipeDeckState();
}

class _SwipeDeckState extends State<SwipeDeck> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this);
  Offset _drag = Offset.zero;
  Animation<Offset>? _tween;
  bool _flipped = false;

  /// The top card has flown out to the right and the previous card, now
  /// uncovered, waits to become the top card.
  bool _holdPrevious = false;
  bool _busy = false;

  /// The top card is flying out to the right as don't know, so the cards
  /// under it show, not the previous one.
  bool _dontKnow = false;
  double _width = 1;

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
    _anim.addListener(() {
      final t = _tween;
      if (t != null) setState(() => _drag = t.value);
    });
  }

  @override
  void didUpdateWidget(SwipeDeck old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller._state = null;
      widget.controller._state = this;
    }
    if (old.topKey != widget.topKey) {
      _flipped = false;
      // The previous card has become the top card: stop drawing it on top.
      if (_holdPrevious) {
        _holdPrevious = false;
        _drag = Offset.zero;
      }
    }
  }

  @override
  void dispose() {
    if (widget.controller._state == this) widget.controller._state = null;
    _anim.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  Future<void> _animateTo(Offset target, Duration duration, Curve curve) async {
    _tween = Tween(begin: _drag, end: target).animate(CurvedAnimation(parent: _anim, curve: curve));
    _anim.duration = _reduceMotion ? Duration.zero : duration;
    await _anim.forward(from: 0);
    _tween = null;
  }

  void _toggleFlip() {
    if (_busy || widget.itemCount == 0) return;
    setState(() => _flipped = !_flipped);
    widget.onFlip?.call(_flipped);
  }

  Future<void> _flyOut(bool known, {double dy = 0}) async {
    if (_busy || widget.itemCount == 0) return;
    _busy = true;
    final flipped = _flipped;
    widget.onCommit?.call(known);
    await _animateTo(Offset((known ? -1 : 1) * _width * 1.6, dy), const Duration(milliseconds: 320), Curves.easeOut);
    if (!mounted) return;
    setState(() {
      _drag = Offset.zero;
      _flipped = false;
      _busy = false;
      _dontKnow = false;
    });
    widget.onSwiped(known, flipped);
  }

  void _flyOutDontKnow() {
    if (_busy || widget.itemCount == 0) return;
    setState(() => _dontKnow = true);
    _flyOut(false, dy: -40);
  }

  void _swipeProgrammatically(bool known) => known || widget.onBack == null ? _flyOut(known, dy: -40) : _goBack();

  /// The top card settles back in place and [SwipeDeck.onBack] brings the
  /// previous card in over it.
  Future<void> _goBack() async {
    if (_busy) return;
    final back = widget.onBack;
    if (back == null) return;
    _busy = true;
    if (widget.previousBuilder == null) {
      // Nothing before this card: spring back and let the owner say so.
      await _animateTo(Offset.zero, const Duration(milliseconds: 180), Curves.easeOutBack);
      if (!mounted) return;
      setState(() => _busy = false);
      back();
      return;
    }
    // Like any swipe the card flies out (fading), uncovering the previous
    // card, which stays drawn until it becomes the top card.
    await _animateTo(Offset(_width * 1.6, _drag.dy == 0 ? -40 : _drag.dy), const Duration(milliseconds: 320), Curves.easeOut);
    if (!mounted) return;
    setState(() {
      _holdPrevious = true;
      _busy = false;
    });
    back();
  }

  bool get _pullingBack => widget.onBack != null && !_dontKnow && (_drag.dx > 0 || _holdPrevious);

  Future<void> _animateIn(bool fromKnown) async {
    _busy = true;
    setState(() {
      _flipped = false;
      _drag = Offset((fromKnown ? -1 : 1) * _width * 1.6, -40);
    });
    await _animateTo(Offset.zero, const Duration(milliseconds: 300), Curves.easeOutBack);
    if (mounted) setState(() => _busy = false);
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (_busy) return;
    setState(() => _drag += Offset(d.delta.dx, d.delta.dx.abs() * -0.05));
  }

  /// The previous card under the top one while it is pulled right, so the
  /// card that comes back is the one being uncovered. Like the next card on
  /// a left swipe it waits a step back in the stack and grows into place.
  Widget _buildPrevious(BuildContext context, double progress) => _BackCard(
        depth: _holdPrevious ? 0 : 1 - progress,
        child: IgnorePointer(child: widget.previousBuilder!(context)),
      );

  void _onDragEnd(DragEndDetails d) {
    if (_busy) return;
    final vx = d.velocity.pixelsPerSecond.dx;
    final passedDistance = _drag.dx.abs() > _width * SwipeDeck.distanceThreshold;
    final fling = vx.abs() > SwipeDeck.velocityThreshold && vx.sign == _drag.dx.sign;
    if (passedDistance || fling) {
      if (_drag.dx > 0 && widget.onBack != null) {
        _goBack();
        return;
      }
      _flyOut(_drag.dx < 0, dy: _drag.dy);
    } else {
      _animateTo(Offset.zero, const Duration(milliseconds: 220), Curves.easeOutBack);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      _width = constraints.maxWidth;
      final pulling = _pullingBack;
      final showPrevious = pulling && widget.previousBuilder != null;
      final progress = (_drag.dx.abs() / (_width * SwipeDeck.distanceThreshold)).clamp(0.0, 1.0);
      final visible = min(widget.itemCount, 3);

      return Stack(
        clipBehavior: Clip.none,
        children: [
          // Pulling right uncovers the previous card instead of the next ones.
          if (!showPrevious)
            for (var i = visible - 1; i >= 1; i--)
              _BackCard(
                depth: i - progress,
                child: IgnorePointer(child: widget.cardBuilder(context, i, false)),
              ),
          if (showPrevious) _buildPrevious(context, progress),
          if (visible > 0 && !_holdPrevious) _buildTop(context, progress, pulling),
        ],
      );
    });
  }

  Widget _buildTop(BuildContext context, double progress, bool pulling) {
    // With no previous card a right pull only gives a little.
    final stuck = pulling && widget.previousBuilder == null;
    final drag = stuck ? Offset(_drag.dx * .25, 0) : _drag;
    final angle = (drag.dx / _width).clamp(-1.0, 1.0) * SwipeDeck.maxRotation;
    final fade = stuck ? 0.0 : SwipeDeck.fadeFor(drag.dx, _width);
    Widget card = Stack(
      fit: StackFit.expand,
      children: [
        widget.cardBuilder(context, 0, _flipped),
        if (drag.dx < 0) _Stamp(known: true, opacity: progress),
        if (drag.dx > 0 && !stuck) _Stamp(known: false, dontKnow: _dontKnow, opacity: progress),
      ],
    );
    if (fade > 0) {
      // The leading edge fades first, like a gradient, then the whole card.
      final toRight = drag.dx > 0;
      card = Opacity(
        opacity: 1 - fade,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => LinearGradient(
            begin: toRight ? Alignment.centerLeft : Alignment.centerRight,
            end: toRight ? Alignment.centerRight : Alignment.centerLeft,
            colors: [Colors.white, Colors.white.withValues(alpha: 1 - fade)],
            stops: [1 - .8 * fade, 1],
          ).createShader(rect),
          child: card,
        ),
      );
    }
    return Positioned.fill(
      child: GestureDetector(
        key: SwipeDeck.topCardKey,
        behavior: HitTestBehavior.opaque,
        onTap: _toggleFlip,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        child: Transform.translate(
          offset: drag,
          child: Transform.rotate(
            angle: angle,
            alignment: Alignment.bottomCenter,
            child: card,
          ),
        ),
      ),
    );
  }
}

/// A card further down the stack, scaled and shifted by [depth] (PRD §8.1).
/// It shows only as it comes forward (depth 1 → 0): at rest the screen shows
/// just the top card, with no stack edges below it.
class _BackCard extends StatelessWidget {
  const _BackCard({required this.depth, required this.child});

  final double depth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Transform.translate(
        offset: Offset(0, 14 * depth),
        child: Transform.scale(
          scale: 1 - 0.05 * depth,
          alignment: Alignment.bottomCenter,
          child: Opacity(opacity: (1 - depth).clamp(0.0, 1.0), child: child),
        ),
      ),
    );
  }
}

/// "✓ GOT IT" / "↺ AGAIN" (back to the previous card) stamp that fades in
/// while dragging (FR-SWP-04), on the side the card is heading to, above the
/// matching button.
class _Stamp extends StatelessWidget {
  const _Stamp({required this.known, this.dontKnow = false, required this.opacity});

  final bool known;

  /// The X button's answer rather than a pull back to the previous card.
  final bool dontKnow;
  final double opacity;

  static const knownColor = AppTheme.known;
  static const unknownColor = AppTheme.unknown;

  @override
  Widget build(BuildContext context) {
    final color = known ? knownColor : unknownColor;
    return IgnorePointer(
      child: Align(
        // High enough to sit on the photo, low enough to stay on a short
        // card, which is centred in the deck.
        alignment: known ? const Alignment(-0.75, -0.4) : const Alignment(0.75, -0.4),
        child: Opacity(
          opacity: opacity,
          child: Transform.rotate(
            angle: known ? -0.2 : 0.2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                border: Border.all(color: color, width: 4),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(known ? Icons.check : (dontKnow ? Icons.close : Icons.replay), color: color, size: 28, weight: 900),
                  const SizedBox(width: 4),
                  Text(
                    known ? context.t('GOT IT') : (dontKnow ? context.t("DON'T KNOW") : context.t('AGAIN')),
                    style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 1.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
