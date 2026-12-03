import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/frame_log.dart';
import 'features/home/open_docs.dart';
import 'src/rust/frb_generated.dart';

Future<void> main(List<String> args) async {
  await RustLib.init();
  runApp(
    ProviderScope(
      overrides: [launchArgsProvider.overrideWithValue(args)],
      child: const TileBossApp(),
    ),
  );
  maybeStartFrameLog();
}
