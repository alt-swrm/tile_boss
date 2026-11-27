import 'dart:math' as math;
import 'dart:ui';

import 'album.dart';

/// Maps spread millimetres to canvas pixels: the spread (including hidden
/// print edges and some album margin) is scaled to fit [size] and centred.
class SpreadViewport {
  factory SpreadViewport(
    Size size,
    ResolvedSpread spread, {
    double marginMm = 12,
  }) {
    final bounds = _bounds(spread, marginMm);
    final scale = math.max(
      1e-6,
      math.min(size.width / bounds.width, size.height / bounds.height),
    );
    final dx = (size.width - bounds.width * scale) / 2 - bounds.left * scale;
    final dy = (size.height - bounds.height * scale) / 2 - bounds.top * scale;
    return SpreadViewport._(spread, bounds, scale, dx, dy);
  }

  SpreadViewport._(this.spread, this.boundsMm, this.scale, this.dx, this.dy);

  /// Album area: prints plus [marginMm] around them.
  static Rect _bounds(ResolvedSpread spread, double marginMm) {
    var minX = 0.0, minY = 0.0;
    var maxX = spread.widthMm, maxY = spread.heightMm;
    for (final s in spread.slots) {
      minX = math.min(minX, s.print.x);
      minY = math.min(minY, s.print.y);
      maxX = math.max(maxX, s.print.x + s.print.width);
      maxY = math.max(maxY, s.print.y + s.print.height);
    }
    return Rect.fromLTRB(
      minX - marginMm,
      minY - marginMm,
      maxX + marginMm,
      maxY + marginMm,
    );
  }

  /// [next] drawn at this viewport's scale, where [next]'s coordinates are
  /// this spread's shifted by [shiftMm]: what didn't move stays still on
  /// screen while a drag reshapes (and re-normalises) the spread.
  SpreadViewport follow(
    ResolvedSpread next,
    Offset shiftMm, {
    double marginMm = 12,
  }) => SpreadViewport._(
    next,
    _bounds(next, marginMm),
    scale,
    dx - shiftMm.dx * scale,
    dy - shiftMm.dy * scale,
  );

  final ResolvedSpread spread;

  /// Album area drawn, in mm.
  final Rect boundsMm;

  /// Pixels per mm.
  final double scale;
  final double dx, dy;

  Offset toPx(double x, double y) => Offset(dx + x * scale, dy + y * scale);

  Rect rectPx(RectMm r) => Rect.fromLTWH(
    dx + r.x * scale,
    dy + r.y * scale,
    r.width * scale,
    r.height * scale,
  );

  Rect get albumPx => Rect.fromLTRB(
    dx + boundsMm.left * scale,
    dy + boundsMm.top * scale,
    dx + boundsMm.right * scale,
    dy + boundsMm.bottom * scale,
  );

  Offset toMm(Offset px) => Offset((px.dx - dx) / scale, (px.dy - dy) / scale);

  /// The pocket whose visible window contains [px].
  ResolvedSlot? slotAt(Offset px) {
    final p = toMm(px);
    for (final s in spread.slots) {
      final w = s.window;
      if (p.dx >= w.x &&
          p.dx <= w.x + w.width &&
          p.dy >= w.y &&
          p.dy <= w.y + w.height) {
        return s;
      }
    }
    return null;
  }
}

/// Dart mirror of the Rust placement maths (`compose::Placement`), for
/// interactive editing without a round trip per frame.
abstract final class PlacementMath {
  static (double, double) sourceToMm(
    Placement p,
    double w,
    double h,
    double u,
    double v,
  ) {
    final r = p.rotationDeg * math.pi / 180;
    final (s, c) = (math.sin(r), math.cos(r));
    final a = (u - w / 2) * p.mmPerPx;
    final b = (v - h / 2) * p.mmPerPx;
    return (p.centerXMm + a * c - b * s, p.centerYMm + a * s + b * c);
  }

  static Placement translate(Placement p, double dxMm, double dyMm) =>
      Placement(
        centerXMm: p.centerXMm + dxMm,
        centerYMm: p.centerYMm + dyMm,
        mmPerPx: p.mmPerPx,
        rotationDeg: p.rotationDeg,
      );

  /// Scale by [scale] and rotate by [rotationRad] (clockwise on screen) so
  /// that the image point that was under [from] ends up under [to]
  /// (image-space mm). Covers pan, pinch-zoom and two-finger rotate at once.
  static Placement transform(
    Placement p,
    Offset from,
    Offset to,
    double scale,
    double rotationRad,
  ) {
    final (s, c) = (math.sin(rotationRad), math.cos(rotationRad));
    final ax = (p.centerXMm - from.dx) * scale;
    final ay = (p.centerYMm - from.dy) * scale;
    return Placement(
      centerXMm: to.dx + ax * c - ay * s,
      centerYMm: to.dy + ax * s + ay * c,
      mmPerPx: p.mmPerPx * scale,
      rotationDeg: _wrapDeg(p.rotationDeg + rotationRad * 180 / math.pi),
    );
  }

  /// Zoom around an image-space point.
  static Placement zoom(Placement p, Offset focus, double factor) =>
      transform(p, focus, focus, factor, 0);

  /// Set an absolute rotation, turning around an image-space point.
  static Placement rotateTo(Placement p, Offset focus, double deg) =>
      transform(p, focus, focus, 1, (deg - p.rotationDeg) * math.pi / 180);

  static double _wrapDeg(double d) {
    var x = (d + 180) % 360;
    if (x < 0) x += 360;
    return x - 180;
  }
}
