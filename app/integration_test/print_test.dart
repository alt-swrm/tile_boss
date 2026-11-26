import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/album.dart';
import 'package:tile_boss/core/state.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  test('exportComposition streams progress and writes every pocket', () async {
    final photo = await writeTestPng(1800, 1200);
    final out = await createTempDir('tile_boss_out');
    final template = albumPresets().first;
    final ids = [
      for (final s in resolveTemplate(template: template).slots) s.id,
    ];

    final events = await exportComposition(
      composition: Composition(
        template: template,
        groups: [
          ImageGroup(imagePath: photo, slotIds: ids, mode: GapMode.window),
        ],
      ),
      settings: defaultExportSettings(outDir: out.path).copyWith(dpi: 100),
    ).toList();

    expect(events.first.done, 0);
    final report = events.last.report!;
    expect(report.files, hasLength(10));
    final f = File('${out.path}/10x15/s01_L-c1-r1.jpg');
    expect(f.existsSync(), isTrue);
    expect(report.files.firstWhere((e) => e.slotId == 'L-c1-r1').widthPx, 402);
  });

  test('exportCalibration writes test prints', () async {
    final out = await createTempDir('tile_boss_calib');
    final report = await exportCalibration(
      template: albumPresets().first,
      settings: defaultExportSettings(outDir: out.path)
          .copyWith(dpi: 72, filePrefix: 'calib'),
    );
    expect(report.files, hasLength(10));
    expect(File('${out.path}/10x15/calib_R-c2-r2.jpg').existsSync(), isTrue);
  });

  test('export errors surface as exceptions', () async {
    final template = albumPresets().first;
    final stream = exportComposition(
      composition: Composition(
        template: template,
        groups: [
          const ImageGroup(
            imagePath: '/nonexistent.jpg',
            slotIds: ['L-c1-r1'],
            mode: GapMode.window,
          ),
        ],
      ),
      settings: defaultExportSettings(outDir: '/tmp'),
    );
    await expectLater(stream.toList(), throwsA(isA<AnyhowException>()));
  });

  testWidgets('print tab exports the opened photo', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 860));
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

    final photo = await tester.runAsync(() => writeTestPng(3000, 2000));
    final out = await tester.runAsync(() => createTempDir('tile_boss_ui'));
    await tester.runAsync(
      () => container.read(photoProvider.notifier).open(photo!),
    );
    container
        .read(exportSettingsProvider.notifier)
        .set(
          container
              .read(exportSettingsProvider)
              .copyWith(outDir: out!.path, dpi: 150),
        );

    await tester.tap(find.text('Print'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('effective-dpi')), findsOneWidget);
    await maybeScreenshot(tester, root, 'print_tab');

    await tester.tap(find.byKey(const Key('export')));
    await pumpUntil(tester, find.byKey(const Key('export-result')));
    expect(find.text('Exported 10 files'), findsOneWidget);
    expect(File('${out.path}/10x15/s01_R-c2-r2.jpg').existsSync(), isTrue);

    // Split mode keeps working with the same photo.
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();
    await maybeScreenshot(tester, root, 'print_tab_split');
  });
}
