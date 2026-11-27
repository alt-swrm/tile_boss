import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/core/freeform_snap.dart';

void main() {
  const other = Rect.fromLTWH(0, 0, 100, 150);

  ({Offset correction, List<Guide> guides}) snap(Rect r) =>
      FreeformSnap.snap(r, [other], gapX: 8, gapY: 5, threshold: 3);

  test('snaps beside a pocket at the column gap and aligns tops', () {
    // 2 mm short of the 8 mm gap, 1.5 mm below the top edge.
    final s = snap(const Rect.fromLTWH(106, 1.5, 150, 100));
    expect(s.correction, const Offset(2, -1.5));
    expect(s.guides, hasLength(2));
    // Vertical guide at the snapped left edge, horizontal along the tops.
    expect(s.guides[0].a.dx, 108);
    expect(s.guides[1].a.dy, 0);
  });

  test('snaps below at the row gap and aligns right edges', () {
    final s = snap(const Rect.fromLTWH(1.5, 153, 98, 50));
    // right edge 99.5 → 100 (align rights, nearer than left 1.5 → 0),
    // top 153 → 155 (150 + gap 5)
    expect(s.correction, const Offset(0.5, 2));
  });

  test('nothing within the threshold: no snap, no guides', () {
    final s = snap(const Rect.fromLTWH(130, 40, 50, 50));
    expect(s.correction, Offset.zero);
    expect(s.guides, isEmpty);
  });

  test('the nearest candidate wins', () {
    // left 101: beside `other` at gap 2 is 102 (+1); aligning with the
    // second pocket's left edge 100.5 is nearer (-0.5).
    final s = FreeformSnap.snap(
      const Rect.fromLTWH(101, 300, 50, 50),
      [other, const Rect.fromLTWH(100.5, 400, 10, 10)],
      gapX: 2,
      gapY: 5,
      threshold: 3,
    );
    expect(s.correction.dx, -0.5);
  });
}
