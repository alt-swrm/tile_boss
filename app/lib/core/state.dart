import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../src/rust/api/image.dart';
import 'album.dart';
import 'rust_image.dart';

export 'project.dart';

/// Longest side of the on-screen preview decoded from a source photo.
const previewMaxSide = 2048;

/// A decoded source photo (full-res stays in Rust) and its GPU preview.
class Photo {
  Photo({required this.source, required this.preview, required this.previewMs});

  final SourceImage source;
  final ui.Image preview;
  final int previewMs;

  String get path => source.path;

  String get name => path.split(RegExp(r'[/\\]')).last;

  void dispose() {
    source.dispose();
    preview.dispose();
  }
}

/// Every photo opened in this session, by path.
class PhotoLibraryState {
  const PhotoLibraryState({
    this.photos = const {},
    this.loading = 0,
    this.error,
    this.selected,
  });

  final Map<String, Photo> photos;

  /// Number of photos currently decoding.
  final int loading;
  final Object? error;

  /// Photo shown on the Photos tab.
  final String? selected;

  Photo? get selectedPhoto => photos[selected];
}

class PhotoLibrary extends Notifier<PhotoLibraryState> {
  /// Owned photos (Riverpod forbids reading `state` in onDispose).
  final _owned = <String, Photo>{};

  @override
  PhotoLibraryState build() {
    ref.onDispose(() {
      for (final p in _owned.values) {
        p.dispose();
      }
      _owned.clear();
    });
    return const PhotoLibraryState();
  }

  /// Decode [path] unless already open; returns the photo or null on error.
  Future<Photo?> open(String path, {bool select = true}) async {
    final existing = _owned[path];
    if (existing != null) {
      if (select) state = _copy(selected: path);
      return existing;
    }
    state = _copy(loading: state.loading + 1, error: null);
    try {
      final source = await openImage(path: path);
      final preview = await source.preview(maxSide: previewMaxSide);
      final image = await previewToUiImage(preview);
      final photo = Photo(
        source: source,
        preview: image,
        previewMs: preview.elapsedMs,
      );
      _owned[path] = photo;
      state = _copy(
        loading: state.loading - 1,
        selected: select ? path : state.selected,
      );
      return photo;
    } catch (e) {
      state = _copy(loading: state.loading - 1, error: e);
      return null;
    }
  }

  void select(String path) => state = _copy(selected: path);

  PhotoLibraryState _copy({
    int? loading,
    Object? error = _keep,
    String? selected,
  }) => PhotoLibraryState(
    photos: Map.unmodifiable(_owned),
    loading: loading ?? state.loading,
    error: identical(error, _keep) ? state.error : error,
    selected: selected ?? state.selected,
  );
}

const _keep = Object();

final photoLibraryProvider = NotifierProvider<PhotoLibrary, PhotoLibraryState>(
  PhotoLibrary.new,
);

class ExportSettingsNotifier extends Notifier<ExportSettings> {
  @override
  ExportSettings build() => defaultExportSettings(outDir: '');

  void set(ExportSettings s) => state = s;
}

final exportSettingsProvider =
    NotifierProvider<ExportSettingsNotifier, ExportSettings>(
      ExportSettingsNotifier.new,
    );

extension ExportSettingsCopy on ExportSettings {
  ExportSettings copyWith({
    String? outDir,
    int? dpi,
    OutputFormat? format,
    int? jpegQuality,
    String? filePrefix,
  }) => ExportSettings(
    outDir: outDir ?? this.outDir,
    dpi: dpi ?? this.dpi,
    format: format ?? this.format,
    jpegQuality: jpegQuality ?? this.jpegQuality,
    filePrefix: filePrefix ?? this.filePrefix,
  );
}
