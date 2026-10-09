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

/// Photo analysis (SCR-07-3, FR-OCR-13): the whole photo with every found area
/// numbered. Tapping an area (on the photo or in the chip row) zooms to it
/// and shows [areaBuilder] for just that area; another tap reads another
/// area. The photo can be pinched, dragged, double-tapped and zoomed with
/// the buttons, so any part of it can be explored, not only one close-up.
class PhotoExplorer extends StatefulWidget {
  const PhotoExplorer({
    super.key,
    required this.image,
    required this.imageSize,
    required this.areas,
    required this.areaBuilder,
    this.initial,
  });

  /// The photo, filling its box (it is laid out at its own aspect ratio).
  final Widget image;
  final Size imageSize;
  final List<PhotoArea> areas;
  final Widget Function(BuildContext context, int index) areaBuilder;

  /// Area chosen when the page opens.
  final int? initial;

  static const maxZoom = 8.0;
  static const _green = Color(0xFF3CD43C);

  /// The zoom that frames [box] in [stage] when the whole photo is shown at
  /// [fitted] size: the area takes up to 70 % of the width or 55 % of the
  /// height, never less than the whole photo and at most 6×.
  static double zoomFor(NRect box, Size fitted, Size stage) {
    if (box.width <= 0 || box.height <= 0) return 1;
    return min(stage.width * .7 / (box.width * fitted.width), stage.height * .55 / (box.height * fitted.height))
        .clamp(1.0, 6.0);
  }

  @override
  State<PhotoExplorer> createState() => PhotoExplorerState();
}

class PhotoExplorerState extends State<PhotoExplorer> with SingleTickerProviderStateMixin {
  final transform = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  final _chipScroll = ScrollController();
  Animation<Matrix4>? _tween;
  Size _stage = Size.zero;
  int? _active;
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
    _chipScroll.dispose();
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
    final k = PhotoExplorer.zoomFor(b, f, _stage);
    final c = _origin + Offset((b.left + b.width / 2) * f.width, (b.top + b.height / 2) * f.height);
    return _matrix(k, Offset(_stage.width / 2 - c.dx * k, _stage.height / 2 - c.dy * k));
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
      _userMoved = false;
    });
    _animateTo(_targetFor(i));
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealChip(i));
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

  final _chipKeys = <int, GlobalKey>{};

  void _revealChip(int i) {
    final ctx = _chipKeys[i]?.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, alignment: .5, duration: const Duration(milliseconds: 200));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = widget.areas.length;
    final i = _active;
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
                            Positioned.fill(child: widget.image),
                            for (var a = 0; a < n; a++)
                              Positioned(
                                left: widget.areas[a].box.left * f.width,
                                top: widget.areas[a].box.top * f.height,
                                width: widget.areas[a].box.width * f.width,
                                height: widget.areas[a].box.height * f.height,
                                child: _AreaBox(
                                  key: ValueKey('area-$a'),
                                  number: a + 1,
                                  label: widget.areas[a].label,
                                  active: a == i,
                                  dimmed: i != null && a != i,
                                  transform: transform,
                                  onTap: () => select(a),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    ),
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
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    n == 0 ? context.t('No text found in this photo.') : context.t('Tap a numbered area, or pinch and drag to explore the photo.'),
                    style: theme.textTheme.bodyMedium,
                  ),
                )
              else ...[
                Row(children: [
                  _Number(i + 1, active: true),
                  const SizedBox(width: 8),
                  Text('${i + 1} / $n', style: theme.textTheme.bodySmall),
                  const Spacer(),
                  IconButton(
                    tooltip: context.t('Previous area'),
                    onPressed: i > 0 ? () => select(i - 1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: context.t('Next area'),
                    onPressed: i < n - 1 ? () => select(i + 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                  IconButton(tooltip: context.t('Back to the whole photo'), onPressed: showWhole, icon: const Icon(Icons.fit_screen)),
                ]),
                ConstrainedBox(
                  // Room for the reading and its word breakdown, while the
                  // photo keeps at least about half of the screen.
                  constraints: BoxConstraints(maxHeight: (MediaQuery.sizeOf(context).height * .42).clamp(220.0, 420.0)),
                  child: SingleChildScrollView(child: widget.areaBuilder(context, i)),
                ),
              ],
              if (n > 0) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    controller: _chipScroll,
                    scrollDirection: Axis.horizontal,
                    itemCount: n,
                    separatorBuilder: (context, index) => const SizedBox(width: 6),
                    itemBuilder: (context, a) => ChoiceChip(
                      key: _chipKeys.putIfAbsent(a, GlobalKey.new),
                      avatar: _Number(a + 1, active: a == i, small: true),
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Text(widget.areas[a].label, overflow: TextOverflow.ellipsis),
                      ),
                      selected: a == i,
                      showCheckmark: false,
                      onSelected: (_) => select(a),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
    ]);
  }
}

/// A found area: a box and its number. Line widths and the badge keep the
/// same on-screen size at any zoom.
class _AreaBox extends StatelessWidget {
  const _AreaBox({
    super.key,
    required this.number,
    required this.label,
    required this.active,
    required this.dimmed,
    required this.transform,
    required this.onTap,
  });

  final int number;
  final String label;
  final bool active, dimmed;
  final TransformationController transform;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: '$number. $label',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedBuilder(
          animation: transform,
          builder: (context, _) {
            final k = transform.value.getMaxScaleOnAxis();
            return Opacity(
              opacity: dimmed ? .55 : 1,
              child: Container(
                decoration: BoxDecoration(
                  color: active ? PhotoExplorer._green.withValues(alpha: .16) : Colors.white.withValues(alpha: .06),
                  border: Border.all(color: active ? PhotoExplorer._green : Colors.white, width: (active ? 2.5 : 2) / k),
                  borderRadius: BorderRadius.circular(6 / k),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .6), spreadRadius: 1.5 / k)],
                ),
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned(
                    left: -9 / k,
                    top: -9 / k,
                    child: Transform.scale(
                      scale: 1 / k,
                      alignment: Alignment.topLeft,
                      child: _Number(number, active: active),
                    ),
                  ),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Number extends StatelessWidget {
  const _Number(this.n, {required this.active, this.small = false});

  final int n;
  final bool active, small;

  @override
  Widget build(BuildContext context) {
    final size = small ? 18.0 : 22.0;
    return Container(
      constraints: BoxConstraints(minWidth: size),
      height: size,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? PhotoExplorer._green : const Color(0xFF111111),
        borderRadius: BorderRadius.circular(size / 2),
        border: Border.all(color: active ? const Color(0xFF04210A) : Colors.white, width: 1.5),
      ),
      child: Text(
        '$n',
        style: TextStyle(
          color: active ? const Color(0xFF04210A) : Colors.white,
          fontSize: small ? 10 : 12,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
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
