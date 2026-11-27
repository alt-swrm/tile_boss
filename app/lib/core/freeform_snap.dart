/// Snapping for dragged freeform pockets (pure Dart, mm coordinates).
library;

import 'dart:ui';

/// A guide line to draw while snapped, from [a] to [b] (mm).
typedef Guide = ({Offset a, Offset b});

abstract final class FreeformSnap {
  /// Snap [moving] (a window rect already moved by the drag) to [others]:
  /// its edges align with theirs, or sit [gapX] / [gapY] away (the page's
  /// column / row gap). Each axis snaps to the nearest candidate within
  /// [threshold]. Returns the correction to add and the guides to show.
  static ({Offset correction, List<Guide> guides}) snap(
    Rect moving,
    List<Rect> others, {
    required double gapX,
    required double gapY,
    required double threshold,
  }) {
    double? bestX, bestY;
    Rect? withX, withY;
    for (final o in others) {
      // Left edge candidates: align left, align right, beside right, beside left.
      for (final left in [
        o.left,
        o.right - moving.width,
        o.right + gapX,
        o.left - gapX - moving.width,
      ]) {
        final d = left - moving.left;
        if (d.abs() <= threshold && (bestX == null || d.abs() < bestX.abs())) {
          bestX = d;
          withX = o;
        }
      }
      for (final top in [
        o.top,
        o.bottom - moving.height,
        o.bottom + gapY,
        o.top - gapY - moving.height,
      ]) {
        final d = top - moving.top;
        if (d.abs() <= threshold && (bestY == null || d.abs() < bestY.abs())) {
          bestY = d;
          withY = o;
        }
      }
    }
    final snapped = moving.shift(Offset(bestX ?? 0, bestY ?? 0));
    final guides = <Guide>[];
    if (withX != null) {
      // Vertical line at the snapped edge closest to the other rect.
      final x = _nearestEdge(
        [snapped.left, snapped.right],
        [withX.left, withX.right],
      );
      final top = snapped.top < withX.top ? snapped.top : withX.top;
      final bottom = snapped.bottom > withX.bottom
          ? snapped.bottom
          : withX.bottom;
      guides.add((a: Offset(x, top), b: Offset(x, bottom)));
    }
    if (withY != null) {
      final y = _nearestEdge(
        [snapped.top, snapped.bottom],
        [withY.top, withY.bottom],
      );
      final left = snapped.left < withY.left ? snapped.left : withY.left;
      final right = snapped.right > withY.right ? snapped.right : withY.right;
      guides.add((a: Offset(left, y), b: Offset(right, y)));
    }
    return (correction: Offset(bestX ?? 0, bestY ?? 0), guides: guides);
  }

  /// The edge of [mine] closest to any edge of [theirs].
  static double _nearestEdge(List<double> mine, List<double> theirs) {
    var best = mine.first;
    var dist = double.infinity;
    for (final m in mine) {
      for (final t in theirs) {
        if ((m - t).abs() < dist) {
          dist = (m - t).abs();
          best = m;
        }
      }
    }
    return best;
  }
}
