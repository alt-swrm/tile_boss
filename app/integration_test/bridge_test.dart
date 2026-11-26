import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/album.dart';
import 'package:tile_boss/src/rust/api/app.dart';
import 'package:tile_boss/src/rust/api/image.dart';

import 'support.dart';

/// Render a solid-colour PNG of the given size to a temp file.
Future<String> writeTestPng(int width, int height) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF3366CC),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final dir = await Directory.systemTemp.createTemp('tile_boss_test');
  final file = File('${dir.path}/sample.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

void main() {
  setUpIntegration();

  test('bridge is alive', () {
    expect(coreVersion(), isNotEmpty);
  });

  test('opens image and builds a bounded preview', () async {
    final path = await writeTestPng(3000, 1500);
    final source = await openImage(path: path);
    expect(source.width, 3000);
    expect(source.height, 1500);

    final preview = await source.preview(maxSide: 1024);
    expect(preview.width, 1024);
    expect(preview.height, 512);
    expect(preview.rgba.length, 1024 * 512 * 4);
    source.dispose();
  });

  test('reports a missing file as an error', () async {
    expect(openImage(path: '/nonexistent/photo.jpg'), throwsA(anything));
  });

  testWidgets('shows empty state on launch', (tester) async {
    await tester.pumpWidget(const TileBossApp());
    expect(find.text('Open a photo to start'), findsOneWidget);
    expect(find.byKey(const Key('open-photo')), findsOneWidget);
  });

  test('resolves the reference album preset', () {
    final preset = albumPresets().first;
    final spread = resolveTemplate(template: preset);
    expect(spread.slots, hasLength(10));
    expect(spread.spine, isNotNull);
    expect(spread.warnings, isEmpty);
    final r = spread.slots.firstWhere((s) => s.id == 'R-c1-r1');
    expect(r.orientation, PrintOrientation.landscape); // mirrored page
  });

  test('template JSON round-trips and validation errors surface', () {
    final preset = albumPresets().first;
    // Generated classes compare lists by identity, so compare serialised form.
    final json = templateToJson(template: preset);
    expect(templateToJson(template: templateFromJson(json: json)), json);

    final broken = preset.copyWith(spineGapMm: -1);
    expect(() => resolveTemplate(template: broken), throwsA(anything));
  });

  testWidgets('album tab shows resolved summary', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const root = Key('root');
    await tester.pumpWidget(
      const RepaintBoundary(key: root, child: TileBossApp()),
    );
    await tester.tap(find.text('Album'));
    await tester.pumpAndSettle();
    expect(find.textContaining('10 pockets'), findsOneWidget);
    await maybeScreenshot(tester, root, 'album_tab');
  });
}
