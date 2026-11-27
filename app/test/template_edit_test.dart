import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/core/album.dart';
import 'package:tile_boss/core/template_edit.dart';

const p10 = TemplateEdit.standard10x15;
SlotSpec portrait([Insets? o]) => SlotSpec(
  print: p10,
  orientation: PrintOrientation.portrait,
  insetOverride: o,
);
SlotSpec landscape() =>
    const SlotSpec(print: p10, orientation: PrintOrientation.landscape);

/// The reference album: 2 portrait + 3 landscape, mirrored.
AlbumTemplate reference() => AlbumTemplate(
  name: 'ref',
  left: PageLayout(
    columns: [
      PocketColumn(slots: [portrait(), portrait()]),
      PocketColumn(slots: [landscape(), landscape(), landscape()]),
    ],
    columnGapMm: 8,
    rowGapMm: 5,
    pocketInset: const Insets(top: 2, right: 3, bottom: 2, left: 1),
  ),
  rightMode: RightPageMode.mirror,
  spineGapMm: 30,
  vAlign: VAlign.center,
  nudges: const [],
);

void main() {
  test('slot ids follow the Rust resolver', () {
    expect(TemplateEdit.slotIds(reference()), [
      'L-c1-r1', 'L-c1-r2', 'L-c2-r1', 'L-c2-r2', 'L-c2-r3', //
      'R-c1-r1', 'R-c1-r2', 'R-c1-r3', 'R-c2-r1', 'R-c2-r2',
    ]);
    expect(
      TemplateEdit.slotIds(reference().copyWith(rightMode: RightPageMode.none)),
      hasLength(5),
    );
  });

  test('mirrored pockets map back to the left page', () {
    final t = reference();
    final src = TemplateEdit.sourceOf(t, 'R-c1-r3')!;
    expect(
      (src.page, src.column, src.row, src.mirrored),
      (EditPage.left, 1, 2, true),
    );
    final same = TemplateEdit.sourceOf(
      t.copyWith(rightMode: RightPageMode.same),
      'R-c1-r2',
    )!;
    expect((same.column, same.mirrored), (0, false));
    expect(TemplateEdit.sourceOf(t, 'R-c3-r1'), isNull);
    expect(TemplateEdit.sourceOf(t, 'bogus'), isNull);
  });

  test('editing a mirrored pocket stores mirrored insets on the left', () {
    final t = reference();
    const seen = Insets(top: 0, right: 5, bottom: 0, left: 1);
    final next = TemplateEdit.setSpecAt(t, 'R-c2-r1', portrait(seen));
    // R-c2 mirrors L-c1
    expect(next.left.columns[0].slots[0].insetOverride, seen.mirrored);
    expect(TemplateEdit.specAt(next, 'R-c2-r1')!.insetOverride, seen);
    expect(TemplateEdit.specAt(next, 'L-c1-r1')!.insetOverride, seen.mirrored);
  });

  test(
    'custom right page starts as the mirrored left and edits separately',
    () {
      final t = TemplateEdit.setRightMode(reference(), RightPageMode.custom);
      final right = t.rightCustom!;
      expect(
        right.columns.first.slots.first.orientation,
        PrintOrientation.landscape,
      );
      expect(right.pocketInset.left, 3); // swapped

      final edited = TemplateEdit.withPage(
        t,
        EditPage.right,
        TemplateEdit.addColumn(right),
      );
      expect(edited.rightCustom!.columns, hasLength(3));
      expect(edited.left.columns, hasLength(2));
      expect(TemplateEdit.slotIds(edited), contains('R-c3-r2'));
    },
  );

  test('structure edits', () {
    var p = reference().left;
    p = TemplateEdit.addColumn(p);
    expect(p.columns, hasLength(3));
    expect(p.columns[2].slots, hasLength(3)); // copy of the last column
    p = TemplateEdit.addPocket(p, 0);
    expect(p.columns[0].slots, hasLength(3));
    p = TemplateEdit.moveColumn(p, 0, 2);
    expect(p.columns[2].slots.first.orientation, PrintOrientation.portrait);
    p = TemplateEdit.setColumnOrientation(p, 2, PrintOrientation.landscape);
    expect(
      p.columns[2].slots.every(
        (s) => s.orientation == PrintOrientation.landscape,
      ),
      isTrue,
    );
    // removing the last pocket of a column removes the column
    p = TemplateEdit.removePocket(TemplateEdit.removePocket(p, 2, 0), 2, 0);
    p = TemplateEdit.removePocket(p, 2, 0);
    expect(p.columns, hasLength(2));
  });

  test('nudges are set, cleared at zero and pruned with their pocket', () {
    var t = TemplateEdit.setNudge(reference(), 'L-c2-r3', 1.5, -0.5);
    expect(TemplateEdit.nudgeOf(t, 'L-c2-r3')!.dxMm, 1.5);
    t = TemplateEdit.setNudge(t, 'L-c2-r3', 2, 0);
    expect(t.nudges, hasLength(1));
    expect(TemplateEdit.setNudge(t, 'L-c2-r3', 0, 0).nudges, isEmpty);

    // Removing the pocket drops its nudge.
    final left = TemplateEdit.removePocket(t.left, 1, 2);
    expect(TemplateEdit.withPage(t, EditPage.left, left).nudges, isEmpty);
    // Single page: right-page nudges go.
    final r = TemplateEdit.setNudge(reference(), 'R-c1-r1', 1, 1);
    expect(TemplateEdit.setRightMode(r, RightPageMode.none).nudges, isEmpty);
  });

  group('freeform pages', () {
    // Two converted pockets side by side (portrait c1 at x 0, landscape c2
    // at x 106) and one new pocket below; insets 2 mm → windows 98×148 and
    // 148×98.
    AlbumTemplate freeform([RightPageMode mode = RightPageMode.mirror]) {
      final r = reference();
      return r.copyWith(
        rightMode: mode,
        left: r.left.copyWith(
          pocketInset: InsetsX.all(2),
          freeform: [
            FreePocket(
              name: 'c1-r1',
              mirrorName: 'c2-r1',
              xMm: 0,
              yMm: 0,
              spec: portrait(
                const Insets(top: 2, right: 5, bottom: 2, left: 1),
              ),
            ),
            FreePocket(
              name: 'c2-r1',
              mirrorName: 'c1-r1',
              xMm: 106,
              yMm: 0,
              spec: landscape(),
            ),
            FreePocket(name: 'p1', xMm: 10, yMm: 160, spec: landscape()),
          ],
        ),
      );
    }

    test('ids use the pocket names; a mirrored page uses mirror names', () {
      expect(TemplateEdit.slotIds(freeform()), [
        'L-c1-r1', 'L-c2-r1', 'L-p1', //
        'R-c2-r1', 'R-c1-r1', 'R-p1',
      ]);
      expect(TemplateEdit.slotIds(freeform(RightPageMode.same)), [
        'L-c1-r1', 'L-c2-r1', 'L-p1', 'R-c1-r1', 'R-c2-r1', 'R-p1', //
      ]);
    });

    test('mirror flips positions inside the window box and swaps insets', () {
      final m = TemplateEdit.mirror(freeform().left).freeform!;
      // Box: x 0 … 254 (c2's window ends at 106 + 148). c1 (98 wide, with
      // its own 1 + 5 mm side edges → 96 wide) lands at 254 - 96 = 158.
      final c1 = m.firstWhere((f) => f.name == 'c2-r1');
      expect(c1.mirrorName, 'c1-r1');
      expect(c1.xMm, closeTo(254 - 96, 1e-9));
      expect(c1.spec.insetOverride!.left, 5);
      expect(m.firstWhere((f) => f.name == 'c1-r1').xMm, 0);
      final p1 = m.firstWhere((f) => f.name == 'p1');
      expect((p1.mirrorName, p1.xMm), (null, 254 - 10 - 148));
      expect(
        TemplateEdit.mirror(TemplateEdit.mirror(freeform().left)).freeform,
        freeform().left.freeform,
      );
    });

    test('sources: own page, mirrored and same copies, unknown names', () {
      final t = freeform();
      final own = TemplateEdit.sourceOf(t, 'L-p1')!;
      expect((own.page, own.free, own.mirrored), (EditPage.left, 2, false));
      // R-c1-r1 on the mirrored page is left pocket c2-r1.
      final m = TemplateEdit.sourceOf(t, 'R-c1-r1')!;
      expect((m.free, m.mirrored), (1, true));
      expect(TemplateEdit.sourceId(t, m), 'L-c2-r1');
      final same = TemplateEdit.sourceOf(
        freeform(RightPageMode.same),
        'R-c1-r1',
      )!;
      expect((same.free, same.mirrored), (0, false));
      expect(TemplateEdit.sourceOf(t, 'L-c1-r2'), isNull);
      expect(TemplateEdit.sourceOf(t, 'L-p9'), isNull);
      // Mirrored copy shows mirrored insets; setting it stores them back.
      final spec = TemplateEdit.specAt(t, 'R-c2-r1')!;
      expect(spec.insetOverride!.right, 1);
      final t2 = TemplateEdit.setSpecAt(
        t,
        'R-c2-r1',
        spec.copyWith(orientation: PrintOrientation.landscape),
      );
      expect(t2.left.freeform![0].spec.orientation, PrintOrientation.landscape);
      expect(t2.left.freeform![0].spec.insetOverride!.right, 5);
    });

    test('add, move, remove, back to columns', () {
      var t = freeform();
      var page = TemplateEdit.addFree(t.left, like: portrait());
      final added = page.freeform!.last;
      // Below the lowest window (p1: 160 + 98) one row gap (5) away.
      expect((added.name, added.xMm, added.yMm), ('p2', 0.0, 263.0));
      expect(added.spec.orientation, PrintOrientation.portrait);
      expect(TemplateEdit.addFree(page).freeform!.last.name, 'p3');

      t = TemplateEdit.withPage(t, EditPage.left, page);
      final src = TemplateEdit.sourceOf(t, 'L-p2')!;
      t = TemplateEdit.moveFree(t, src, 300, 12);
      expect(TemplateEdit.freePosition(t, src), (300.0, 12.0));

      page = TemplateEdit.removeFree(t.left, 3);
      expect(page.freeform!.map((f) => f.name), ['c1-r1', 'c2-r1', 'p1']);
      // A nudge on a removed pocket is pruned.
      t = TemplateEdit.setNudge(t, 'L-p2', 1, 1);
      expect(TemplateEdit.withPage(t, EditPage.left, page).nudges, isEmpty);
      // The last pocket can't be removed.
      var one = page;
      one = TemplateEdit.removeFree(TemplateEdit.removeFree(one, 0), 0);
      expect(TemplateEdit.removeFree(one, 0).freeform, hasLength(1));

      final back = TemplateEdit.backToColumns(page);
      expect(back.freeform, isNull);
      expect(back.columns.map((c) => c.slots.length), [2, 3]);
    });
  });
}
