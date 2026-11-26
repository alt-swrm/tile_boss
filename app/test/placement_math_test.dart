import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/core/viewport.dart';
import 'package:tile_boss/src/rust/compose.dart';

void main() {
  const p = Placement(
    centerXMm: 100,
    centerYMm: 50,
    mmPerPx: 0.1,
    rotationDeg: 10,
  );
  const w = 4000.0, h = 3000.0;

  /// Source pixel currently shown at image-space point [mm].
  (double, double) sourceAt(Placement p, Offset mm) {
    // Invert sourceToMm numerically via the closed form used in Rust.
    final r = p.rotationDeg * math.pi / 180;
    final a = mm.dx - p.centerXMm, b = mm.dy - p.centerYMm;
    return (
      (a * math.cos(r) + b * math.sin(r)) / p.mmPerPx + w / 2,
      (-a * math.sin(r) + b * math.cos(r)) / p.mmPerPx + h / 2,
    );
  }

  void expectNear(double a, double b) => expect(a, closeTo(b, 1e-6));

  test('transform keeps the grabbed image point under the pointer', () {
    const from = Offset(120, 60), to = Offset(140, 30);
    final (u, v) = sourceAt(p, from);
    final q = PlacementMath.transform(p, from, to, 1.7, 0.4);
    final (x, y) = PlacementMath.sourceToMm(q, w, h, u, v);
    expectNear(x, to.dx);
    expectNear(y, to.dy);
    expectNear(q.mmPerPx, 0.17);
    expectNear(q.rotationDeg, 10 + 0.4 * 180 / math.pi);
  });

  test('zoom keeps the focus fixed and scales distances', () {
    const focus = Offset(80, 40);
    final (u, v) = sourceAt(p, focus);
    final q = PlacementMath.zoom(p, focus, 2);
    final (x, y) = PlacementMath.sourceToMm(q, w, h, u, v);
    expectNear(x, focus.dx);
    expectNear(y, focus.dy);
    expectNear(q.centerXMm - focus.dx, 2 * (p.centerXMm - focus.dx));
  });

  test('translate and rotateTo', () {
    final t = PlacementMath.translate(p, 5, -3);
    expectNear(t.centerXMm, 105);
    expectNear(t.centerYMm, 47);
    final r = PlacementMath.rotateTo(p, const Offset(100, 50), -170);
    expectNear(r.rotationDeg, -170);
    expectNear(r.centerXMm, 100); // rotating around the centre keeps it
  });

  test('rotation wraps into [-180, 180)', () {
    final q = PlacementMath.transform(
      p,
      Offset.zero,
      Offset.zero,
      1,
      math.pi * 1.5,
    );
    expect(q.rotationDeg, inInclusiveRange(-180, 180));
    expectNear(q.rotationDeg, -80);
  });

  test('sourceToMm matches Rust convention (clockwise)', () {
    const q = Placement(
      centerXMm: 0,
      centerYMm: 0,
      mmPerPx: 1,
      rotationDeg: 90,
    );
    final (x, y) = PlacementMath.sourceToMm(q, 4, 2, 0, 0);
    expectNear(x, 1);
    expectNear(y, -2);
  });
}
