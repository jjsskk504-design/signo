import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The app's mark: a camera inside the four corners of a scan frame, in the
/// accent colour, as on the home header.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 52});

  final double size;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _FramePainter(accent),
        child: Center(child: Icon(Icons.photo_camera_outlined, size: size * .5, color: accent)),
      ),
    );
  }
}

/// The scan frame's four rounded corners.
class _FramePainter extends CustomPainter {
  _FramePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * .075
      ..strokeCap = StrokeCap.round;
    final inset = paint.strokeWidth / 2, arm = s * .26, r = s * .14;
    final box = Rect.fromLTWH(inset, inset, s - 2 * inset, s - 2 * inset);
    for (var q = 0; q < 4; q++) {
      canvas.save();
      canvas.translate(s / 2, s / 2);
      canvas.rotate(q * math.pi / 2);
      canvas.translate(-s / 2, -s / 2);
      final path = Path()
        ..moveTo(box.left, box.top + arm)
        ..lineTo(box.left, box.top + r)
        ..arcToPoint(Offset(box.left + r, box.top), radius: Radius.circular(r))
        ..lineTo(box.left + arm, box.top);
      canvas.drawPath(path, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.color != color;
}

/// A glowing curve in the accent colour, rising from the middle of the
/// bottom edge to the top right corner, behind the home header.
class HeaderGlow extends StatelessWidget {
  const HeaderGlow({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return IgnorePointer(child: CustomPaint(painter: _GlowPainter(accent), size: Size.infinite));
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // A faint lime glow in the top left corner.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.topLeft,
          radius: 1.1,
          colors: [color.withValues(alpha: .10), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    // The beam: from beyond the left edge down to the right, brightest in
    // its middle and fading at both ends.
    final from = Offset(-w * .02, h * .05), to = Offset(w * .3, h * 1.05);
    final shader = LinearGradient(
      colors: [color.withValues(alpha: 0), color.withValues(alpha: .55), color.withValues(alpha: 0)],
      stops: const [0, .45, 1],
    ).createShader(Rect.fromPoints(from, to));
    final beam = Path()
      ..moveTo(from.dx, from.dy)
      ..lineTo(to.dx, to.dy);
    canvas.drawPath(
      beam,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawPath(
      beam,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.color != color;
}
