import 'package:flutter/material.dart';

/// App mark: one picture split into four rounded tiles with gaps.
class TileLogo extends StatelessWidget {
  const TileLogo({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final gap = s * 0.09;
    final shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF5FC9A8), Color(0xFF5B7BE0), Color(0xFFE88A9A)],
    ).createShader(Offset.zero & size);
    final paint = Paint()..shader = shader;
    // Mirrors the reference album: tall tile left, two short tiles right.
    final w1 = s * 0.42;
    final tiles = [
      Rect.fromLTWH(0, 0, w1, s),
      Rect.fromLTWH(w1 + gap, 0, s - w1 - gap, (s - gap) / 2),
      Rect.fromLTWH(w1 + gap, (s + gap) / 2, s - w1 - gap, (s - gap) / 2),
    ];
    for (final r in tiles) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(s * 0.12)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}
