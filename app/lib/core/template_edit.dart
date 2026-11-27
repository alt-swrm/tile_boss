/// Pure, Rust-free edits of album templates for the template editor.
///
/// Slot ids follow the Rust resolver: `L-c<col>-r<row>` / `R-c<col>-r<row>`,
/// 1-based, columns counted left to right as seen on the open album.
/// Freeform pockets are `L-<name>` / `R-<name>` (see `FreePocket.name`).
library;

import 'dart:math' as math;

import 'album.dart';

enum EditPage { left, right }

/// Where a pocket's structure (size, orientation, hidden edge) is defined.
class SlotSource {
  const SlotSource({
    required this.page,
    this.column = 0,
    this.row = 0,
    this.free,
    required this.mirrored,
  });

  /// Page whose [PageLayout] holds the pocket (left, or the custom right page).
  final EditPage page;
  final int column;
  final int row;

  /// Index in the page's `freeform` list (null on a column page).
  final int? free;

  /// True when the pocket is the mirror image of a left-page pocket, so
  /// left/right hidden edges are swapped.
  final bool mirrored;
}

/// An (x, y) pair in mm.
typedef Offset2 = (double, double);

abstract final class TemplateEdit {
  /// The effective right page, mirroring Rust's `AlbumTemplate::right_page`.
  static PageLayout? rightPage(AlbumTemplate t) => switch (t.rightMode) {
    RightPageMode.none => null,
    RightPageMode.same => t.left,
    RightPageMode.mirror => mirror(t.left),
    RightPageMode.custom => t.rightCustom,
  };

  /// Columns reversed, left/right insets swapped, freeform pockets mirrored
  /// inside the box around their windows (same as Rust).
  static PageLayout mirror(PageLayout p) => p.copyWith(
    freeform: switch (p.freeform) {
      null => null,
      final pockets => _mirrorFree(pockets, p.pocketInset),
    },
    columns: [
      for (final c in p.columns.reversed)
        PocketColumn(
          slots: [
            for (final s in c.slots)
              s.copyWith(insetOverride: s.insetOverride?.mirrored),
          ],
        ),
    ],
    pocketInset: p.pocketInset.mirrored,
  );

  static List<FreePocket> _mirrorFree(List<FreePocket> pockets, Insets inset) {
    double right(FreePocket p) => p.xMm + p.spec.windowSize(inset).$1;
    final min = pockets.map((p) => p.xMm).fold(double.infinity, math.min);
    final max = pockets.map(right).fold(double.negativeInfinity, math.max);
    return [
      for (final p in pockets)
        FreePocket(
          name: p.mirrorName ?? p.name,
          mirrorName: p.mirrorName == null ? null : p.name,
          xMm: min + max - right(p),
          yMm: p.yMm,
          spec: p.spec.copyWith(insetOverride: p.spec.insetOverride?.mirrored),
        ),
    ];
  }

  /// All pocket ids of the template.
  static List<String> slotIds(AlbumTemplate t) => [
    ..._ids('L', t.left),
    if (rightPage(t) case final r?) ..._ids('R', r),
  ];

  static Iterable<String> _ids(String p, PageLayout page) sync* {
    if (page.freeform case final pockets?) {
      for (final f in pockets) {
        yield '$p-${f.name}';
      }
      return;
    }
    for (final (c, col) in page.columns.indexed) {
      for (var r = 0; r < col.slots.length; r++) {
        yield '$p-c${c + 1}-r${r + 1}';
      }
    }
  }

  static (String, int, int)? parseId(String id) {
    final m = RegExp(r'^([LR])-c(\d+)-r(\d+)$').firstMatch(id);
    if (m == null) return null;
    return (m[1]!, int.parse(m[2]!) - 1, int.parse(m[3]!) - 1);
  }

  /// Which page layout entry defines pocket [id].
  static SlotSource? sourceOf(AlbumTemplate t, String id) {
    if (_freeSource(t, id) case final free?) {
      return free.free == -1 ? null : free;
    }
    final parsed = parseId(id);
    if (parsed == null) return null;
    final (p, c, r) = parsed;
    SlotSource? check(
      EditPage page,
      PageLayout layout,
      int col,
      bool mirrored,
    ) {
      if (col < 0 ||
          col >= layout.columns.length ||
          r >= layout.columns[col].slots.length) {
        return null;
      }
      return SlotSource(page: page, column: col, row: r, mirrored: mirrored);
    }

    if (p == 'L') return check(EditPage.left, t.left, c, false);
    return switch (t.rightMode) {
      RightPageMode.none => null,
      RightPageMode.same => check(EditPage.left, t.left, c, false),
      RightPageMode.mirror => check(
        EditPage.left,
        t.left,
        t.left.columns.length - 1 - c,
        true,
      ),
      RightPageMode.custom =>
        t.rightCustom == null
            ? null
            : check(EditPage.right, t.rightCustom!, c, false),
    };
  }

  /// Source of a pocket on a freeform page; a [SlotSource] with `free: -1`
  /// when the page is freeform but has no such pocket, null for column pages.
  static SlotSource? _freeSource(AlbumTemplate t, String id) {
    if (id.length < 3 || id[1] != '-') return null;
    final name = id.substring(2);
    SlotSource? find(EditPage page, PageLayout? layout, bool mirrored) {
      final pockets = layout?.freeform;
      if (pockets == null) return null;
      final i = pockets.indexWhere(
        (f) => (mirrored ? f.mirrorName ?? f.name : f.name) == name,
      );
      return SlotSource(page: page, free: i, mirrored: mirrored);
    }

    if (id[0] == 'L') return find(EditPage.left, t.left, false);
    if (id[0] != 'R') return null;
    return switch (t.rightMode) {
      RightPageMode.none => null,
      RightPageMode.same => find(EditPage.left, t.left, false),
      RightPageMode.mirror => find(EditPage.left, t.left, true),
      RightPageMode.custom => find(EditPage.right, t.rightCustom, false),
    };
  }

  /// Id of the pocket that defines [src], as shown on its own page.
  static String sourceId(AlbumTemplate t, SlotSource src) {
    final prefix = src.page == EditPage.right ? 'R' : 'L';
    if (src.free case final i?) {
      return '$prefix-${pageOf(t, src.page).freeform![i].name}';
    }
    return '$prefix-c${src.column + 1}-r${src.row + 1}';
  }

  /// The layout of [page] that the editor changes (right only when custom).
  static PageLayout pageOf(AlbumTemplate t, EditPage page) =>
      page == EditPage.right &&
          t.rightMode == RightPageMode.custom &&
          t.rightCustom != null
      ? t.rightCustom!
      : t.left;

  /// Replace the layout of [page]; nudges of pockets that disappeared are dropped.
  static AlbumTemplate withPage(
    AlbumTemplate t,
    EditPage page,
    PageLayout layout,
  ) {
    final next = page == EditPage.right && t.rightMode == RightPageMode.custom
        ? t.copyWith(rightCustom: layout)
        : t.copyWith(left: layout);
    return pruneNudges(next);
  }

  static AlbumTemplate pruneNudges(AlbumTemplate t) {
    final ids = slotIds(t).toSet();
    final kept = [
      for (final n in t.nudges)
        if (ids.contains(n.slotId)) n,
    ];
    return kept.length == t.nudges.length ? t : t.copyWith(nudges: kept);
  }

  static AlbumTemplate setRightMode(AlbumTemplate t, RightPageMode mode) {
    if (mode == t.rightMode) return t;
    // Start a custom right page from what was shown there before.
    final custom = mode == RightPageMode.custom
        ? (t.rightCustom ?? rightPage(t) ?? mirror(t.left))
        : t.rightCustom;
    return pruneNudges(t.copyWith(rightMode: mode, rightCustom: custom));
  }

  /// Append a column (a copy of the last one, or one 10x15 portrait pocket).
  static PageLayout addColumn(PageLayout p) => p.copyWith(
    columns: [
      ...p.columns,
      p.columns.isNotEmpty
          ? p.columns.last
          : PocketColumn(
              slots: [
                SlotSpec(
                  print: standard10x15,
                  orientation: PrintOrientation.portrait,
                ),
              ],
            ),
    ],
  );

  static PageLayout removeColumn(PageLayout p, int c) =>
      p.copyWith(columns: [...p.columns]..removeAt(c));

  static PageLayout moveColumn(PageLayout p, int from, int to) {
    if (to < 0 || to >= p.columns.length) return p;
    final cols = [...p.columns];
    cols.insert(to, cols.removeAt(from));
    return p.copyWith(columns: cols);
  }

  /// Add a pocket at the bottom of column [c] (copy of its last pocket).
  static PageLayout addPocket(PageLayout p, int c) {
    final col = p.columns[c];
    final spec = col.slots.isNotEmpty
        ? col.slots.last
        : SlotSpec(
            print: standard10x15,
            orientation: PrintOrientation.landscape,
          );
    return _setColumn(p, c, PocketColumn(slots: [...col.slots, spec]));
  }

  /// Remove a pocket; an emptied column is removed too.
  static PageLayout removePocket(PageLayout p, int c, int r) {
    final slots = [...p.columns[c].slots]..removeAt(r);
    return slots.isEmpty
        ? removeColumn(p, c)
        : _setColumn(p, c, PocketColumn(slots: slots));
  }

  static PageLayout setPocket(PageLayout p, int c, int r, SlotSpec spec) {
    final slots = [...p.columns[c].slots];
    slots[r] = spec;
    return _setColumn(p, c, PocketColumn(slots: slots));
  }

  /// Set every pocket of column [c] to [orientation].
  static PageLayout setColumnOrientation(
    PageLayout p,
    int c,
    PrintOrientation orientation,
  ) => _setColumn(
    p,
    c,
    PocketColumn(
      slots: [
        for (final s in p.columns[c].slots)
          s.copyWith(orientation: orientation),
      ],
    ),
  );

  static PageLayout _setColumn(PageLayout p, int c, PocketColumn col) {
    final cols = [...p.columns];
    cols[c] = col;
    return p.copyWith(columns: cols);
  }

  /// The pocket spec as seen at [id] (mirrored insets for mirrored pockets).
  static SlotSpec? specAt(AlbumTemplate t, String id) {
    final src = sourceOf(t, id);
    if (src == null) return null;
    final page = pageOf(t, src.page);
    final spec = switch (src.free) {
      final i? => page.freeform![i].spec,
      null => page.columns[src.column].slots[src.row],
    };
    return src.mirrored
        ? spec.copyWith(insetOverride: spec.insetOverride?.mirrored)
        : spec;
  }

  /// Change the pocket at [id]; [spec] is given as seen at [id].
  static AlbumTemplate setSpecAt(AlbumTemplate t, String id, SlotSpec spec) {
    final src = sourceOf(t, id);
    if (src == null) return t;
    final stored = src.mirrored
        ? spec.copyWith(insetOverride: spec.insetOverride?.mirrored)
        : spec;
    final page = pageOf(t, src.page);
    return withPage(t, src.page, switch (src.free) {
      final i? => setFree(page, i, page.freeform![i].copyWith(spec: stored)),
      null => setPocket(page, src.column, src.row, stored),
    });
  }

  // --- Freeform pages --------------------------------------------------------

  /// Back to the columns the page had before it became freeform.
  static PageLayout backToColumns(PageLayout p) => p.copyWith(freeform: null);

  static PageLayout setFree(PageLayout p, int i, FreePocket pocket) =>
      p.copyWith(freeform: [...p.freeform!]..[i] = pocket);

  /// Remove freeform pocket [i]; the last pocket stays (a page needs one).
  static PageLayout removeFree(PageLayout p, int i) => p.freeform!.length <= 1
      ? p
      : p.copyWith(freeform: [...p.freeform!]..removeAt(i));

  /// Add a pocket (a copy of [like], or a 10x15 landscape) below the others,
  /// one row gap away, named `p<n>`.
  static PageLayout addFree(PageLayout p, {SlotSpec? like}) {
    final pockets = p.freeform!;
    final names = {
      for (final f in pockets) ...[f.name, ?f.mirrorName],
    };
    var n = 1;
    while (names.contains('p$n')) {
      n++;
    }
    final minX = pockets.map((f) => f.xMm).fold(double.infinity, math.min);
    final maxY = pockets
        .map((f) => f.yMm + f.spec.windowSize(p.pocketInset).$2)
        .fold(double.negativeInfinity, math.max);
    return p.copyWith(
      freeform: [
        ...pockets,
        FreePocket(
          name: 'p$n',
          xMm: pockets.isEmpty ? 0 : minX,
          yMm: pockets.isEmpty ? 0 : maxY + p.rowGapMm,
          spec:
              like ??
              const SlotSpec(
                print: standard10x15,
                orientation: PrintOrientation.landscape,
              ),
        ),
      ],
    );
  }

  /// Freeform position of the pocket that defines [src] (as stored).
  static Offset2 freePosition(AlbumTemplate t, SlotSource src) {
    final f = pageOf(t, src.page).freeform![src.free!];
    return (f.xMm, f.yMm);
  }

  /// Move the freeform pocket that defines [src] to stored position [x], [y].
  static AlbumTemplate moveFree(
    AlbumTemplate t,
    SlotSource src,
    double x,
    double y,
  ) {
    final page = pageOf(t, src.page);
    final i = src.free!;
    return withPage(
      t,
      src.page,
      setFree(page, i, page.freeform![i].copyWith(xMm: x, yMm: y)),
    );
  }

  static SlotNudge? nudgeOf(AlbumTemplate t, String id) =>
      t.nudges.where((n) => n.slotId == id).firstOrNull;

  /// Set the nudge of [id] (removed when zero).
  static AlbumTemplate setNudge(
    AlbumTemplate t,
    String id,
    double dx,
    double dy,
  ) {
    final others = [
      for (final n in t.nudges)
        if (n.slotId != id) n,
    ];
    final zero = dx.abs() < 1e-9 && dy.abs() < 1e-9;
    return t.copyWith(
      nudges: zero
          ? others
          : [...others, SlotNudge(slotId: id, dxMm: dx, dyMm: dy)],
    );
  }

  static const standard10x15 = PrintSize(
    label: '10x15',
    shortMm: 102,
    longMm: 152,
  );
}
