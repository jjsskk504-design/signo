
import 'package:flutter/material.dart';
import '../../l10n/strings.dart';
import '../theme.dart';
import 'card_zoom.dart';

/// Lets buttons and keyboard shortcuts drive a [SwipeDeck] (FR-SWP-06).
class SwipeDeckController {
  _SwipeDeckState? _state;

  /// Flies the top card out to the left as known (got it).
  void swipe({required bool known}) => _state?._swipeProgrammatically(known);

  /// Asks for the previous card, as a right swipe does.
  void back() => _state?._goBack();

  /// Flies the top card out to the right as one to study again.
  void studyLater() => _state?._flyOut(false);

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

  static const topCardKey = ValueKey('swipe-deck-top');

  @override
  State<SwipeDeck> createState() => _SwipeDeckState();
}

class _SwipeDeckState extends State<SwipeDeck> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this);
  Offset _drag = Offset.zero;
  Animation<Offset>? _tween;
  bool _flipped = false;

  /// The top card has flown out to the right: nothing is drawn until the
  /// previous card has become the top card, which then slides in from the
  /// left.
  bool _holdPrevious = false;
  bool _busy = false;
  double _width = 1;
  Size _size = Size.zero;

  /// Two fingers zoom the top card's photo (1 = as it fits); while it is
  /// zoomed in, one finger moves it around instead of swiping.
  double _zoom = 1;
  Offset _pan = Offset.zero;
  double _zoomAtStart = 1;
  int _pointers = 0;
  bool _zooming = false;
  static const _maxZoom = 4.0;
  bool get _zoomedIn => _zoom > 1.01;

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
      _zoom = 1;
      _pan = Offset.zero;
      // The previous card has become the top card: it slides in from the
      // left, the side it went out on, alone on the screen.
      if (_holdPrevious) {
        _holdPrevious = false;
        _drag = Offset(-_width * 1.1, 0);
        _busy = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          await _animateTo(Offset.zero, const Duration(milliseconds: 260), Curves.easeOut);
          if (mounted) setState(() => _busy = false);
        });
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

  Future<void> _flyOut(bool known) async {
    if (_busy || widget.itemCount == 0) return;
    _busy = true;
    final flipped = _flipped;
    widget.onCommit?.call(known);
    await _animateTo(Offset((known ? -1 : 1) * _width * 1.1, 0), const Duration(milliseconds: 280), Curves.easeOut);
    if (!mounted) return;
    setState(() {
      _drag = Offset.zero;
      _flipped = false;
      _busy = false;
    });
    widget.onSwiped(known, flipped);
  }

  void _swipeProgrammatically(bool known) => known || widget.onBack == null ? _flyOut(known) : _goBack();

  /// The top card goes out to the right and [SwipeDeck.onBack] brings the
  /// previous card back, which then slides in from the left.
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
    // Like any swipe the card goes out to the side; the screen stays empty
    // until the previous card comes in.
    await _animateTo(Offset(_width * 1.1, 0), const Duration(milliseconds: 280), Curves.easeOut);
    if (!mounted) return;
    setState(() {
      _holdPrevious = true;
      _busy = false;
    });
    back();
  }


  Future<void> _animateIn(bool fromKnown) async {
    _busy = true;
    setState(() {
      _flipped = false;
      _drag = Offset((fromKnown ? -1 : 1) * _width * 1.1, 0);
    });
    await _animateTo(Offset.zero, const Duration(milliseconds: 300), Curves.easeOutBack);
    if (mounted) setState(() => _busy = false);
  }

  void _onScaleStart(ScaleStartDetails d) {
    _pointers = d.pointerCount;
    _zoomAtStart = _zoom;
    _zooming = d.pointerCount > 1 || _zoomedIn;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (_busy) return;
    if (d.pointerCount != _pointers) {
      // A finger came or went: carry on from where the zoom is now.
      _pointers = d.pointerCount;
      _zoomAtStart = _zoom / d.scale;
      if (d.pointerCount > 1) _zooming = true;
      return;
    }
    if (_zooming) {
      setState(() {
        _zoom = (_zoomAtStart * d.scale).clamp(1.0, _maxZoom);
        _pan = _clampPan(_pan + d.focalPointDelta);
        _drag = Offset.zero;
      });
      return;
    }
    // Sideways only.
    setState(() => _drag += Offset(d.focalPointDelta.dx, 0));
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_zooming) {
      _zooming = false;
      // Pinched back to (nearly) the whole photo: it fits again and swipes.
      if (_zoom < 1.05) {
        setState(() {
          _zoom = 1;
          _pan = Offset.zero;
        });
      }
      return;
    }
    _onDragEnd(d.velocity.pixelsPerSecond.dx);
  }

  /// Keeps the zoomed photo covering the card.
  Offset _clampPan(Offset p) {
    final mx = _size.width * (_zoom - 1) / 2, my = _size.height * (_zoom - 1) / 2;
    return Offset(p.dx.clamp(-mx, mx), p.dy.clamp(-my, my));
  }

  void _onDragEnd(double vx) {
    if (_busy) return;
    final passedDistance = _drag.dx.abs() > _width * SwipeDeck.distanceThreshold;
    final fling = vx.abs() > SwipeDeck.velocityThreshold && vx.sign == _drag.dx.sign;
    if (passedDistance || fling) {
      if (_drag.dx > 0 && widget.onBack != null) {
        _goBack();
        return;
      }
      _flyOut(_drag.dx < 0);
    } else {
      _animateTo(Offset.zero, const Duration(milliseconds: 220), Curves.easeOutBack);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      _width = constraints.maxWidth;
      _size = constraints.biggest;
      final progress = (_drag.dx.abs() / (_width * SwipeDeck.distanceThreshold)).clamp(0.0, 1.0);
      // Only the card being read is drawn: it moves out to the side over the
      // plain background, and the next one shows once it is gone. (Cards
      // under it would show their own photo, buttons and shades through.)
      return Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          if (widget.itemCount > 0 && !_holdPrevious) _buildTop(context, progress),
        ],
      );
    });
  }

  Widget _buildTop(BuildContext context, double progress) {
    // A right pull with nothing before this card only gives a little.
    final stuck = _drag.dx > 0 && (widget.onBack == null ? false : widget.previousBuilder == null);
    final drag = stuck ? Offset(_drag.dx * .25, 0) : Offset(_drag.dx, 0);
    // The answer the swipe gives, shown on the card while it is pulled.
    final answering = _drag.dx.abs() > 4 && !stuck;
    final card = Stack(
      fit: StackFit.expand,
      children: [
        CardZoom(scale: _zoom, offset: _pan, child: widget.cardBuilder(context, 0, _flipped)),
        if (answering) _Stamp(known: drag.dx < 0, back: widget.onBack != null, opacity: progress),
      ],
    );
    return Positioned.fill(
      child: GestureDetector(
        key: SwipeDeck.topCardKey,
        behavior: HitTestBehavior.opaque,
        onTap: _toggleFlip,
        onScaleStart: _onScaleStart,
        onScaleUpdate: _onScaleUpdate,
        onScaleEnd: _onScaleEnd,
        child: Transform.translate(offset: drag, child: card),
      ),
    );
  }
}

/// What a swipe will do, while the card is pulled: a small pill at the top
/// of the card, lime "아는 간판" for a left swipe, white "다시 보기" (back to
/// the card before) for a right one; gone again when the pull is let go.
class _Stamp extends StatelessWidget {
  const _Stamp({required this.known, required this.back, required this.opacity});

  final bool known;

  /// A right swipe goes back to the card before (else it is "don't know").
  final bool back;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final color = known ? AppTheme.lime : Colors.white;
    final label = known ? context.t('I know it') : (back ? context.t('Go back') : context.t('Study later'));
    return IgnorePointer(
      child: Align(
        alignment: const Alignment(0, -0.62),
        child: Opacity(
          opacity: (0.35 + 0.65 * opacity).clamp(0.0, 1.0),
          child: Container(
            key: ValueKey(known ? 'swipe-stamp-known' : 'swipe-stamp-other'),
            padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
            decoration: ShapeDecoration(
              color: Colors.black.withValues(alpha: .62),
              shape: StadiumBorder(side: BorderSide(color: color.withValues(alpha: .9), width: 1.5)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(known ? Icons.check_rounded : Icons.replay_rounded, color: color, size: 18),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ),
    );
  }
}
