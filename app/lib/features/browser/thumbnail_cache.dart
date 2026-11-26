import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/rust_image.dart';
import '../../src/rust/api/browse.dart';

/// Decoded thumbnails, most recently used kept, at most [capacity].
///
/// Callers get their own [ui.Image] clone (dispose it when done), so evicting
/// never pulls an image out from under a widget. At most [parallel] decodes
/// run at once, newest request first (what was just scrolled into view), and
/// requests no longer wanted when their turn comes are skipped.
class ThumbnailCache {
  ThumbnailCache({this.capacity = 400, this.parallel = 4});

  final int capacity;
  final int parallel;

  // Map literals keep insertion order (LinkedHashMap): oldest first.
  final _images = <String, ui.Image>{};
  final _pending = <String, Future<ui.Image?>>{};
  final _errors = <String, Object>{};
  final _waiting = <_Job>[];
  int _running = 0;
  bool _disposed = false;

  static String keyOf(String path, int modifiedMs, int side) =>
      '$path|$modifiedMs|$side';

  /// A clone of the cached thumbnail, if present.
  ui.Image? peek(String key) {
    final img = _images.remove(key);
    if (img == null) return null;
    _images[key] = img; // most recently used
    return img.clone();
  }

  /// Load (or reuse) a thumbnail; resolves to a clone, or null on failure /
  /// when skipped because [wanted] returned false.
  Future<ui.Image?> load(
    String path,
    int modifiedMs,
    int side, {
    bool Function()? wanted,
  }) async {
    final key = keyOf(path, modifiedMs, side);
    final cached = peek(key);
    if (cached != null) return cached;
    final pending = _pending[key] ??= _schedule(
      key,
      path,
      side,
      wanted ?? () => true,
    );
    final img = await pending;
    return img == null || _disposed ? null : img.clone();
  }

  Future<ui.Image?> _schedule(
    String key,
    String path,
    int side,
    bool Function() wanted,
  ) {
    final job = _Job(key, path, side, wanted);
    _waiting.add(job);
    _pump();
    return job.done.future;
  }

  void _pump() {
    while (_running < parallel && _waiting.isNotEmpty) {
      final job = _waiting.removeLast(); // newest first
      if (!job.wanted()) {
        _pending.remove(job.key);
        job.done.complete(null);
        continue;
      }
      _running++;
      _run(job).whenComplete(() {
        _running--;
        _pump();
      });
    }
  }

  Future<void> _run(_Job job) async {
    try {
      final preview = await thumbnail(path: job.path, maxSide: job.side);
      final img = await previewToUiImage(preview);
      if (_disposed) {
        img.dispose();
        job.done.complete(null);
        return;
      }
      _images[job.key] = img;
      _errors.remove(job.path);
      while (_images.length > capacity) {
        final oldest = _images.keys.first;
        _images.remove(oldest)!.dispose();
      }
      job.done.complete(img);
    } catch (e) {
      _errors[job.path] = e;
      job.done.complete(null);
    } finally {
      _pending.remove(job.key);
    }
  }

  /// Why the last thumbnail of [path] failed, if it did.
  Object? errorFor(String path) => _errors[path];

  /// Drop every cached thumbnail (used by the GPU stress test to force
  /// fresh texture uploads).
  void clear() {
    for (final img in _images.values) {
      img.dispose();
    }
    _images.clear();
  }

  int get length => _images.length;

  void dispose() {
    _disposed = true;
    for (final img in _images.values) {
      img.dispose();
    }
    _images.clear();
    for (final j in _waiting) {
      j.done.complete(null);
    }
    _waiting.clear();
  }
}

class _Job {
  _Job(this.key, this.path, this.side, this.wanted);

  final String key, path;
  final int side;
  final bool Function() wanted;
  final done = Completer<ui.Image?>();
}

final thumbnailCacheProvider = Provider<ThumbnailCache>((ref) {
  final cache = ThumbnailCache();
  ref.onDispose(cache.dispose);
  return cache;
});
