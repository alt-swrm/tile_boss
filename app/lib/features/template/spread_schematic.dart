import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/album.dart';
import '../../core/state.dart';

/// Draws a resolved spread: album pages, spine, hidden print edges and
/// visible pocket windows, scaled to fit. With [photo], each window shows
/// the part of the photo its print will carry.
class SpreadSchematic extends StatelessWidget {
  const SpreadSchematic({super.key, required this.spread, this.photo});

  final ResolvedSpread spread;
  final PlacedPhoto? photo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _SpreadPainter(
        spread: spread,
        photo: photo,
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
    required this.photo,
    required this.album,
    required this.spine,
    required this.window,
    required this.windowRight,
    required this.printEdge,
    required this.label,
  });

  final ResolvedSpread spread;
  final PlacedPhoto? photo;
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

    final photo = this.photo;
    final mappingById = {
      for (final m in photo?.mappings ?? const <TileMapping>[]) m.slotId: m,
    };

    for (final s in spread.slots) {
      canvas.drawRect(mm(s.print), edgePaint);
      final mapping = mappingById[s.id];
      if (photo != null && mapping != null) {
        _drawPhoto(canvas, photo, mapping, mm(s.window), dx, dy, scale);
        continue;
      }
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

  /// Draw the photo into one window: image space is shifted so the
  /// mapping's image-space window lands on its spread window.
  void _drawPhoto(
    Canvas canvas,
    PlacedPhoto photo,
    TileMapping m,
    Rect windowPx,
    double dx,
    double dy,
    double scale,
  ) {
    final p = photo.placement;
    final img = photo.photo.preview;
    final ox = m.windowSpread.x - m.windowImage.x;
    final oy = m.windowSpread.y - m.windowImage.y;
    canvas.save();
    canvas.clipRect(windowPx);
    canvas.translate(
      dx + (p.centerXMm + ox) * scale,
      dy + (p.centerYMm + oy) * scale,
    );
    canvas.rotate(p.rotationDeg * math.pi / 180);
    canvas.scale(
      p.mmPerPx * scale * photo.photo.source.width / img.width,
      p.mmPerPx * scale * photo.photo.source.height / img.height,
    );
    canvas.drawImage(
      img,
      Offset(-img.width / 2, -img.height / 2),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpreadPainter old) =>
      old.spread != spread ||
      old.photo != photo ||
      old.window != window ||
      old.label != label;
}
