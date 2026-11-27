import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/album.dart';
import 'package:tile_boss/core/state.dart';
import 'package:tile_boss/core/viewport.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  testWidgets('freeform pockets: convert, drag, add, delete, back to columns', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = (await tester.runAsync(
      () => createTempDir('tile_boss_freeform'),
    ))!;
    final photo = (await tester.runAsync(() => writeTestPng(600, 400)))!;
    final container = ProviderContainer(
      overrides: [appDataDirProvider.overrideWith((ref) async => store)],
    );
    addTearDown(container.dispose);
    const root = Key('root');
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: UncontrolledProviderScope(
          container: container,
          child: const TileBossApp(),
        ),
      ),
    );
    final project = container.read(projectProvider.notifier);
    AlbumTemplate template() => container.read(templateProvider);
    ResolvedSpread resolved() => resolveTemplate(template: template());
    RectMm window(String id) =>
        resolved().slots.firstWhere((s) => s.id == id).window;
    double bottom(RectMm r) => r.y + r.height;
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    // A photo across a left and a right pocket, and a nudge: both must
    // survive the conversion (same pocket ids).
    project.apply(
      Project(
        template: template(),
        spreads: [
          SpreadPlan(
            groups: [
              ImageGroup(
                imagePath: photo,
                slotIds: const ['L-c2-r1', 'R-c1-r1'],
                mode: GapMode.window,
              ),
            ],
          ),
        ],
      ),
    );
    project.setTemplate(
      template().copyWith(
        nudges: const [SlotNudge(slotId: 'R-c2-r2', dxMm: 1.5, dyMm: -1)],
      ),
    );
    final before = resolved();

    await tester.tap(find.text('Album'));
    await tester.pumpAndSettle();
    await tap(find.byKey(const Key('to-freeform')));
    expect(template().left.freeform, hasLength(5));
    expect(find.textContaining('10 pockets'), findsOneWidget);
    expect(find.textContaining('drag to move it'), findsOneWidget);
    for (final s in before.slots) {
      final w = window(s.id);
      expect(
        (w.x, w.y, w.width, w.height),
        (s.window.x, s.window.y, s.window.width, s.window.height),
        reason: s.id,
      );
    }
    expect(
      container
          .read(projectProvider)
          .project
          .spreads
          .single
          .groups
          .single
          .slotIds,
      ['L-c2-r1', 'R-c1-r1'],
    );
    expect(template().nudges, hasLength(1));

    // Drag the bottom landscape pocket 40 mm down (Alt: no snapping). Its
    // mirror image on the right page follows.
    final canvas = find.byKey(const Key('template-canvas'));
    final origin = tester.getTopLeft(canvas);
    final vp = SpreadViewport(tester.getSize(canvas), resolved());
    final w = window('L-c2-r3');
    final start = origin + vp.toPx(w.x + w.width / 2, w.y + w.height / 2);
    final gapBefore = window('L-c2-r3').y - bottom(window('L-c2-r2'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    final g = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(Offset(0, 4 * vp.scale));
      await tester.pump();
    }
    await g.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    final gapAfter = window('L-c2-r3').y - bottom(window('L-c2-r2'));
    expect(gapAfter - gapBefore, closeTo(40, 2));
    expect(window('R-c1-r3').y, closeTo(window('L-c2-r3').y, 1e-6));
    // One drag is one undo step.
    project.undo();
    await tester.pumpAndSettle();
    expect(
      window('L-c2-r3').y - bottom(window('L-c2-r2')),
      closeTo(gapBefore, 1e-6),
    );
    project.redo();
    await tester.pumpAndSettle();

    // Dragging a pocket onto its neighbour never makes the template invalid:
    // it stops (slides) at the neighbour instead.
    final top = window('L-c2-r1');
    final g2 = await tester.startGesture(
      origin + vp.toPx(top.x + top.width / 2, top.y + top.height / 2),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 10; i++) {
      await g2.moveBy(Offset(0, 15 * vp.scale));
      await tester.pump();
    }
    await g2.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('template-error')), findsNothing);
    expect(find.textContaining('10 pockets'), findsOneWidget);

    // Add a pocket (mirrored too), then delete it from its pocket card.
    await tap(find.byKey(const Key('add-free-pocket')));
    expect(find.textContaining('12 pockets'), findsOneWidget);
    expect(template().left.freeform!.last.name, startsWith('p'));
    expect(find.byKey(const Key('pocket-card')), findsOneWidget);
    await maybeScreenshot(tester, root, 'freeform_editor');
    await tap(find.byKey(const Key('delete-free-pocket')));
    expect(find.textContaining('10 pockets'), findsOneWidget);

    // Back to columns: the original layout, ids and photo group again.
    await tap(find.byKey(const Key('back-to-columns')));
    expect(template().left.freeform, isNull);
    for (final s in before.slots) {
      expect(window(s.id).x, closeTo(s.window.x, 1e-9), reason: s.id);
      expect(window(s.id).y, closeTo(s.window.y, 1e-9), reason: s.id);
    }
    expect(
      container
          .read(projectProvider)
          .project
          .spreads
          .single
          .groups
          .single
          .slotIds,
      ['L-c2-r1', 'R-c1-r1'],
    );
  });
}
