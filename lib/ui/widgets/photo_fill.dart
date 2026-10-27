import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../../models/sign_photo.dart';
import '../../scan/quality/frame_analyzer.dart' show NRect;
import 'photo_image.dart';

/// A sign photo filling a frame of any shape: the whole photo, sharp and as
/// large as fits inside [padding], and behind it a soft dark blur of the
/// same photo over the whole frame instead of empty bars (or, for a flat
/// sign, its own plain colour: [SignPhoto.edge]). With [fill], the photo is
/// cropped along one side to fill the room as far as it can while keeping
/// readable areas ([keep]) and at least [minShown] of it in view (inside
/// the room with [clip]).
class PhotoFill extends StatelessWidget {
  const PhotoFill({
    super.key,
    required this.photo,
    this.padding = EdgeInsets.zero,
    this.radius = 0,
    this.fill = false,
    this.minShown = defaultMinShown,
    this.keep,
    this.clip = false,
  });

  final SignPhoto photo;
  final EdgeInsets padding;
  final double radius;
  final bool fill;

  /// [fill] crops a photo only while at least this share of its width (or
  /// height) stays in view.
  final double minShown;

  /// Sets of readable areas [fill] keeps in view, most wanted first: the
  /// first set that fits a crop filling the room is kept; when none does,
  /// the photo is cropped less to keep the last one. Null for one set of
  /// all the photo's areas.
  final List<List<NRect>>? keep;

  /// Keeps the photo inside the room left by [padding] where [fill] crops
  /// it past the room, off the controls around it.
  final bool clip;

  static const defaultMinShown = .65;

  /// Room kept around the readable areas when [fill] crops, as a share of
  /// the photo.
  static const _areaMargin = .02;

  /// Where the sharp photo goes in a frame of [size]: inside [padding], and
  /// with [fill] reaching past the room's edges where it is cropped.
  static Rect place(
    SignPhoto photo,
    Size size, {
    EdgeInsets padding = EdgeInsets.zero,
    bool fill = false,
    double minShown = defaultMinShown,
    List<List<NRect>>? keep,
  }) {
    final room = padding.deflateRect(Offset.zero & size);
    final aspect = photo.width / photo.height;
    final wide = aspect > room.size.aspectRatio;
    // The share of the photo's width (when wide) or height kept in view, and
    // where that part starts.
    var shown = 1.0, start = 0.0;
    if (fill && !room.isEmpty) {
      final cover = wide ? room.size.aspectRatio / aspect : aspect / room.size.aspectRatio;
      final crop = math.max(cover, minShown);
      var low = 1.0, high = 0.0;
      final sets = keep ?? [[for (final area in photo.areas) area.box]];
      for (final set in sets.where((s) => s.isNotEmpty)) {
        low = 1.0;
        high = 0.0;
        for (final box in set) {
          low = math.min(low, wide ? box.left : box.top);
          high = math.max(high, wide ? box.right : box.bottom);
        }
        low = math.max(0, low - _areaMargin);
        high = math.min(1, high + _areaMargin);
        if (high - low <= crop) break;
      }
      shown = math.min(1.0, math.max(crop, high - low));
      start = (1 - shown) / 2;
      if (high > low) {
        final first = math.max(0.0, high - shown);
        start = start.clamp(first, math.max(first, math.min(1 - shown, low)));
      }
    }
    if (wide) {
      final width = room.width / shown, height = width / aspect;
      return Rect.fromLTWH(room.left - start * width, room.center.dy - height / 2, width, height);
    }
    final height = room.height / shown, width = height * aspect;
    return Rect.fromLTWH(room.center.dx - width / 2, room.top - start * height, width, height);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final rect = place(photo, box.biggest, padding: padding, fill: fill, minShown: minShown, keep: keep);
      final edge = photo.edge;
      final sharp = Positioned.fromRect(
        rect: rect,
        child: DecoratedBox(
          // A flat sign runs on into its colour, with no edge to show.
          decoration: BoxDecoration(boxShadow: [if (edge == null) const BoxShadow(color: Color(0x66000000), blurRadius: 18)]),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: PhotoImage(photo, fit: BoxFit.fill, semanticLabel: context.t('Korean sign photo')),
          ),
        ),
      );
      return Stack(fit: StackFit.expand, children: [
        if (edge != null)
          ColoredBox(color: Color(edge))
        else ...[
          ExcludeSemantics(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 96),
            ),
          ),
          const ColoredBox(color: Color(0x59000000)),
        ],
        // Cropped to fill a room, the photo stays inside it, off the
        // controls around it.
        if (clip && padding != EdgeInsets.zero)
          Positioned.fill(child: ClipRect(clipper: _RoomClip(padding), child: Stack(children: [sharp])))
        else
          sharp,
      ]);
    });
  }
}

/// The room inside [padding], where a photo cropped to fill it is clipped.
class _RoomClip extends CustomClipper<Rect> {
  const _RoomClip(this.padding);

  final EdgeInsets padding;

  @override
  Rect getClip(Size size) => padding.deflateRect(Offset.zero & size);

  @override
  bool shouldReclip(_RoomClip old) => old.padding != padding;
}
