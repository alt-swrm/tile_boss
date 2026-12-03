import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../src/rust/api/image.dart';
import 'album.dart';
import 'rust_image.dart';
import 'settings.dart';

export 'project.dart';
export 'settings.dart';

/// Longest side of the on-screen preview decoded from a source photo.
const previewMaxSide = 2048;

/// An opened source photo (preview-size pixels in Rust, full size read only
/// by the exporter) and its GPU preview.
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
    // Already decoding: share that load instead of starting another.
    final inFlight = _inFlight[path];
    if (inFlight != null) {
      final photo = await inFlight;
      if (photo != null && select) state = _copy(selected: path);
      return photo;
    }
    final load = _load(path, select);
    _inFlight[path] = load;
    try {
      return await load;
    } finally {
      _inFlight.remove(path);
    }
  }

  final _inFlight = <String, Future<Photo?>>{};

  Future<Photo?> _load(String path, bool select) async {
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
      failed.remove(path);
      state = _copy(
        loading: state.loading - 1,
        selected: select ? path : state.selected,
      );
      return photo;
    } catch (e) {
      failed.add(path);
      state = _copy(loading: state.loading - 1, error: e);
      return null;
    }
  }

  void select(String path) => state = _copy(selected: path);

  /// Paths whose last open failed (so automatic re-opening does not loop).
  final failed = <String>{};

  /// Close [path] and free its memory. The selection moves to the
  /// neighbouring photo.
  void remove(String path) {
    final photo = _owned[path];
    if (photo == null) return;
    final order = _owned.keys.toList();
    final i = order.indexOf(path);
    _owned.remove(path);
    photo.dispose();
    final rest = _owned.keys.toList();
    final selected = state.selected != path
        ? state.selected
        : (rest.isEmpty ? null : rest[i.clamp(0, rest.length - 1)]);
    state = PhotoLibraryState(
      photos: Map.unmodifiable(_owned),
      loading: state.loading,
      error: state.error,
      selected: selected,
    );
  }

  /// Close every photo and free their memory.
  void closeAll() {
    for (final p in _owned.values) {
      p.dispose();
    }
    _owned.clear();
    state = PhotoLibraryState(loading: state.loading, error: state.error);
  }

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

/// Export settings, remembered between sessions.
class ExportSettingsNotifier extends PersistedNotifier<ExportSettings> {
  @override
  String get key => 'export';
  @override
  ExportSettings get fallback => defaultExportSettings(outDir: '');
  @override
  ExportSettings decode(Object? json) {
    final m = (json as Map).cast<String, dynamic>();
    return fallback.copyWith(
      outDir: m['outDir'] as String?,
      dpi: m['dpi'] as int?,
      format: m['format'] == null
          ? null
          : OutputFormat.values.byName(m['format'] as String),
      jpegQuality: m['jpegQuality'] as int?,
      filePrefix: m['filePrefix'] as String?,
      photosAtOnce: m['photosAtOnce'] as int?,
    );
  }

  @override
  Object? encode(ExportSettings s) => {
    'outDir': s.outDir,
    'dpi': s.dpi,
    'format': s.format.name,
    'jpegQuality': s.jpegQuality,
    'filePrefix': s.filePrefix,
    'photosAtOnce': s.photosAtOnce,
  };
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
    int? photosAtOnce,
  }) => ExportSettings(
    outDir: outDir ?? this.outDir,
    dpi: dpi ?? this.dpi,
    format: format ?? this.format,
    jpegQuality: jpegQuality ?? this.jpegQuality,
    filePrefix: filePrefix ?? this.filePrefix,
    photosAtOnce: photosAtOnce ?? this.photosAtOnce,
  );
}
