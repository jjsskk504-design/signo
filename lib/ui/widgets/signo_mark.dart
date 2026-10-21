import 'package:flutter/material.dart';

/// Signo's mark: a lime camera whose white lens, with a lime centre, ends
/// in a lens handle (seeing and recognising a sign). Drawn on its own tile
/// when [tile] is set. The same shapes as the Android splash icon
/// (android/app/src/main/res/drawable/splash_icon.xml), so the system
/// splash and the app's brand screen show it identically.
class SignoMark extends StatelessWidget {
  const SignoMark({super.key, this.size = 140, this.tile = true});

  /// The tile's side (or the mark's, without a tile).
  final double size;
  final bool tile;

  static const lime = Color(0xFFB9F64A);
  static const tileColor = Color(0xFF0F2117);
  static const tileEdge = Color(0xFF1F3A28);

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _MarkPainter(tile)),
      );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.tile);

  final bool tile;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    if (tile) {
      // The tile is 140 units with a 32 unit corner; the mark 96 in its middle.
      final rr = RRect.fromRectAndRadius(Offset.zero & Size.square(s), Radius.circular(s * 32 / 140));
      canvas.drawRRect(rr, Paint()..color = SignoMark.tileColor);
      canvas.drawRRect(
        rr.deflate(s * .75 / 140),
        Paint()
          ..color = SignoMark.tileEdge
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 1.5 / 140,
      );
      canvas.translate(s * 22 / 140, s * 22 / 140);
      canvas.scale(s * .96 / 140);
    } else {
      canvas.scale(s / 100);
    }
    // In the mark's own 100 unit square.
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final body = Path()
      ..moveTo(28, 32)
      ..lineTo(37, 32)
      ..lineTo(42, 22)
      ..lineTo(58, 22)
      ..lineTo(63, 32)
      ..lineTo(72, 32)
      ..arcToPoint(const Offset(82, 42), radius: const Radius.circular(10))
      ..lineTo(82, 70)
      ..arcToPoint(const Offset(72, 80), radius: const Radius.circular(10))
      ..lineTo(28, 80)
      ..arcToPoint(const Offset(18, 70), radius: const Radius.circular(10))
      ..lineTo(18, 42)
      ..arcToPoint(const Offset(28, 32), radius: const Radius.circular(10))
      ..close();
    canvas.drawPath(body, line(SignoMark.lime, 6));
    canvas.drawCircle(const Offset(50, 56), 13, line(Colors.white, 5));
    canvas.drawCircle(const Offset(50, 56), 6, Paint()..color = SignoMark.lime);
    canvas.drawLine(const Offset(60, 66), const Offset(72, 78), line(SignoMark.lime, 6));
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.tile != tile;
}
