import 'dart:math';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import '../l10n/strings.dart';

import 'quality/frame_analyzer.dart' show NRect;

/// One readable or meaningful area of a photo.
class PhotoArea {
  const PhotoArea(this.label, this.box);

  final String label;

  /// Normalized box in the photo.
  final NRect box;
}

/// Photo analysis (SCR-07-3, FR-OCR-13): the whole, unmarked photo. Tapping
/// any text in it outlines that text, zooms to it, shows [calloutBuilder]
/// right next to it and [areaBuilder] below the photo; tapping other text
/// reads that instead. The photo can be pinched, dragged, double-tapped and
/// zoomed with the buttons, so small text anywhere in it can be reached.
class PhotoExplorer extends StatefulWidget {
  const PhotoExplorer({
    super.key,
    required this.image,
    required this.imageSize,
    required this.areas,
    required this.areaBuilder,
    this.calloutBuilder,
    this.initial,
  });

  /// The photo, filling its box (it is laid out at its own aspect ratio).
  final Widget image;
  final Size imageSize;
  final List<PhotoArea> areas;

  /// Details of the chosen area, below the photo.
  final Widget Function(BuildContext context, int index) areaBuilder;

  /// A short reading of the chosen area (what it says and means), shown on
  /// the photo next to it.
  final Widget Function(BuildContext context, int index)? calloutBuilder;

  /// Area chosen when the page opens.
  final int? initial;

  static const maxZoom = 8.0;
  static const _green = Color(0xFF3CD43C);

  /// The zoom that frames [box] in [stage] when the whole photo is shown at
  /// [fitted] size: the area takes up to 70 % of the width or [height] of
  /// the height, never less than the whole photo and at most 6×.
  static double zoomFor(NRect box, Size fitted, Size stage, {double height = .55}) {
    if (box.width <= 0 || box.height <= 0) return 1;
    return min(stage.width * .7 / (box.width * fitted.width), stage.height * height / (box.height * fitted.height))
        .clamp(1.0, 6.0);
  }

  @override
  State<PhotoExplorer> createState() => PhotoExplorerState();
}

class PhotoExplorerState extends State<PhotoExplorer> with SingleTickerProviderStateMixin {
  final transform = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  Animation<Matrix4>? _tween;
  Size _stage = Size.zero;
  int? _active;

  /// When the last tap hit no text, to say so instead of doing nothing.
  DateTime? _missedAt;
  bool _userMoved = false;
  // Double-tap is detected from raw pointers so single taps on areas are not
  // held back waiting for a second tap.
  Duration? _lastUpTime;
  Offset? _lastUpAt;

  int? get active => _active;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final t = _tween;
      if (t != null) transform.value = t.value;
    });
    _active = widget.initial;
  }

  @override
  void dispose() {
    _anim.dispose();
    transform.dispose();
    super.dispose();
  }

  Size get _fitted {
    final s = min(_stage.width / widget.imageSize.width, _stage.height / widget.imageSize.height);
    return widget.imageSize * s;
  }

  Offset get _origin => Offset((_stage.width - _fitted.width) / 2, (_stage.height - _fitted.height) / 2);

  /// Scale [k] and translation [t], kept so the photo's box covers the stage.
  Matrix4 _matrix(double k, Offset t) {
    final x = t.dx.clamp(_stage.width * (1 - k), 0.0), y = t.dy.clamp(_stage.height * (1 - k), 0.0);
    return Matrix4(k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, x, y, 0, 1);
  }

  Matrix4 _targetFor(int i) {
    final b = widget.areas[i].box, f = _fitted;
    // With a callout, frame the text in the upper part and leave the rest
    // of the view for the callout below it.
    final callout = widget.calloutBuilder != null;
    final k = PhotoExplorer.zoomFor(b, f, _stage, height: callout ? .22 : .55);
    final c = _origin + Offset((b.left + b.width / 2) * f.width, (b.top + b.height / 2) * f.height);
    final y = _stage.height * (callout ? .28 : .5);
    return _matrix(k, Offset(_stage.width / 2 - c.dx * k, y - c.dy * k));
  }

  void _animateTo(Matrix4 m) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.stop();
      transform.value = m;
      return;
    }
    _tween = Matrix4Tween(begin: transform.value, end: m)
        .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0);
  }

  /// Zooms to area [i] and reads it.
  void select(int i) {
    setState(() {
      _active = i;
      _missedAt = null;
      _userMoved = false;
    });
    _animateTo(_targetFor(i));
  }

  void _missed() {
    setState(() {
      _active = null;
      _missedAt = DateTime.now();
    });
  }

  void showWhole() {
    setState(() {
      _active = null;
      _userMoved = true;
    });
    _animateTo(Matrix4.identity());
  }

  void _zoomAt(Offset p, double factor) {
    _userMoved = true;
    final k = transform.value.getMaxScaleOnAxis();
    final k2 = (k * factor).clamp(1.0, PhotoExplorer.maxZoom);
    final scene = transform.toScene(p);
    _animateTo(_matrix(k2, p - scene * k2));
  }

  void _onPointerUp(PointerUpEvent e) {
    final t = e.timeStamp, at = _lastUpAt;
    if (_lastUpTime != null && at != null && t - _lastUpTime! < kDoubleTapTimeout && (e.localPosition - at).distance < 30) {
      _lastUpTime = null;
      _onDoubleTap(e.localPosition);
    } else {
      _lastUpTime = t;
      _lastUpAt = e.localPosition;
    }
  }

  void _onDoubleTap(Offset p) {
    if (transform.value.getMaxScaleOnAxis() > 1.3) {
      _userMoved = true;
      _animateTo(Matrix4.identity());
    } else {
      _zoomAt(p, 2.5);
    }
  }

  /// The text under [p] (photo coordinates at the fitted size): the smallest
  /// area containing it, else the closest one within a finger's reach.
  /// Deciding here, not with one hit box per area, keeps close or overlapping
  /// lines (table rows, a title above its subtitle) all reachable.
  int? areaAt(Offset p) {
    final f = _fitted;
    final k = transform.value.getMaxScaleOnAxis();
    final reach = 14 / k;
    int? inside, near;
    var insideSize = double.infinity, nearDist = reach;
    for (var a = 0; a < widget.areas.length; a++) {
      final r = _rectOf(a, f);
      if (r.contains(p)) {
        final s = r.width * r.height;
        if (s < insideSize) {
          insideSize = s;
          inside = a;
        }
      } else {
        final dx = max(max(r.left - p.dx, 0.0), p.dx - r.right);
        final dy = max(max(r.top - p.dy, 0.0), p.dy - r.bottom);
        final d = sqrt(dx * dx + dy * dy);
        if (d <= nearDist) {
          nearDist = d;
          near = a;
        }
      }
    }
    return inside ?? near;
  }

  Rect _rectOf(int a, Size f) {
    final b = widget.areas[a].box;
    return Rect.fromLTWH(b.left * f.width, b.top * f.height, b.width * f.width, b.height * f.height);
  }

  void _tapAt(Offset p) {
    final a = areaAt(p);
    a == null ? _missed() : select(a);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = widget.areas.length;
    final i = _active;
    final callout = widget.calloutBuilder;
    return Column(children: [
      Expanded(
        child: LayoutBuilder(builder: (context, c) {
          final size = c.biggest;
          if (size != _stage) {
            final first = _stage == Size.zero;
            _stage = size;
            // Keep the chosen area framed when the panel below changes height.
            if (_active != null && (first || !_userMoved)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _active != null && !_anim.isAnimating) transform.value = _targetFor(_active!);
              });
            }
          }
          final f = _fitted;
          return ClipRect(
            child: ColoredBox(
              color: const Color(0xFF0B0B0B),
              child: Stack(children: [
                Listener(
                  onPointerUp: _onPointerUp,
                  child: InteractiveViewer(
                    transformationController: transform,
                    minScale: 1,
                    maxScale: PhotoExplorer.maxZoom,
                    onInteractionStart: (_) {
                      _userMoved = true;
                      _anim.stop();
                    },
                    child: SizedBox.fromSize(
                      size: size,
                      child: Center(
                        child: SizedBox.fromSize(
                          size: f,
                          child: Stack(clipBehavior: Clip.none, children: [
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapUp: (d) => _tapAt(d.localPosition),
                                child: widget.image,
                              ),
                            ),
                            // Where each text is, for screen readers and to
                            // outline the chosen one; taps are decided above.
                            for (var a = 0; a < n; a++)
                              Positioned.fromRect(
                                rect: _rectOf(a, f),
                                child: Semantics(
                                  key: ValueKey('area-$a'),
                                  button: true,
                                  selected: a == i,
                                  label: widget.areas[a].label,
                                  onTap: () => select(a),
                                  child: IgnorePointer(
                                    child: a == i ? _ChosenBox(transform: transform) : const SizedBox.expand(),
                                  ),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
                if (i != null && callout != null)
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: transform,
                      builder: (context, child) => CustomSingleChildLayout(
                        delegate: _CalloutLayout(MatrixUtils.transformRect(transform.value, _rectOf(i, f).shift(_origin))),
                        child: child,
                      ),
                      child: _Callout(key: ValueKey('callout-$i'), child: callout(context, i)),
                    ),
                  ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Column(children: [
                    _ToolButton(icon: Icons.remove, tooltip: context.t('Zoom out'), onTap: () => _zoomAt(size.center(Offset.zero), 1 / 1.6)),
                    const SizedBox(height: 6),
                    _ToolButton(icon: Icons.fit_screen, tooltip: context.t('Whole photo'), onTap: showWhole),
                    const SizedBox(height: 6),
                    _ToolButton(icon: Icons.add, tooltip: context.t('Zoom in'), onTap: () => _zoomAt(size.center(Offset.zero), 1.6)),
                  ]),
                ),
              ]),
            ),
          );
        }),
      ),
      Material(
        color: theme.colorScheme.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (i == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    Icon(_missedAt == null ? Icons.touch_app_outlined : Icons.info_outline, color: theme.colorScheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        n == 0
                            ? context.t('No text found in this photo.')
                            : _missedAt != null
                                ? context.t('No text was recognized there. Tap right on the letters, or zoom in for small text.')
                                : context.t('Tap any text in the photo to see what it says.'),
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                  ]),
                )
              else ...[
                Row(children: [
                  Expanded(
                    child: Text(
                      context.t('Tap other text to read it.'),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                  IconButton(tooltip: context.t('Back to the whole photo'), onPressed: showWhole, icon: const Icon(Icons.fit_screen)),
                ]),
                ConstrainedBox(
                  // Room for the details, while the photo and its callout
                  // keep most of the screen.
                  constraints: BoxConstraints(
                      maxHeight: (MediaQuery.sizeOf(context).height * (callout == null ? .42 : .3)).clamp(160.0, 420.0)),
                  child: SingleChildScrollView(child: widget.areaBuilder(context, i)),
                ),
              ],
            ]),
          ),
        ),
      ),
    ]);
  }
}

/// The outline around the chosen text, a little larger than the text so the
/// line doesn't cover it. Line widths keep the same on-screen size at any
/// zoom.
class _ChosenBox extends StatelessWidget {
  const _ChosenBox({required this.transform});

  final TransformationController transform;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: transform,
      builder: (context, _) {
        final k = transform.value.getMaxScaleOnAxis();
        final pad = 5 / k;
        return Stack(clipBehavior: Clip.none, children: [
          const SizedBox.expand(),
          Positioned(
            left: -pad,
            top: -pad,
            right: -pad,
            bottom: -pad,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: PhotoExplorer._green.withValues(alpha: .16),
                border: Border.all(color: PhotoExplorer._green, width: 2.5 / k),
                borderRadius: BorderRadius.circular(6 / k),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .6), spreadRadius: 1.5 / k)],
              ),
            ),
          ),
        ]);
      },
    );
  }
}

/// The small reading card next to the chosen text.
class _Callout extends StatelessWidget {
  const _Callout({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: Material(
        color: theme.colorScheme.surface,
        elevation: 10,
        shadowColor: Colors.black,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: PhotoExplorer._green, width: 4))),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Puts the callout just below the chosen text, or above it when there is
/// more room there, kept inside the photo view. It only covers the text
/// itself when the view is too small for both.
class _CalloutLayout extends SingleChildLayoutDelegate {
  _CalloutLayout(this.anchor);

  /// The chosen text on screen.
  final Rect anchor;

  static const _margin = 10.0, _gap = 12.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final roomBelow = constraints.maxHeight - anchor.bottom - _gap - _margin;
    final roomAbove = anchor.top - _gap - _margin;
    return BoxConstraints(
      maxWidth: min(constraints.maxWidth - _margin * 2, 380),
      maxHeight: max(max(roomBelow, roomAbove), constraints.maxHeight * .4).clamp(0.0, constraints.maxHeight - _margin * 2),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final x = (anchor.center.dx - child.width / 2).clamp(_margin, max(_margin, size.width - child.width - _margin)).toDouble();
    final below = anchor.bottom + _gap, above = anchor.top - _gap - child.height;
    final fitsBelow = below + child.height <= size.height - _margin;
    final fitsAbove = above >= _margin;
    final double y;
    if (fitsBelow && (!fitsAbove || size.height - anchor.bottom >= anchor.top)) {
      y = below;
    } else if (fitsAbove) {
      y = above;
    } else {
      y = size.height - anchor.bottom >= anchor.top ? size.height - _margin - child.height : _margin;
    }
    return Offset(x, y.clamp(_margin, max(_margin, size.height - child.height - _margin)).toDouble());
  }

  @override
  bool shouldRelayout(_CalloutLayout oldDelegate) => oldDelegate.anchor != anchor;
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: .6),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 40, height: 40, child: Icon(icon, color: Colors.white, size: 20)),
        ),
      ),
    );
  }
}
