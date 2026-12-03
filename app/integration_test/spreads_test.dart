import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/album.dart';
import 'package:tile_boss/core/state.dart';
import 'package:tile_boss/core/viewport.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  // Rust is initialised in setUpAll, so these must not run at declaration.
  late final template = albumPresets().first;
  late final allIds = [
    for (final s in resolveTemplate(template: template).slots) s.id,
  ];

  test('exportProject numbers spreads; assembleSpread rebuilds them', () async {
    final photo = await writeTestPng(1800, 1200);
    final out = await createTempDir('tile_boss_out');
    final project = Project(
      template: template,
      spreads: [
        SpreadPlan(
          groups: [
            ImageGroup(imagePath: photo, slotIds: allIds, mode: GapMode.window),
          ],
        ),
        const SpreadPlan(groups: []),
        SpreadPlan(
          groups: [
            ImageGroup(
              imagePath: photo,
              slotIds: allIds.sublist(0, 2),
              mode: GapMode.split,
            ),
          ],
        ),
      ],
    );
    final events = await exportProject(
      project: project,
      settings: defaultExportSettings(outDir: out.path).copyWith(dpi: 100),
    ).toList();
    final report = events.last.report!;
    expect(report.files, hasLength(12));
    expect(File('${out.path}/10x15/s01_L-c1-r1.jpg').existsSync(), isTrue);
    expect(File('${out.path}/10x15/s03_L-c1-r2.jpg').existsSync(), isTrue);
    expect(report.files.map((f) => f.spread).toSet(), {1, 3});

    final img = await assembleSpread(
      template: template,
      tiles: [
        for (final f in report.files.where((f) => f.spread == 1))
          AssemblyTile(slotId: f.slotId, path: f.path),
      ],
      pxPerMm: 2,
    );
    final spread = resolveTemplate(template: template);
    expect(img.width, ((spread.widthMm + 2 * assemblyMarginMm()) * 2).round());
    expect(img.rgba.length, img.width * img.height * 4);
  });

  test('inspectGroup reports auto fit, DPI and coverage', () {
    final auto = inspectGroup(
      template: template,
      slotIds: allIds,
      mode: GapMode.window,
      imageWidth: 6000,
      imageHeight: 4000,
    );
    expect(auto.uncovered, isEmpty);
    expect(auto.mappings, hasLength(10));
    final zoomedOut = inspectGroup(
      template: template,
      slotIds: allIds,
      mode: GapMode.window,
      placement: PlacementMath.zoom(
        auto.placement,
        Offset(auto.placement.centerXMm, auto.placement.centerYMm),
        0.5,
      ),
      imageWidth: 6000,
      imageHeight: 4000,
    );
    expect(zoomedOut.uncovered, isNotEmpty);
    expect(zoomedOut.effectiveDpi, closeTo(auto.effectiveDpi * 2, 1e-6));
  });

  test('switching Window/Split keeps zoom and position', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final project = container.read(projectProvider.notifier);
    const placed = Placement(
      centerXMm: 90,
      centerYMm: 120,
      mmPerPx: 0.04,
      rotationDeg: 7,
    );
    project.load(
      Project(
        template: template,
        spreads: [
          SpreadPlan(
            groups: [
              ImageGroup(
                imagePath: '/a.jpg',
                slotIds: allIds,
                placement: placed,
                mode: GapMode.window,
              ),
              ImageGroup(
                imagePath: '/b.jpg',
                slotIds: allIds.sublist(0, 2),
                mode: GapMode.window,
              ),
            ],
          ),
        ],
      ),
    );
    ImageGroup g(int i) => project.project.spreads[0].groups[i];

    project.setMode(0, 0, GapMode.split);
    final split = g(0).placement!;
    expect(g(0).mode, GapMode.split);
    expect(split.mmPerPx, placed.mmPerPx);
    expect(split.rotationDeg, placed.rotationDeg);
    // The spine and gaps left of the centre are squeezed out.
    expect(split.centerXMm, lessThan(placed.centerXMm));

    project.setMode(0, 0, GapMode.window);
    final back = g(0).placement!;
    expect(back.centerXMm, closeTo(placed.centerXMm, 1e-9));
    expect(back.centerYMm, closeTo(placed.centerYMm, 1e-9));
    expect(back.mmPerPx, placed.mmPerPx);

    // An auto fit stays an auto fit.
    project.setMode(0, 1, GapMode.split);
    expect(g(1).placement, isNull);
  });

  test('project JSON round-trips', () {
    final p = Project(
      template: template,
      spreads: [
        SpreadPlan(
          groups: [
            ImageGroup(
              imagePath: '/a.jpg',
              slotIds: const ['L-c1-r1'],
              placement: const Placement(
                centerXMm: 1,
                centerYMm: 2,
                mmPerPx: 0.1,
                rotationDeg: 3,
              ),
              mode: GapMode.split,
            ),
          ],
        ),
      ],
    );
    final json = projectToJson(project: p);
    expect(projectToJson(project: projectFromJson(json: json)), json);
  });

  test('export errors arrive as stream errors', () async {
    final stream = exportProject(
      project: Project(
        template: template,
        spreads: [
          const SpreadPlan(
            groups: [
              ImageGroup(
                imagePath: '/nonexistent.jpg',
                slotIds: ['L-c1-r1'],
                mode: GapMode.window,
              ),
            ],
          ),
        ],
      ),
      settings: defaultExportSettings(outDir: '/tmp'),
    );
    await expectLater(stream.toList(), throwsA(isA<AnyhowException>()));
  });

  testWidgets('spreads tab: assign, drag, zoom, undo, export with preview', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1500, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer();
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

    final photo = (await tester.runAsync(() => writeTestPng(3000, 2000)))!;
    final out = (await tester.runAsync(() => createTempDir('tile_boss_ui')))!;
    await tester.runAsync(
      () => container.read(photoLibraryProvider.notifier).open(photo),
    );
    container
        .read(exportSettingsProvider.notifier)
        .set(
          container
              .read(exportSettingsProvider)
              .copyWith(outDir: out.path, dpi: 100),
        );

    await tester.tap(find.text('Spreads'));
    await tester.pumpAndSettle();

    // Select every pocket and put the photo there through the menu.
    await tester.tap(find.byKey(const Key('select-all')));
    await tester.pumpAndSettle();
    expect(find.text('10 pockets selected'), findsOneWidget);
    await tester.tap(find.byKey(const Key('assign-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('sample.png').last);
    await pumpUntil(tester, find.byKey(const Key('group-dpi')));
    ProjectNotifier project() => container.read(projectProvider.notifier);
    ImageGroup group() => project().project.spreads[0].groups.single;
    expect(group().slotIds, hasLength(10));
    expect(group().placement, isNull);
    await maybeScreenshot(tester, root, 'spreads_assigned');

    // Drag inside pocket L-c2-r2 moves the photo right.
    final editorRect = tester.getRect(find.byKey(const Key('spread-editor')));
    final spread = resolveTemplate(template: template);
    final vp = SpreadViewport(editorRect.size, spread);
    final w = spread.slots.firstWhere((s) => s.id == 'L-c2-r2').window;
    final point =
        editorRect.topLeft + vp.toPx(w.x + w.width / 2, w.y + w.height / 2);
    final auto = container.read(currentGroupsProvider).single.info!.placement;
    await tester.timedDragFrom(
      point,
      const Offset(80, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    final moved = group().placement!;
    final dxMm = moved.centerXMm - auto.centerXMm;
    expect(dxMm, greaterThan(40 / vp.scale));
    expect(dxMm, lessThanOrEqualTo(80 / vp.scale + 1e-6));
    expect(moved.mmPerPx, closeTo(auto.mmPerPx, 1e-9));

    // Scroll up zooms in around the pointer.
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(point));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
    await tester.pumpAndSettle();
    expect(
      group().placement!.mmPerPx,
      closeTo(moved.mmPerPx * math.exp(200 / 500), 1e-9),
    );

    // Shift+scroll rotates (2° per 53 px wheel notch), its own undo step.
    final zoomed = group().placement!;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 53)));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(
      group().placement!.rotationDeg,
      closeTo(zoomed.rotationDeg + 2, 1e-9),
    );
    expect(group().placement!.mmPerPx, closeTo(zoomed.mmPerPx, 1e-9));
    await tester.tap(find.byKey(const Key('undo')));
    await tester.pumpAndSettle();
    expect(group().placement, zoomed);
    await maybeScreenshot(tester, root, 'spreads_edited');

    // Undo twice → back to auto fit; redo once → drag again.
    await tester.tap(find.byKey(const Key('undo')));
    await tester.tap(find.byKey(const Key('undo')));
    await tester.pumpAndSettle();
    expect(group().placement, isNull);
    await tester.tap(find.byKey(const Key('redo')));
    await tester.pumpAndSettle();
    expect(group().placement, moved);

    // Second spread with the photo on the left page only.
    await tester.tap(find.byKey(const Key('add-spread')));
    await tester.pumpAndSettle();
    expect(container.read(editorProvider).spread, 1);
    await tester.tap(find.text('Left page'));
    await tester.pumpAndSettle();
    project().assignPhoto(1, container.read(editorProvider).selected, photo);
    await tester.pumpAndSettle();

    // Export both spreads → preview dialog, maps on disk.
    await tester.tap(find.byKey(const Key('export')));
    await pumpUntil(tester, find.byKey(const Key('assembled-spread')));
    await tester.pumpAndSettle();
    await maybeScreenshot(tester, root, 'assembly_dialog');
    // Another spread is assembled when picked.
    await tester.tap(find.widgetWithText(ChoiceChip, '2'));
    await pumpUntil(tester, find.byKey(const Key('assembled-spread')));
    expect(find.text('Spread 2'), findsOneWidget);
    expect(File('${out.path}/10x15/s01_R-c2-r2.jpg').existsSync(), isTrue);
    expect(File('${out.path}/10x15/s02_L-c1-r1.jpg').existsSync(), isTrue);
    expect(File('${out.path}/10x15/s02_R-c1-r1.jpg').existsSync(), isFalse);
    expect(File('${out.path}/assembly/s01.png').existsSync(), isTrue);
    expect(File('${out.path}/assembly/s02.png').existsSync(), isTrue);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Exported 15 files'), findsOneWidget);

    // Calibration sheet gets its own preview and map.
    await tester.tap(find.byKey(const Key('calibration')));
    await pumpUntil(tester, find.byKey(const Key('assembled-spread')));
    await tester.pumpAndSettle();
    await maybeScreenshot(tester, root, 'calibration_preview');
    expect(File('${out.path}/assembly/calibration.png').existsSync(), isTrue);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
  });
}
