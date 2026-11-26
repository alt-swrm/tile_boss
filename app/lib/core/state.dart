import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../src/rust/api/image.dart';
import 'album.dart';
import 'rust_image.dart';

/// Longest side of the on-screen preview decoded from the source photo.
const previewMaxSide = 2048;

/// A decoded source photo (full-res stays in Rust) and its GPU preview.
class Photo {
  Photo({required this.source, required this.preview, required this.previewMs});

  final SourceImage source;
  final ui.Image preview;
  final int previewMs;

  void dispose() {
    source.dispose();
    preview.dispose();
  }
}

/// Current photo plus loading/error state; a failed open keeps the old photo.
class PhotoState {
  const PhotoState({this.photo, this.loading = false, this.error});

  final Photo? photo;
  final bool loading;
  final Object? error;
}

class PhotoNotifier extends Notifier<PhotoState> {
  /// Owned photo (Riverpod forbids reading `state` in onDispose).
  Photo? _current;

  @override
  PhotoState build() {
    ref.onDispose(() => _current?.dispose());
    return const PhotoState();
  }

  Future<void> open(String path) async {
    final previous = _current;
    state = PhotoState(photo: previous, loading: true);
    try {
      final source = await openImage(path: path);
      final preview = await source.preview(maxSide: previewMaxSide);
      final image = await previewToUiImage(preview);
      _current = Photo(
        source: source,
        preview: image,
        previewMs: preview.elapsedMs,
      );
      state = PhotoState(photo: _current);
      previous?.dispose();
    } catch (e) {
      state = PhotoState(photo: previous, error: e);
    }
  }
}

final photoProvider = NotifierProvider<PhotoNotifier, PhotoState>(
  PhotoNotifier.new,
);

class TemplateNotifier extends Notifier<AlbumTemplate> {
  @override
  AlbumTemplate build() => albumPresets().first;

  void set(AlbumTemplate t) => state = t;
}

final templateProvider = NotifierProvider<TemplateNotifier, AlbumTemplate>(
  TemplateNotifier.new,
);

/// The current template resolved, or the error explaining why it is invalid.
final resolvedSpreadProvider =
    Provider<({ResolvedSpread? spread, String? error})>((ref) {
      final t = ref.watch(templateProvider);
      try {
        return (spread: resolveTemplate(template: t), error: null);
      } catch (e) {
        return (spread: null, error: e.toString());
      }
    });

class ExportSettingsNotifier extends Notifier<ExportSettings> {
  @override
  ExportSettings build() => defaultExportSettings(outDir: '');

  void set(ExportSettings s) => state = s;
}

final exportSettingsProvider =
    NotifierProvider<ExportSettingsNotifier, ExportSettings>(
      ExportSettingsNotifier.new,
    );

class GapModeNotifier extends Notifier<GapMode> {
  @override
  GapMode build() => GapMode.window;

  void set(GapMode m) => state = m;
}

final gapModeProvider = NotifierProvider<GapModeNotifier, GapMode>(
  GapModeNotifier.new,
);

/// Photo laid over every pocket of the spread (single group for now).
class PlacedPhoto {
  const PlacedPhoto({
    required this.photo,
    required this.slotIds,
    required this.mappings,
    required this.placement,
  });

  final Photo photo;
  final List<String> slotIds;
  final List<TileMapping> mappings;
  final Placement placement;

  double get effectiveDpi => 25.4 / placement.mmPerPx;
}

final placedPhotoProvider = Provider<PlacedPhoto?>((ref) {
  final photo = ref.watch(photoProvider).photo;
  final spread = ref.watch(resolvedSpreadProvider).spread;
  if (photo == null || spread == null) return null;
  final template = ref.watch(templateProvider);
  final mode = ref.watch(gapModeProvider);
  final ids = [for (final s in spread.slots) s.id];
  return PlacedPhoto(
    photo: photo,
    slotIds: ids,
    mappings: tileMappings(template: template, slotIds: ids, mode: mode),
    placement: autoPlacement(
      template: template,
      slotIds: ids,
      mode: mode,
      imageWidth: photo.source.width,
      imageHeight: photo.source.height,
    ),
  );
});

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
