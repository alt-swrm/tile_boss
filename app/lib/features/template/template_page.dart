import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/album.dart';
import '../../core/freeform_snap.dart';
import '../../core/state.dart';
import '../../core/project.dart';
import '../../core/template_edit.dart';
import '../../core/viewport.dart';
import '../../core/widgets/appear.dart';
import '../../core/widgets/glass_card.dart';
import '../spreads/spread_canvas.dart';
import 'template_panels.dart';

bool _anyFreeform(AlbumTemplate t) =>
    t.left.freeform != null ||
    (t.rightMode == RightPageMode.custom && t.rightCustom?.freeform != null);

/// Album template editor: structure, measurements, per-pocket tweaks, library.
class TemplatePage extends ConsumerStatefulWidget {
  const TemplatePage({super.key});

  @override
  ConsumerState<TemplatePage> createState() => _TemplatePageState();
}

class _TemplatePageState extends ConsumerState<TemplatePage> {
  String? _selected;
  EditPage _editPage = EditPage.left;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final template = ref.watch(templateProvider);
    final (:spread, :error) = ref.watch(resolvedSpreadProvider);
    final selected = TemplateEdit.slotIds(template).contains(_selected)
        ? _selected
        : null;
    final editPage = template.rightMode == RightPageMode.custom
        ? _editPage
        : EditPage.left;

    final schematic = GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            template.name,
            style: text.titleMedium,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            spread == null
                ? 'Invalid template'
                : '${spread.slots.length} pockets  ·  '
                      '${spread.widthMm.toStringAsFixed(1)} × '
                      '${spread.heightMm.toStringAsFixed(1)} mm visible  ·  click a pocket to edit it'
                      '${_anyFreeform(template) ? ', drag to move it' : ''}',
            key: const Key('spread-summary'),
            style: text.bodyMedium,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: spread != null
                ? TemplateCanvas(
                    spread: spread,
                    selected: selected,
                    onSelect: (id) => setState(() => _selected = id),
                  )
                : Center(
                    child: Text(
                      error ?? '',
                      key: const Key('template-error'),
                      style: text.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
          ),
          for (final w in spread?.warnings ?? const <String>[])
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(w, style: text.bodySmall)),
                ],
              ),
            ),
        ],
      ),
    );

    final panels = [
      const LibraryCard(),
      const SizedBox(height: 12),
      PagesCard(
        editPage: editPage,
        selected: selected,
        onEditPage: (p) => setState(() => _editPage = p),
        onSelect: (id) => setState(() => _selected = id),
      ),
      const SizedBox(height: 12),
      MeasurementsCard(editPage: editPage),
      Appear(
        child: selected == null
            ? null
            : PocketCard(
                slotId: selected,
                onClose: () => setState(() => _selected = null),
              ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: schematic),
              const SizedBox(width: 16),
              SizedBox(
                width: 400,
                child: SingleChildScrollView(child: Column(children: panels)),
              ),
            ],
          );
        }
        return ListView(
          children: [
            SizedBox(height: c.maxHeight * 0.55, child: schematic),
            const SizedBox(height: 12),
            ...panels,
          ],
        );
      },
    );
  }
}

/// The template schematic: click selects a pocket; pockets of freeform pages
/// can be dragged (snapping to other pockets' edges and the page's gaps; hold
/// Alt to place freely).
class TemplateCanvas extends ConsumerStatefulWidget {
  const TemplateCanvas({
    super.key,
    required this.spread,
    required this.selected,
    required this.onSelect,
  });

  final ResolvedSpread spread;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  ConsumerState<TemplateCanvas> createState() => _TemplateCanvasState();
}

class _Drag {
  _Drag({
    required this.id,
    required this.viewport,
    required this.start,
    required this.pointer,
    required this.template,
    required this.source,
    required this.origin,
    required this.others,
    required this.gapX,
    required this.gapY,
  });

  final String id;

  /// Canvas mapping at drag start; kept while dragging.
  final SpreadViewport viewport;

  /// Dragged window at drag start (mm, in the start spread).
  final Rect start;
  final Offset pointer;
  final AlbumTemplate template;
  final SlotSource source;

  /// Stored freeform position of the source pocket at drag start.
  final Offset2 origin;

  /// Windows to snap to (not the dragged pocket or its linked copy).
  final List<Rect> others;
  final double gapX, gapY;

  /// Move applied so far (mm) and the snap guides for it.
  Offset applied = Offset.zero;
  List<Guide> guides = const [];
}

class _TemplateCanvasState extends ConsumerState<TemplateCanvas> {
  _Drag? _drag;
  int _dragCount = 0;
  bool _hoverMovable = false;

  static Rect _rect(RectMm r) => Rect.fromLTWH(r.x, r.y, r.width, r.height);

  /// Source of pocket [id] if it can be dragged (on a freeform page).
  SlotSource? _movable(AlbumTemplate t, String id) {
    final src = TemplateEdit.sourceOf(t, id);
    return src?.free == null ? null : src;
  }

  void _start(Size size, Offset pos) {
    final vp = SpreadViewport(size, widget.spread);
    final slot = vp.slotAt(pos);
    if (slot == null) return;
    final t = ref.read(templateProvider);
    final src = _movable(t, slot.id);
    if (src == null) return;
    widget.onSelect(slot.id);
    bool linked(String id) {
      final o = TemplateEdit.sourceOf(t, id);
      return o != null && o.page == src.page && o.free == src.free;
    }

    final page = TemplateEdit.pageOf(t, src.page);
    setState(() {
      _dragCount++;
      _drag = _Drag(
        id: slot.id,
        viewport: vp,
        start: _rect(slot.window),
        pointer: pos,
        template: t,
        source: src,
        origin: TemplateEdit.freePosition(t, src),
        others: [
          for (final s in widget.spread.slots)
            if (!linked(s.id)) _rect(s.window),
        ],
        gapX: page.columnGapMm,
        gapY: page.rowGapMm,
      );
    });
  }

  void _update(Offset pos) {
    final d = _drag;
    if (d == null) return;
    var move = (pos - d.pointer) / d.viewport.scale;
    var guides = <Guide>[];
    if (!HardwareKeyboard.instance.isAltPressed) {
      final snap = FreeformSnap.snap(
        d.start.shift(move),
        d.others,
        gapX: d.gapX,
        gapY: d.gapY,
        threshold: 8 / d.viewport.scale,
      );
      move += snap.correction;
      guides = snap.guides;
    }
    // A mirrored copy moves its source the other way round.
    final sx = d.source.mirrored ? -1.0 : 1.0;
    // Where the full move would overlap, slide along one axis instead.
    for (final m in [
      move,
      Offset(move.dx, d.applied.dy),
      Offset(d.applied.dx, move.dy),
    ]) {
      final next = TemplateEdit.moveFree(
        d.template,
        d.source,
        d.origin.$1 + sx * m.dx,
        d.origin.$2 + m.dy,
      );
      try {
        resolveTemplate(template: next);
      } catch (_) {
        continue;
      }
      if (m == d.applied) break;
      d.applied = m;
      d.guides = m == move ? guides : const [];
      ref
          .read(projectProvider.notifier)
          .setTemplate(next, coalesce: 'free-drag-$_dragCount');
      break;
    }
    setState(() {});
  }

  void _end() => setState(() => _drag = null);

  @override
  Widget build(BuildContext context) {
    final spread = widget.spread;
    SpreadViewport? viewport;
    var guides = const <Guide>[];
    final d = _drag;
    if (d != null) {
      final now = spread.slots.where((s) => s.id == d.id).firstOrNull;
      if (now != null) {
        // The resolver re-normalises the spread; shift the view so the
        // dragged pocket stays under the pointer and the rest stays still.
        final shift =
            Offset(now.window.x, now.window.y) - (d.start.topLeft + d.applied);
        viewport = d.viewport.follow(spread, shift);
        guides = [for (final g in d.guides) (a: g.a + shift, b: g.b + shift)];
      }
    }
    return LayoutBuilder(
      builder: (context, c) => MouseRegion(
        cursor: d != null
            ? SystemMouseCursors.grabbing
            : _hoverMovable
            ? SystemMouseCursors.grab
            : MouseCursor.defer,
        onHover: (e) {
          final slot = SpreadViewport(
            c.biggest,
            spread,
          ).slotAt(e.localPosition);
          final movable =
              slot != null &&
              _movable(ref.read(templateProvider), slot.id) != null;
          if (movable != _hoverMovable) setState(() => _hoverMovable = movable);
        },
        child: GestureDetector(
          key: const Key('template-canvas'),
          behavior: HitTestBehavior.opaque,
          // Measure from where the pointer went down, so the pocket stays
          // under it (not lagging by the drag slop).
          dragStartBehavior: DragStartBehavior.down,
          onTapUp: (e) => widget.onSelect(
            SpreadViewport(c.biggest, spread).slotAt(e.localPosition)?.id,
          ),
          onPanStart: (e) => _start(c.biggest, e.localPosition),
          onPanUpdate: (e) => _update(e.localPosition),
          onPanEnd: (_) => _end(),
          onPanCancel: _end,
          child: SpreadCanvas(
            spread: spread,
            selected: {?widget.selected},
            viewport: viewport,
            guides: guides,
          ),
        ),
      ),
    );
  }
}
