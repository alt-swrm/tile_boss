import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tile_boss/core/debug.dart';
import 'package:tile_boss/src/rust/frb_generated.dart';

bool _rustReady = false;
final _tempDirs = <Directory>[];

/// A temp directory removed when the test file finishes.
Future<Directory> createTempDir(String prefix) async {
  final dir = await Directory.systemTemp.createTemp(prefix);
  _tempDirs.add(dir);
  return dir;
}

/// Binding + Rust bridge setup, safe to call from every test file (all files
/// run in one app via tool/test_all.sh).
void setUpIntegration() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // A never-ending background animation would hang pumpAndSettle, and tests
  // must not read or write the user's real settings and templates.
  debugAnimateBackground = false;
  debugRestoreLastTemplate = false;
  setUpAll(() async {
    debugAppDataDir ??= await createTempDir('tile_boss_appdata');
    if (_rustReady) return;
    await RustLib.init();
    _rustReady = true;
  });
  tearDownAll(() async {
    for (final d in _tempDirs) {
      if (d.existsSync()) await d.delete(recursive: true);
    }
    _tempDirs.clear();
    debugAppDataDir = null;
  });
}

/// When TB_SCREENSHOT_DIR is passed via --dart-define, write the widget under
/// [key] as `<name>.png` there (works under Xvfb; no-op otherwise).
Future<void> maybeScreenshot(WidgetTester tester, Key key, String name) async {
  const dir = String.fromEnvironment('TB_SCREENSHOT_DIR');
  if (dir.isEmpty) return;
  final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  await tester.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 1);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// Render a test photo (sky gradient, sun, diagonal stripes) as a PNG file so
/// continuity across pockets is easy to judge in screenshots.
Future<String> writeTestPng(int width, int height, {String? path}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final size = Size(width.toDouble(), height.toDouble());
  canvas.drawRect(
    Offset.zero & size,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF3A7BD5), Color(0xFFF6D365)],
      ).createShader(Offset.zero & size),
  );
  final stripe = Paint()
    ..color = const Color(0xFF1B2A49)
    ..strokeWidth = height / 60;
  for (var i = -4; i < 12; i++) {
    final x = i * width / 8;
    canvas.drawLine(
      Offset(x, height.toDouble()),
      Offset(x + width / 3, 0),
      stripe,
    );
  }
  canvas.drawCircle(
    Offset(width * 0.5, height * 0.45),
    height * 0.28,
    Paint()..color = const Color(0xFFFF6B6B),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File(
    path ?? '${(await createTempDir('tile_boss_test')).path}/sample.png',
  );
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

/// Pump frames while real async work (Rust calls) completes, until [finder]
/// matches or [timeout] passes.
Future<void> pumpUntil(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('timed out waiting for $finder');
}

/// Like [pumpUntil] for an arbitrary condition (e.g. a file written).
Future<void> pumpUntilTrue(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    if (condition()) return;
  }
  throw TestFailure('timed out waiting for condition');
}
