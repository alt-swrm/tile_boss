import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tile_boss/src/rust/frb_generated.dart';

bool _rustReady = false;

/// Binding + Rust bridge setup, safe to call from every test file (all files
/// run in one app via tool/test_all.sh).
void setUpIntegration() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (_rustReady) return;
    await RustLib.init();
    _rustReady = true;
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
