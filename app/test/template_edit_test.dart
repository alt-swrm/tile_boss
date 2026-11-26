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
}
