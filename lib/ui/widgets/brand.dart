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

/// A glowing curve in the accent colour, sweeping in from the left edge
/// and down toward the middle of the bottom, behind the home header.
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
          center: const Alignment(-1, -.6),
          radius: .9,
          colors: [color.withValues(alpha: .09), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    // The curve: in from the left edge near the top, sweeping down under
    // the mark and fading out toward the middle of the bottom.
    final path = Path()
      ..moveTo(-w * .01, h * .08)
      ..cubicTo(w * .06, h * .55, w * .2, h * .92, w * .5, h * 1.02);
    final shader = LinearGradient(
      colors: [color.withValues(alpha: .9), color.withValues(alpha: .55), color.withValues(alpha: 0)],
      stops: const [0, .45, 1],
    ).createShader(Rect.fromLTWH(0, 0, w * .5, h));
    canvas.drawPath(
      path,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.color != color;
}
