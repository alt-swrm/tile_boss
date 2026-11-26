import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/album.dart';

/// Draws a resolved spread: album pages, spine, hidden print edges and
/// visible pocket windows, scaled to fit.
class SpreadSchematic extends StatelessWidget {
  const SpreadSchematic({super.key, required this.spread});

  final ResolvedSpread spread;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _SpreadPainter(
        spread: spread,
        album: const Color(0xFF3A3B3F),
        spine: const Color(0xFF26272A),
        window: scheme.primaryContainer,
        windowRight: scheme.tertiaryContainer,
        printEdge: Colors.white.withValues(alpha: 0.35),
        label: scheme.onPrimaryContainer,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _SpreadPainter extends CustomPainter {
  _SpreadPainter({
    required this.spread,
    required this.album,
    required this.spine,
    required this.window,
    required this.windowRight,
    required this.printEdge,
    required this.label,
  });

  final ResolvedSpread spread;
  final Color album, spine, window, windowRight, printEdge, label;

  /// Album material shown around the pockets, in mm.
  static const _marginMm = 12.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (spread.slots.isEmpty) return;

    var minX = 0.0, minY = 0.0;
    var maxX = spread.widthMm, maxY = spread.heightMm;
    for (final s in spread.slots) {
      minX = math.min(minX, s.print.x);
      minY = math.min(minY, s.print.y);
      maxX = math.max(maxX, s.print.x + s.print.width);
      maxY = math.max(maxY, s.print.y + s.print.height);
    }
    minX -= _marginMm;
    minY -= _marginMm;
    maxX += _marginMm;
    maxY += _marginMm;

    final scale = math.min(
      size.width / (maxX - minX),
      size.height / (maxY - minY),
    );
    final dx = (size.width - (maxX - minX) * scale) / 2 - minX * scale;
    final dy = (size.height - (maxY - minY) * scale) / 2 - minY * scale;
    Rect toPx(double x, double y, double w, double h) =>
        Rect.fromLTWH(dx + x * scale, dy + y * scale, w * scale, h * scale);
    Rect mm(RectMm r) => toPx(r.x, r.y, r.width, r.height);

    final albumRect = toPx(minX, minY, maxX - minX, maxY - minY);
    canvas.drawRRect(
      RRect.fromRectAndRadius(albumRect, Radius.circular(4 * scale)),
      Paint()..color = album,
    );

    final sp = spread.spine;
    if (sp != null) {
      final r = mm(sp);
      canvas.drawRect(
        Rect.fromLTRB(r.left, albumRect.top, r.right, albumRect.bottom),
        Paint()..color = spine,
      );
    }

    final edgePaint = Paint()
      ..color = printEdge
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final fontSize = (9 * scale).clamp(8.0, 14.0);

    for (final s in spread.slots) {
      canvas.drawRect(mm(s.print), edgePaint);
      final w = mm(s.window);
      canvas.drawRRect(
        RRect.fromRectAndRadius(w, const Radius.circular(2)),
        Paint()..color = s.page == PageSide.left ? window : windowRight,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '${s.id}\n${s.printLabel}',
          style: TextStyle(color: label, fontSize: fontSize, height: 1.2),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: w.width);
      if (tp.height < w.height) {
        tp.paint(canvas, w.center - Offset(tp.width / 2, tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(_SpreadPainter old) =>
      old.spread != spread || old.window != window || old.label != label;
}
