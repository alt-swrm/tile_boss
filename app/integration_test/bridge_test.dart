import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/src/rust/api/app.dart';
import 'package:tile_boss/src/rust/api/image.dart';
import 'package:tile_boss/src/rust/frb_generated.dart';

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
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => await RustLib.init());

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
}
