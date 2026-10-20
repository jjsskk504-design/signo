import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A street photo being pinched, for the tutorial: two fingers spread as
/// the photo grows, drag it a little while it is zoomed in, then close in as
/// it shrinks back, over and over. Only a picture of the gesture: it takes
/// no touches itself.
class PinchZoomDemo extends StatefulWidget {
  const PinchZoomDemo({super.key});

  /// One zoom in, drag and zoom out.
  static const cycle = Duration(milliseconds: 4200);

  static const photoKey = ValueKey('pinch-demo-photo');
  static const fingerKeys = (ValueKey('pinch-demo-finger-1'), ValueKey('pinch-demo-finger-2'));

  /// How far the photo zooms in.
  static const maxZoom = 1.7;

  @override
  State<PinchZoomDemo> createState() => _PinchZoomDemoState();
}

class _PinchZoomDemoState extends State<PinchZoomDemo> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: PinchZoomDemo.cycle);

  // Over one cycle: rest, zoom in, rest, drag across and back, rest, zoom
  // out, rest.
  static final _zoom = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(0), weight: 8),
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 24),
    TweenSequenceItem(tween: ConstantTween(1), weight: 30),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 24),
    TweenSequenceItem(tween: ConstantTween(0), weight: 14),
  ]);
  static final _drag = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(0), weight: 38),
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 9),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 9),
    TweenSequenceItem(tween: ConstantTween(0), weight: 44),
  ]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // With animations turned off, hold the zoomed-in picture instead.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _t
        ..stop()
        ..value = 0.4;
    } else if (!_t.isAnimating) {
      _t.repeat();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, box) {
      final side = math.min(260.0, math.min(box.maxWidth, box.maxHeight.isFinite ? box.maxHeight : 260.0));
      final photo = side * 0.8;
      return ExcludeSemantics(
        child: SizedBox.square(
          dimension: side,
          child: AnimatedBuilder(
            animation: _t,
            builder: (context, _) {
              final z = _zoom.transform(_t.value);
              final k = 1 + (PinchZoomDemo.maxZoom - 1) * z;
              final dx = _drag.transform(_t.value) * photo * 0.14;
              // Fingertips on the diagonal through the middle: close
              // together on a small photo, apart on a zoomed one, and moving
              // along with it when it is dragged.
              final apart = side * (0.14 + 0.16 * z);
              final center = Offset(side / 2 + dx, side / 2);
              const diagonal = Offset(math.sqrt1_2, -math.sqrt1_2);
              return Stack(clipBehavior: Clip.none, children: [
                Center(
                  child: Container(
                    width: photo,
                    height: photo,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(28)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(23),
                      child: Transform(
                        key: PinchZoomDemo.photoKey,
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..translateByDouble(dx, 0, 0, 1)
                          ..scaleByDouble(k, k, 1, 1),
                        child: Image.asset(
                          'assets/photos/spot-myeongdong-street.jpg',
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) => ColoredBox(color: scheme.primaryContainer),
                        ),
                      ),
                    ),
                  ),
                ),
                _Finger(key: PinchZoomDemo.fingerKeys.$1, tip: center + diagonal * apart, toward: diagonal, side: side),
                _Finger(key: PinchZoomDemo.fingerKeys.$2, tip: center - diagonal * apart, toward: -diagonal, side: side),
              ]);
            },
          ),
        ),
      );
    });
  }
}

/// A fingertip pressing at [tip], the finger running off [toward] the
/// corner.
class _Finger extends StatelessWidget {
  const _Finger({super.key, required this.tip, required this.toward, required this.side});

  final Offset tip;
  final Offset toward;
  final double side;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = side * 0.13;
    final length = side * 0.24;
    final angle = math.atan2(toward.dy, toward.dx);
    return Positioned(
      left: tip.dx - width / 2,
      top: tip.dy - width / 2,
      width: width,
      height: width,
      child: Stack(clipBehavior: Clip.none, children: [
        // The finger, from the tip out towards the corner.
        Positioned(
          left: 0,
          top: 0,
          width: length,
          height: width,
          child: Transform.rotate(
            angle: angle,
            alignment: Alignment(-1 + width / length, 0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(width / 2),
                border: Border.all(color: scheme.primary, width: 2.5),
                boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 2))],
              ),
            ),
          ),
        ),
        // Where it touches the photo.
        Center(
          child: Container(
            width: width * 0.42,
            height: width * 0.42,
            decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.85), shape: BoxShape.circle),
          ),
        ),
      ]),
    );
  }
}
