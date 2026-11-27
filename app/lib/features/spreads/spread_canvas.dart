import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/album.dart';
import '../../core/freeform_snap.dart';
import '../../core/theme/app_theme.dart';
import '../../core/state.dart';
import '../../core/viewport.dart';

/// Paints a spread: album, spine, hidden print edges, pocket windows with the
/// part of the photo each print will carry, selection and coverage warnings.
class SpreadCanvas extends StatelessWidget {
  const SpreadCanvas({
    super.key,
    required this.spread,
    this.groups = const [],
    this.selected = const {},
    this.activeGroup,
    this.viewport,
    this.guides = const [],
  });

  final ResolvedSpread spread;
  final List<PlacedGroup> groups;
  final Set<String> selected;
  final int? activeGroup;

  /// Fixed mapping (e.g. kept still during a drag); default: fit the canvas.
  final SpreadViewport? viewport;

  /// Snap guide lines in spread mm.
  final List<Guide> guides;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: SpreadPainter(
        spread: spread,
        groups: groups,
        selected: selected,
        activeGroup: activeGroup,
        viewport: viewport,
        guides: guides,
        colors: SpreadColors(
          window: scheme.primaryContainer,
          windowRight: scheme.tertiaryContainer,
          label: scheme.onPrimaryContainer,
          selection: scheme.primary,
          active: scheme.secondary,
          warning: scheme.error,
        ),
      ),
      child: const SizedBox.expand(),
    );
  }
}

class SpreadColors {
  const SpreadColors({
    required this.window,
    required this.windowRight,
    required this.label,
    required this.selection,
    required this.active,
    required this.warning,
  });

  final Color window, windowRight, label, selection, active, warning;

  static const album = Color(0xFF3A3B3F);
  static const spine = Color(0xFF26272A);
  static const printEdge = Color(0x59FFFFFF);
}

class SpreadPainter extends CustomPainter {
  SpreadPainter({
    required this.spread,
    required this.groups,
    required this.selected,
    required this.activeGroup,
    required this.colors,
    this.viewport,
    this.guides = const [],
  });

  final ResolvedSpread spread;
  final List<PlacedGroup> groups;
  final Set<String> selected;
  final int? activeGroup;
  final SpreadColors colors;
  final SpreadViewport? viewport;
  final List<Guide> guides;

  @override
  void paint(Canvas canvas, Size size) {
    if (spread.slots.isEmpty) return;
    final vp = viewport ?? SpreadViewport(size, spread);

    canvas.drawRRect(
      RRect.fromRectAndRadius(vp.albumPx, Radius.circular(4 * vp.scale)),
      Paint()..color = SpreadColors.album,
    );
    final sp = spread.spine;
    if (sp != null) {
      final r = vp.rectPx(sp);
      canvas.drawRect(
        Rect.fromLTRB(r.left, vp.albumPx.top, r.right, vp.albumPx.bottom),
        Paint()..color = SpreadColors.spine,
      );
    }

    final bySlot = <String, (PlacedGroup, TileMapping?)>{};
    for (final g in groups) {
      for (final id in g.group.slotIds) {
        bySlot[id] = (
          g,
          g.info?.mappings.where((m) => m.slotId == id).firstOrNull,
        );
      }
    }
    final edge = Paint()
      ..color = SpreadColors.printEdge
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final fontSize = (9 * vp.scale).clamp(8.0, 14.0);

    for (final s in spread.slots) {
      canvas.drawRect(vp.rectPx(s.print), edge);
      final w = vp.rectPx(s.window);
      final placed = bySlot[s.id];
      final group = placed?.$1;
      final mapping = placed?.$2;
      if (group != null &&
          group.photo != null &&
          group.info != null &&
          mapping != null) {
        _drawPhoto(canvas, vp, group, mapping, w);
        if (group.info!.uncovered.contains(s.id)) {
          _hatch(canvas, w, colors.warning);
        }
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(w, const Radius.circular(2)),
          Paint()
            ..color = s.page == PageSide.left
                ? colors.window
                : colors.windowRight,
        );
        final text = group == null
            ? '${s.id}\n${s.printLabel}'
            : '${s.id}\nphoto missing';
        _label(canvas, w, text, fontSize);
      }
    }

    // Outlines last so they sit above neighbouring photos.
    if (activeGroup != null && activeGroup! < groups.length) {
      final paint = Paint()
        ..color = colors.active
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      for (final id in groups[activeGroup!].group.slotIds) {
        final slot = spread.slots.where((s) => s.id == id).firstOrNull;
        if (slot != null) {
          canvas.drawRect(vp.rectPx(slot.window).deflate(1), paint);
        }
      }
    }
    final sel = Paint()
      ..color = colors.selection
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final s in spread.slots.where((s) => selected.contains(s.id))) {
      canvas.drawRect(vp.rectPx(s.window).deflate(2.5), sel);
    }
    final guide = Paint()
      ..color = colors.active
      ..strokeWidth = 1.5;
    for (final g in guides) {
      canvas.drawLine(
        vp.toPx(g.a.dx, g.a.dy),
        vp.toPx(g.b.dx, g.b.dy),
        guide,
      );
    }
  }

  /// Image space is shifted so the mapping's image-space window lands on its
  /// spread window, then the preview is drawn with the group's placement.
  void _drawPhoto(
    Canvas canvas,
    SpreadViewport vp,
    PlacedGroup g,
    TileMapping m,
    Rect windowPx,
  ) {
    final p = g.info!.placement;
    final img = g.photo!.preview;
    final ox = m.windowSpread.x - m.windowImage.x;
    final oy = m.windowSpread.y - m.windowImage.y;
    canvas.save();
    canvas.clipRect(windowPx);
    canvas.translate(
      vp.dx + (p.centerXMm + ox) * vp.scale,
      vp.dy + (p.centerYMm + oy) * vp.scale,
    );
    canvas.rotate(p.rotationDeg * math.pi / 180);
    canvas.scale(
      p.mmPerPx * vp.scale * g.photo!.source.width / img.width,
      p.mmPerPx * vp.scale * g.photo!.source.height / img.height,
    );
    canvas.drawImage(
      img,
      Offset(-img.width / 2, -img.height / 2),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  void _hatch(Canvas canvas, Rect r, Color color) {
    canvas.save();
    canvas.clipRect(r);
    final p = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..strokeWidth = 2;
    for (var x = r.left - r.height; x < r.right; x += 10) {
      canvas.drawLine(Offset(x, r.bottom), Offset(x + r.height, r.top), p);
    }
    canvas.restore();
  }

  void _label(Canvas canvas, Rect w, String text, double fontSize) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: AppTheme.fontFamily,
          color: colors.label,
          fontSize: fontSize,
          height: 1.2,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w.width);
    if (tp.height < w.height) {
      tp.paint(canvas, w.center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(SpreadPainter old) =>
      old.spread != spread ||
      old.groups != groups ||
      old.selected != selected ||
      old.activeGroup != activeGroup ||
      old.viewport != viewport ||
      old.guides != guides ||
      old.colors.window != colors.window;
}
