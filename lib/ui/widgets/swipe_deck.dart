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

  /// The previous card was pulled fully in and waits to become the top card.
  bool _holdPrevious = false;

  /// The next card was pulled fully in (a left swipe) and waits to become
  /// the top card.
  bool _holdNext = false;
  bool _busy = false;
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
      if (_holdPrevious || _holdNext) {
        _holdPrevious = false;
        _holdNext = false;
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
    if (known && _hasNext) return _slideNext();
    _busy = true;
    final flipped = _flipped;
    widget.onCommit?.call(known);
    await _animateTo(Offset((known ? -1 : 1) * _width * 1.6, dy), const Duration(milliseconds: 320), Curves.easeOut);
    if (!mounted) return;
    setState(() {
      _drag = Offset.zero;
      _flipped = false;
      _busy = false;
    });
    widget.onSwiped(known, flipped);
  }

  /// "Got it" while another card follows: like the right swipe, this card
  /// stays and the next one slides in over it from the right.
  Future<void> _slideNext() async {
    _busy = true;
    final flipped = _flipped;
    widget.onCommit?.call(true);
    await _animateTo(Offset(-_pullFull, 0), const Duration(milliseconds: 240), Curves.easeOutCubic);
    if (!mounted) return;
    setState(() {
      _holdNext = true;
      _flipped = false;
      _busy = false;
    });
    widget.onSwiped(true, flipped);
  }

  bool get _hasNext => widget.onBack != null && widget.itemCount > 1;

  bool get _pullingNext => _hasNext && (_drag.dx < 0 || _holdNext);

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
    // Finish sliding the previous card in, keep it drawn in place until it
    // becomes the top card, then hand over.
    await _animateTo(Offset(_pullFull, 0), const Duration(milliseconds: 240), Curves.easeOutCubic);
    if (!mounted) return;
    setState(() {
      _holdPrevious = true;
      _busy = false;
    });
    back();
  }

  /// How far the previous card sits off the left edge before the pull.
  double get _prevStart => _width + 24;

  /// Pull distance at which the previous card is fully in place.
  double get _pullFull => _prevStart / _pullRate;
  static const _pullRate = 1.6;

  bool get _pullingBack => widget.onBack != null && !_holdNext && (_drag.dx > 0 || _holdPrevious);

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

  /// The previous card coming in from the left as the user pulls right.
  Widget _buildPrevious(BuildContext context) {
    final x = _holdPrevious ? 0.0 : min(0.0, -_prevStart + _drag.dx * _pullRate);
    return Positioned.fill(
      child: IgnorePointer(
        child: Transform.translate(offset: Offset(x, 0), child: widget.previousBuilder!(context)),
      ),
    );
  }

  /// The next card coming in from the right as the user pulls left.
  Widget _buildNext(BuildContext context) {
    final x = _holdNext ? 0.0 : max(0.0, _prevStart + _drag.dx * _pullRate);
    return Positioned.fill(
      child: IgnorePointer(
        child: Transform.translate(offset: Offset(x, 0), child: widget.cardBuilder(context, 1, false)),
      ),
    );
  }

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
      final pullingNext = _pullingNext;
      final pulling = _pullingBack || pullingNext;
      final reach = (_drag.dx.abs() / (_width * SwipeDeck.distanceThreshold)).clamp(0.0, 1.0);
      final progress = pulling ? 0.0 : reach;
      final visible = min(widget.itemCount, 3);

      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = visible - 1; i >= 1; i--)
            _BackCard(
              depth: i - progress,
              child: IgnorePointer(child: widget.cardBuilder(context, i, false)),
            ),
          if (visible > 0) _buildTop(context, pullingNext ? reach : progress, pulling),
          if (_pullingBack && widget.previousBuilder != null) _buildPrevious(context),
          if (pullingNext) _buildNext(context),
        ],
      );
    });
  }

  Widget _buildTop(BuildContext context, double progress, bool pulling) {
    // Pulling right brings the previous card in over this one, which stays
    // put (with no previous card it only gives a little); pulling left
    // brings the next card in the same way, from the right.
    final drag = !pulling
        ? _drag
        : _drag.dx < 0 || _holdNext || widget.previousBuilder != null
            ? Offset.zero
            : Offset(_drag.dx * .25, 0);
    final stampKnown = _drag.dx < 0 && !_holdNext;
    final angle = (drag.dx / _width).clamp(-1.0, 1.0) * SwipeDeck.maxRotation;
    final fade = pulling ? 0.0 : SwipeDeck.fadeFor(drag.dx, _width);
    Widget card = Stack(
      fit: StackFit.expand,
      children: [
        widget.cardBuilder(context, 0, _flipped),
        if (stampKnown) _Stamp(known: true, opacity: progress),
        if (drag.dx > 0 && !pulling) _Stamp(known: false, opacity: progress),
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
class _BackCard extends StatelessWidget {
  const _BackCard({required this.depth, required this.child});

  final double depth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Transform.translate(
        offset: Offset(0, 14 * depth),
        child: Transform.scale(scale: 1 - 0.05 * depth, alignment: Alignment.bottomCenter, child: child),
      ),
    );
  }
}

/// "✓ GOT IT" / "↺ AGAIN" (back to the previous card) stamp that fades in
/// while dragging (FR-SWP-04), on the side the card is heading to, above the
/// matching button.
class _Stamp extends StatelessWidget {
  const _Stamp({required this.known, required this.opacity});

  final bool known;
  final double opacity;

  static const knownColor = AppTheme.known;
  static const unknownColor = AppTheme.unknown;

  @override
  Widget build(BuildContext context) {
    final color = known ? knownColor : unknownColor;
    return IgnorePointer(
      child: Align(
        alignment: known ? const Alignment(-0.8, -0.85) : const Alignment(0.8, -0.85),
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
                  Icon(known ? Icons.check : Icons.replay, color: color, size: 28, weight: 900),
                  const SizedBox(width: 4),
                  Text(
                    known ? context.t('GOT IT') : context.t('AGAIN'),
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
