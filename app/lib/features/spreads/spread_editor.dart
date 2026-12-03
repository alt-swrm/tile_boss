import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/album.dart';
import '../../core/state.dart';
import '../../core/viewport.dart';
import 'spread_canvas.dart';

/// Interactive spread: click selects pockets (Shift/Ctrl adds), dragging a
/// photo pans it, pinch/scroll zooms around the pointer, two-finger twist
/// and Shift+scroll rotate.
class SpreadEditor extends ConsumerStatefulWidget {
  const SpreadEditor({super.key, required this.spread});

  final ResolvedSpread spread;

  @override
  ConsumerState<SpreadEditor> createState() => _SpreadEditorState();
}

class _Drag {
  _Drag({
    required this.group,
    required this.start,
    required this.offset,
    required this.from,
  });

  final int group;
  final Placement start;

  /// Spread mm − image-space mm for the pocket the gesture started on.
  final Offset offset;

  /// Image-space point under the pointer at the start.
  final Offset from;
}

class _SpreadEditorState extends ConsumerState<SpreadEditor> {
  SpreadViewport? _vp;
  _Drag? _drag;

  /// Group, its inspection and the mapping of the pocket under [px].
  (PlacedGroup, TileMapping)? _groupAt(Offset px) {
    final slot = _vp?.slotAt(px);
    if (slot == null) return null;
    for (final g in ref.read(currentGroupsProvider)) {
      final m = g.info?.mappings.where((m) => m.slotId == slot.id).firstOrNull;
      if (m != null) return (g, m);
    }
    return null;
  }

  Offset _offset(TileMapping m) => Offset(
    m.windowSpread.x - m.windowImage.x,
    m.windowSpread.y - m.windowImage.y,
  );

  void _setPlacement(PlacedGroup g, Placement p, {String? coalesce}) {
    final spread = ref.read(editorProvider).spread;
    ref
        .read(projectProvider.notifier)
        .updateGroup(
          spread,
          g.index,
          g.group.copyWith(placement: p),
          coalesce: coalesce,
        );
  }

  void _onTapUp(TapUpDetails d) {
    final slot = _vp?.slotAt(d.localPosition);
    final editor = ref.read(editorProvider.notifier);
    if (slot == null) {
      editor.clearSelection();
      return;
    }
    final keys = HardwareKeyboard.instance;
    editor.tapSlot(
      slot.id,
      add: keys.isShiftPressed || keys.isControlPressed || keys.isMetaPressed,
    );
  }

  void _onScaleStart(ScaleStartDetails d) {
    final hit = _groupAt(d.localFocalPoint);
    if (hit == null || _vp == null) return;
    final (g, m) = hit;
    final offset = _offset(m);
    _drag = _Drag(
      group: g.index,
      start: g.info!.placement,
      offset: offset,
      from: _vp!.toMm(d.localFocalPoint) - offset,
    );
    ref.read(editorProvider.notifier).setActiveGroup(g.index);
    ref.read(projectProvider.notifier).beginGesture();
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final drag = _drag;
    if (drag == null || _vp == null) return;
    final groups = ref.read(currentGroupsProvider);
    if (drag.group >= groups.length) return;
    final to = _vp!.toMm(d.localFocalPoint) - drag.offset;
    _setPlacement(
      groups[drag.group],
      PlacementMath.transform(drag.start, drag.from, to, d.scale, d.rotation),
    );
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_drag == null) return;
    _drag = null;
    ref.read(projectProvider.notifier).endGesture();
  }

  void _onPointerSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || _vp == null) return;
    final hit = _groupAt(e.localPosition);
    if (hit == null) return;
    final (g, m) = hit;
    final focus = _vp!.toMm(e.localPosition) - _offset(m);
    ref.read(editorProvider.notifier).setActiveGroup(g.index);
    final p = g.info!.placement;
    if (HardwareKeyboard.instance.isShiftPressed) {
      // Shift+scroll rotates, 2° per wheel notch (53 px in Flutter's
      // desktop embedders). macOS turns Shift+wheel into horizontal
      // scrolling.
      final d = e.scrollDelta.dy != 0 ? e.scrollDelta.dy : e.scrollDelta.dx;
      _setPlacement(
        g,
        PlacementMath.rotateTo(p, focus, p.rotationDeg + d * 2 / 53),
        coalesce: 'rotate-${g.index}',
      );
      return;
    }
    final factor = math.exp(-e.scrollDelta.dy / 500);
    _setPlacement(
      g,
      PlacementMath.zoom(p, focus, factor),
      coalesce: 'zoom-${g.index}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(currentGroupsProvider);
    final editor = ref.watch(editorProvider);
    return LayoutBuilder(
      builder: (context, c) {
        _vp = SpreadViewport(c.biggest, widget.spread);
        return Listener(
          onPointerSignal: _onPointerSignal,
          child: GestureDetector(
            key: const Key('spread-editor'),
            behavior: HitTestBehavior.opaque,
            onTapUp: _onTapUp,
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
            child: SpreadCanvas(
              spread: widget.spread,
              groups: groups,
              selected: editor.selected,
              activeGroup: editor.activeGroup,
            ),
          ),
        );
      },
    );
  }
}
