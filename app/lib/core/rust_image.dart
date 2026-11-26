import 'dart:async';
import 'dart:ui' as ui;

import '../src/rust/api/image.dart';

/// Upload an RGBA preview buffer from Rust into a GPU-backed [ui.Image].
Future<ui.Image> previewToUiImage(PreviewImage preview) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    preview.rgba,
    preview.width,
    preview.height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  return completer.future;
}
