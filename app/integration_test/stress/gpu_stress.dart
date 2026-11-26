// GPU stress scenario for reproducing the Linux freeze (Mesa GL deadlock
// between GTK compositing and Flutter's raster thread). Not part of
// tool/test_all.sh; run it on the real display through tool/gpu_stress.sh,
// which watches for freezes and compares driver/renderer configurations.
//
// --dart-define=TB_STRESS_SECONDS=<n>  (default 300)
// --dart-define=TB_STRESS_DIR=<folder> (default: generated photos)

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/debug.dart';
import 'package:tile_boss/core/file_dialogs.dart';
import 'package:tile_boss/core/state.dart';
import 'package:tile_boss/features/browser/thumbnail_cache.dart';

import '../support.dart';

const _seconds = int.fromEnvironment('TB_STRESS_SECONDS', defaultValue: 300);
const _dir = String.fromEnvironment('TB_STRESS_DIR');

/// Real window control (debug builds of the Linux runner only).
const _window = MethodChannel('tile_boss/debug_window');

/// Generated photos are kept between runs (generating takes a while).
final _generated = Directory(
  '${Directory.systemTemp.path}/tile_boss_stress_photos',
);
const _generatedCount = 150;

void main() {
  setUpIntegration();
  final binding = IntegrationTestWidgetsFlutterBinding.instance;

  testWidgets('gpu stress', timeout: const Timeout(Duration(hours: 2)), (
    tester,
  ) async {
    // Behave like the real app: frames all the time, animated background.
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
    debugAnimateBackground = true;

    Future<void> live(int ms) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 16)),
        );
        await tester.pump();
      }
    }

    final dir = _dir.isNotEmpty ? _dir : _generated.path;
    if (_dir.isEmpty) {
      await tester.runAsync(() async {
        _generated.createSync(recursive: true);
        for (var i = 0; i < _generatedCount; i++) {
          final f = File(
            '${_generated.path}/stress_${i.toString().padLeft(3, '0')}.png',
          );
          if (!f.existsSync()) await writeTestPng(1600, 1067, path: f.path);
        }
      });
    }

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TileBossApp(),
      ),
    );
    await live(500);
    // Shader image filters exist only on Impeller: tells the script which
    // renderer actually ran.
    debugPrint(
      'STRESS renderer=${ui.ImageFilter.isShaderFilterSupported ? 'impeller' : 'skia'}',
    );

    final start = DateTime.now();
    final sizes = ThumbSize.values;
    var round = 0;
    while (DateTime.now().difference(start).inSeconds < _seconds) {
      round++;
      // Fresh uploads every round: empty cache, different thumbnail size.
      container.read(thumbnailCacheProvider).clear();
      container
          .read(pickerSettingsProvider.notifier)
          .set(PickerSettings(thumbSize: sizes[round % sizes.length]));
      container
          .read(lastDirsProvider.notifier)
          .remember(DialogKind.photos, dir, isDirectory: true);

      await tester.tap(find.text('Photos'));
      await live(150);
      await tester.tap(find.byKey(const Key('open-photo')));
      // Resize / maximize the real window while thumbnails decode and
      // upload: the embedder then syncs frame sizes between GTK (main
      // thread) and the raster thread, where the freeze happened.
      const windowSizes = [
        [1280, 720],
        [1600, 1000],
        [1000, 700],
        [1920, 1080],
      ];
      for (var k = 0; k < 6; k++) {
        await tester.runAsync(
          () => k.isEven
              ? _window.invokeMethod('maximize')
              : _window.invokeMethod(
                  'resize',
                  windowSizes[(round + k) % windowSizes.length],
                ),
        );
        await live(180);
      }
      await live(300);

      // Focus several photos: each loads a 1024 px preview texture.
      final thumbs = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('/'),
      );
      var n = thumbs.evaluate().length;
      for (var i = 0; i < 6; i++) {
        // Resizing reflows the grid: count again before every tap.
        n = thumbs.evaluate().length;
        if (n == 0) break;
        await tester.tap(thumbs.at((i * 3) % n), warnIfMissed: false);
        await live(
          450,
        ); // longer than the double-click window (opens the photo)
      }
      // Scroll through the grid (more tiles → more uploads).
      final grid = find.byType(GridView);
      if (grid.evaluate().isNotEmpty) {
        for (var i = 0; i < 4; i++) {
          await tester.drag(
            grid.first,
            const Offset(0, -600),
            warnIfMissed: false,
          );
          await live(250);
        }
      }
      if (find.text('Cancel').evaluate().isNotEmpty) {
        await tester.tap(find.text('Cancel'));
      }
      await live(300);

      for (final tab in ['Album', 'Spreads', 'Photos']) {
        await tester.tap(find.text(tab));
        await live(200);
      }
      final elapsed = DateTime.now().difference(start).inSeconds;
      // Read by tool/gpu_stress.sh.
      debugPrint('STRESS round=$round elapsed=${elapsed}s thumbs=$n');
    }
    debugPrint('STRESS done rounds=$round');
  });
}
