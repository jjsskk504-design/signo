import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kDoubleTapTimeout, kPrimaryButton, kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, KeyDownEvent;
import '../l10n/strings.dart';

import 'quality/frame_analyzer.dart' show NRect;
import 'region.dart';

/// One readable or meaningful area of a photo.
class PhotoArea {
  const PhotoArea(this.label, this.box);

  final String label;

  /// Normalized box in the photo.
  final NRect box;
}

/// What reading a dragged-out area found: an index into the areas to show
/// (see [PhotoExplorer.onRegion]), or nothing readable there.
typedef RegionReader = Future<int?> Function(NRect box);

/// Why a dragged-out area has no reading.
enum RegionTrouble {
  /// The photo itself: blurry, dark, the letters too small. Take or choose
  /// it again, or select more.
  quality,

  /// The photo is fine but no text could be read there for sure.
  unreadable,

  /// Reading failed (the connection, the server); trying again may work.
  failed,
}

/// Thrown by a [RegionReader] to say why there is no reading, with what to
/// tell the learner (an l10n key).
class RegionMessage implements Exception {
  const RegionMessage(this.key, this.trouble);

  final String key;
  final RegionTrouble trouble;

  @override
  String toString() => 'RegionMessage($key)';
}

/// Photo analysis (SCR-07-3, FR-OCR-13): the whole, unmarked photo. The
/// learner drags out the area to read (a finger, or the mouse with its left
/// button): the box follows the drag and is drawn in green, and when it is
/// let go only that part of the photo is read ([onRegion]). The reading
/// shows next to it ([calloutBuilder]) and below the photo ([areaBuilder]).
/// Nothing is chosen for them by tapping. Two fingers (or a trackpad, or
/// the mouse's other buttons) move and pinch the photo; a double tap and
/// the buttons zoom, so small text anywhere in it can be reached.
class PhotoExplorer extends StatefulWidget {
  const PhotoExplorer({
    super.key,
    required this.image,
    required this.imageSize,
    required this.areas,
    required this.areaBuilder,
    required this.onRegion,
    this.calloutBuilder,
    this.initial,
  });

  /// The photo, filling its box (it is laid out at its own aspect ratio).
  final Widget image;
  final Size imageSize;

  /// The areas a reading can show, by index; [onRegion] may add to them.
  /// Screen readers can also choose one directly, as they cannot drag.
  final List<PhotoArea> areas;

  /// Reads only the part of the photo in the box dragged out (0–1 of the
  /// photo): the index of the area to show, or null when nothing readable
  /// is there. An error says reading failed.
  final RegionReader onRegion;

  /// Details of the chosen area, below the photo.
  final Widget Function(BuildContext context, int index) areaBuilder;

  /// A short reading of the chosen area (what it says and means), shown on
  /// the photo next to it.
  final Widget Function(BuildContext context, int index)? calloutBuilder;

  /// Area chosen when the page opens (screen readers and tests); none by
  /// default, so the learner chooses.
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

/// Why there is no reading to show.
enum _Note { none, tooSmall, nothingFound, failed, message }

class PhotoExplorerState extends State<PhotoExplorer> with SingleTickerProviderStateMixin {
  final transform = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  Animation<Matrix4>? _tween;
  Size _stage = Size.zero;
  int? _active;

  /// The box the reading is of (the area dragged out, or a screen reader's
  /// choice), 0–1 of the photo.
  NRect? _box;

  /// The drag under way, in the stage's unzoomed coordinates.
  int? _dragPointer;
  Offset? _dragFrom, _dragTo;
  bool _dragMoved = false;

  /// Pointers down on the photo; with two or more (or the mouse's other
  /// buttons, or a trackpad) the photo moves instead of a box being drawn.
  final _pointers = <int>{};
  bool _panning = false;

  /// A reading under way; a newer drag supersedes it.
  int _reading = 0;
  bool _busy = false;
  _Note _note = _Note.none;

  /// The reader's own message, for [_Note.message].
  RegionMessage? _message;

  /// The last area asked about, to try again after a failure.
  NRect? _lastBox;

  /// The reading has gone on longer than usual: said so, with a way out.
  bool _slow = false;
  Timer? _slowTimer;

  /// How long a reading goes before it is said to be slow.
  static const slowAfter = Duration(seconds: 10);

  /// The areas read so far, oldest first, to look at again.
  final _history = <({int index, NRect box})>[];

  bool _userMoved = false;
  // Double-tap is detected from raw pointers so it doesn't wait on taps.
  Duration? _lastUpTime;
  Offset? _lastUpAt;

  int? get active => _active;

  /// The box of the current reading, 0–1 of the photo.
  NRect? get selection => _box;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final t = _tween;
      if (t != null) transform.value = t.value;
    });
    final i = widget.initial;
    if (i != null && i >= 0 && i < widget.areas.length) {
      _active = i;
      _box = widget.areas[i].box;
    }
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _anim.dispose();
    transform.dispose();
    super.dispose();
  }

  Size get _fitted {
    final s = min(_stage.width / widget.imageSize.width, _stage.height / widget.imageSize.height);
    return widget.imageSize * s;
  }

  Offset get _origin => Offset((_stage.width - _fitted.width) / 2, (_stage.height - _fitted.height) / 2);

  double get _zoom => transform.value.getMaxScaleOnAxis();

  /// Scale [k] and translation [t], kept so the photo's box covers the stage.
  Matrix4 _matrix(double k, Offset t) {
    final x = t.dx.clamp(_stage.width * (1 - k), 0.0), y = t.dy.clamp(_stage.height * (1 - k), 0.0);
    return Matrix4(k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, x, y, 0, 1);
  }

  Matrix4 _targetFor(NRect b) {
    final f = _fitted;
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

  /// Shows area [i]'s reading (a screen reader's choice, or a test's).
  void select(int i) {
    _reading++;
    setState(() {
      _active = i;
      _box = widget.areas[i].box;
      _busy = false;
      _note = _Note.none;
      _userMoved = false;
    });
    _animateTo(_targetFor(_box!));
  }

  /// Shows an area read before again.
  void _reopen(({int index, NRect box}) h) {
    _reading++;
    setState(() {
      _active = h.index;
      _box = h.box;
      _busy = false;
      _note = _Note.none;
      _userMoved = false;
    });
    _animateTo(_targetFor(h.box));
  }

  /// Back to the whole photo, nothing chosen.
  void showWhole() {
    _reading++;
    setState(() {
      _active = null;
      _box = null;
      _busy = false;
      _note = _Note.none;
      _userMoved = true;
      _cancelDrag();
    });
    _animateTo(Matrix4.identity());
  }

  void _zoomAt(Offset p, double factor) {
    _userMoved = true;
    final k = _zoom;
    final k2 = (k * factor).clamp(1.0, PhotoExplorer.maxZoom);
    final scene = transform.toScene(p);
    _animateTo(_matrix(k2, p - scene * k2));
  }

  // ---- The drag that chooses the area ----

  void _cancelDrag() {
    _dragPointer = null;
    _dragFrom = _dragTo = null;
    _dragMoved = false;
  }

  void _onDown(PointerDownEvent e) {
    _pointers.add(e.pointer);
    final otherButton = e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryButton;
    if (_pointers.length > 1 || otherButton) {
      // Two fingers (or another mouse button): move the photo; no box.
      setState(() {
        _panning = true;
        _cancelDrag();
      });
      return;
    }
    _anim.stop();
    setState(() {
      _panning = false;
      _dragPointer = e.pointer;
      _dragFrom = _dragTo = e.localPosition;
      _dragMoved = false;
    });
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _dragPointer || _dragFrom == null) return;
    final moved = _dragMoved || (e.localPosition - _dragFrom!).distance * _zoom > kTouchSlop;
    setState(() {
      _dragTo = e.localPosition;
      _dragMoved = moved;
    });
  }

  void _onUp(PointerUpEvent e) {
    _pointers.remove(e.pointer);
    if (e.pointer == _dragPointer) {
      final from = _dragFrom, to = e.localPosition, moved = _dragMoved;
      setState(_cancelDrag);
      if (from != null && moved) {
        _finish(from, to);
      } else {
        _maybeDoubleTap(e);
      }
    }
    if (_pointers.isEmpty && _panning) setState(() => _panning = false);
  }

  void _onCancel(PointerCancelEvent e) {
    _pointers.remove(e.pointer);
    // A drag the system took away: the box chosen before stays.
    if (e.pointer == _dragPointer) setState(_cancelDrag);
    if (_pointers.isEmpty && _panning) setState(() => _panning = false);
  }

  void _maybeDoubleTap(PointerUpEvent e) {
    final t = e.timeStamp, at = _lastUpAt;
    // In screen terms, so a double tap works at any zoom.
    final screen = MatrixUtils.transformPoint(transform.value, e.localPosition);
    if (_lastUpTime != null && at != null && t - _lastUpTime! < kDoubleTapTimeout && (screen - at).distance < 30) {
      _lastUpTime = null;
      if (_zoom > 1.3) {
        _userMoved = true;
        _animateTo(Matrix4.identity());
      } else {
        _zoomAt(screen, 2.5);
      }
    } else {
      _lastUpTime = t;
      _lastUpAt = screen;
    }
  }

  /// The drag ended: read the area it covers. While an area is being read,
  /// a new one isn't asked for (no second request at once); the learner may
  /// cancel the reading first.
  Future<void> _finish(Offset from, Offset to) async {
    if (_busy) return;
    final box = selectionBox(from, to, _fitted, _origin);
    if (tooSmall(box, _fitted, _zoom)) {
      _reading++;
      setState(() {
        _active = null;
        _box = null;
        _busy = false;
        _note = _Note.tooSmall;
      });
      return;
    }
    await _read(box);
  }

  /// Stops waiting for the reading under way; its answer, if it comes, is
  /// set aside.
  void _cancelReading() {
    _reading++;
    _slowTimer?.cancel();
    setState(() {
      _busy = false;
      _slow = false;
      _box = null;
      _note = _Note.none;
    });
  }

  /// Reads [box], showing it is being read, and says so when it takes long.
  Future<void> _read(NRect box) async {
    final reading = ++_reading;
    _lastBox = box;
    _slowTimer?.cancel();
    _slowTimer = Timer(slowAfter, () {
      if (mounted && reading == _reading && _busy) setState(() => _slow = true);
    });
    setState(() {
      _active = null;
      _box = box;
      _busy = true;
      _slow = false;
      _note = _Note.none;
    });
    int? found;
    var failed = false;
    RegionMessage? message;
    try {
      found = await widget.onRegion(box);
    } on RegionMessage catch (m) {
      message = m;
    } catch (e) {
      debugPrint('Reading the selected area failed: $e');
      failed = true;
    }
    // Going back to the whole photo, or cancelling, wins.
    if (!mounted || reading != _reading) return;
    _slowTimer?.cancel();
    // The page may have just added the area (shown once it rebuilds).
    final ok = found != null && found >= 0;
    setState(() {
      _busy = false;
      _slow = false;
      _active = ok ? found : null;
      _message = message;
      _note = ok ? _Note.none : (message != null ? _Note.message : (failed ? _Note.failed : _Note.nothingFound));
      if (!ok) _box = null;
      if (ok) {
        _history.removeWhere((h) => h.index == found);
        _history.add((index: found!, box: box));
      }
      _userMoved = false;
    });
    if (ok) _animateTo(_targetFor(box));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    // Esc drops a drag under way, keeping the box chosen before.
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape && _dragPointer != null) {
      setState(_cancelDrag);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Rect _rectOf(NRect b, Size f) => Rect.fromLTWH(b.left * f.width, b.top * f.height, b.width * f.width, b.height * f.height);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = widget.areas.length;
    final i = _active != null && _active! < n ? _active : null;
    final callout = widget.calloutBuilder;
    final from = _dragFrom, to = _dragTo;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(children: [
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final size = c.biggest;
            if (size != _stage) {
              final first = _stage == Size.zero;
              _stage = size;
              // Keep the chosen area framed when the panel below changes height
              // (its reading opening under the photo): on the way there too.
              // Only a reading shown: an area still being read leaves the view
              // where the learner had it.
              if (_box != null && _active != null && (first || !_userMoved)) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || _box == null || _active == null) return;
                  _anim.isAnimating ? _animateTo(_targetFor(_box!)) : transform.value = _targetFor(_box!);
                });
              }
            }
            final f = _fitted;
            final dragging = from != null && to != null && _dragMoved ? selectionBox(from, to, f, _origin) : null;
            final shown = dragging ?? _box;
            return ClipRect(
              child: ColoredBox(
                color: const Color(0xFF0B0B0B),
                child: Stack(children: [
                  InteractiveViewer(
                    transformationController: transform,
                    minScale: 1,
                    maxScale: PhotoExplorer.maxZoom,
                    // One finger draws the box; the photo moves with two.
                    panEnabled: _panning,
                    onInteractionStart: (_) {
                      if (_panning) {
                        _userMoved = true;
                        _anim.stop();
                      }
                    },
                    child: Listener(
                      key: const ValueKey('photo-drag'),
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _onDown,
                      onPointerMove: _onMove,
                      onPointerUp: _onUp,
                      onPointerCancel: _onCancel,
                      onPointerPanZoomStart: (_) => setState(() {
                        _panning = true;
                        _cancelDrag();
                      }),
                      onPointerPanZoomEnd: (_) => setState(() => _panning = false),
                      child: SizedBox.fromSize(
                        size: size,
                        child: Stack(children: [
                          Positioned.fromRect(
                            rect: _origin & f,
                            child: Stack(clipBehavior: Clip.none, children: [
                              Positioned.fill(child: widget.image),
                              // Each area, for screen readers, which cannot
                              // drag; drawn nothing.
                              for (var a = 0; a < n; a++)
                                Positioned.fromRect(
                                  rect: _rectOf(widget.areas[a].box, f),
                                  child: Semantics(
                                    key: ValueKey('area-$a'),
                                    button: true,
                                    selected: a == i,
                                    label: widget.areas[a].label,
                                    onTap: () => select(a),
                                    child: const IgnorePointer(child: SizedBox.expand()),
                                  ),
                                ),
                              if (shown != null)
                                Positioned.fromRect(
                                  key: ValueKey(dragging != null ? 'selection-drag' : 'selection'),
                                  rect: _rectOf(shown, f),
                                  child: IgnorePointer(child: _ChosenBox(transform: transform)),
                                ),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  if (i != null && callout != null && _box != null)
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: transform,
                        builder: (context, child) => CustomSingleChildLayout(
                          delegate: _CalloutLayout(MatrixUtils.transformRect(transform.value, _rectOf(_box!, f).shift(_origin))),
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
                // The areas read so far, to look at again.
                if (_history.isNotEmpty)
                  SizedBox(
                    key: const ValueKey('photo-history'),
                    height: 40,
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      for (final (k, h) in _history.indexed)
                        if (h.index < n)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              key: ValueKey('photo-history-${h.index}'),
                              selected: h.index == i,
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              label: Text('${k + 1}. ${_short(widget.areas[h.index].label)}'),
                              onSelected: (_) => _reopen(h),
                            ),
                          ),
                    ]),
                  ),
                if (_busy)
                  Padding(
                    key: const ValueKey('photo-reading'),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: theme.colorScheme.primary)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(context.t('Reading the selected area…'), style: theme.textTheme.bodyLarge)),
                      TextButton(key: const ValueKey('photo-reading-cancel'), onPressed: _cancelReading, child: Text(context.t('Cancel'))),
                    ]),
                  ),
                if (_busy && _slow)
                  Padding(
                    key: const ValueKey('photo-reading-slow'),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(context.t('This is taking longer than usual. You can wait, or cancel and try again.'),
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  )
                else if (i == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      Icon(
                        switch (_note) {
                          _Note.none => Icons.highlight_alt_rounded,
                          _Note.tooSmall => Icons.photo_size_select_large_rounded,
                          _Note.message when _message!.trouble == RegionTrouble.quality => Icons.photo_camera_rounded,
                          _Note.failed || _Note.message when _message?.trouble == RegionTrouble.failed => Icons.cloud_off_rounded,
                          _ => Icons.info_outline,
                        },
                        color: _note == _Note.none ? theme.colorScheme.primary : theme.colorScheme.error,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.t(switch (_note) {
                            _Note.none => 'Drag over the text you want to analyze.',
                            _Note.tooSmall => 'That area is too small. Drag over the text again.',
                            _Note.nothingFound => 'No text found in that area. Drag over the text again.',
                            _Note.failed => "Couldn't read that area. Try again.",
                            _Note.message => _message!.key,
                          }),
                          key: const ValueKey('photo-hint'),
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                      // A failure that may pass: ask about the same area again.
                      if (_lastBox != null && (_note == _Note.failed || (_note == _Note.message && _message?.trouble == RegionTrouble.failed)))
                        TextButton(key: const ValueKey('photo-retry'), onPressed: () => _read(_lastBox!), child: Text(context.t('Try again'))),
                    ]),
                  )
                else ...[
                  Row(children: [
                    Expanded(
                      child: Text(
                        context.t('Drag over other text to read it.'),
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                    TextButton.icon(
                      key: const ValueKey('selection-clear'),
                      onPressed: showWhole,
                      icon: const Icon(Icons.deselect_rounded, size: 18),
                      label: Text(context.t('Clear selection')),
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
      ]),
    );
  }
}

/// [label] cut to fit a small chip.
String _short(String label) => label.characters.length <= 12 ? label : '${label.characters.take(11)}…';

/// The outline of the chosen area: green, on a light green wash, a little
/// larger than the area so the line doesn't cover its letters. Line widths
/// keep the same on-screen size at any zoom.
class _ChosenBox extends StatelessWidget {
  const _ChosenBox({required this.transform});

  final TransformationController transform;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: transform,
      builder: (context, _) {
        final k = transform.value.getMaxScaleOnAxis();
        final pad = 3 / k;
        return Stack(clipBehavior: Clip.none, children: [
          const SizedBox.expand(),
          Positioned(
            left: -pad,
            top: -pad,
            right: -pad,
            bottom: -pad,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: PhotoExplorer._green.withValues(alpha: .18),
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

/// The small reading card next to the chosen area.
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

/// Puts the callout just below the chosen area, or above it when there is
/// more room there, kept inside the photo view. It only covers the area
/// itself when the view is too small for both.
class _CalloutLayout extends SingleChildLayoutDelegate {
  _CalloutLayout(this.anchor);

  /// The chosen area on screen.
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
