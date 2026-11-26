import 'dart:io';

import 'package:flutter/scheduler.dart';

/// With `TB_FRAME_LOG=1` in the environment, prints the number of frames
/// rendered and their average build/raster times every 5 seconds (also in
/// release builds), to check how often the app really renders.
void maybeStartFrameLog() {
  if (Platform.environment['TB_FRAME_LOG'] != '1') return;
  var frames = 0;
  var buildUs = 0;
  var rasterUs = 0;
  final clock = Stopwatch()..start();
  SchedulerBinding.instance.addTimingsCallback((timings) {
    for (final t in timings) {
      frames++;
      buildUs += t.buildDuration.inMicroseconds;
      rasterUs += t.rasterDuration.inMicroseconds;
    }
    if (clock.elapsedMilliseconds >= 5000) {
      final secs = clock.elapsedMilliseconds / 1000;
      final n = frames == 0 ? 1 : frames;
      stdout.writeln(
        'TB_FRAMES fps=${(frames / secs).toStringAsFixed(1)} '
        'build=${(buildUs / n / 1000).toStringAsFixed(2)}ms '
        'raster=${(rasterUs / n / 1000).toStringAsFixed(2)}ms',
      );
      frames = buildUs = rasterUs = 0;
      clock.reset();
    }
  });
}
