import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform_keys.dart';
import '../../core/album.dart';
import '../../core/file_dialogs.dart';
import '../../core/state.dart';
import '../../src/rust/api/browse.dart';
import '../../src/rust/browse.dart';
import '../../core/widgets/error_details.dart';
import 'thumbnail_cache.dart';

enum _Sort { name, date }

/// Built-in photo picker with thumbnails and a large preview.
/// Resolves to the chosen paths, or null when cancelled.
class PhotoBrowser extends ConsumerStatefulWidget {
  const PhotoBrowser({
    super.key,
    required this.initialDir,
    this.multiple = true,
  });

  final String initialDir;
  final bool multiple;

  static Future<List<String>?> show(
    BuildContext context, {
    required String initialDir,
    bool multiple = true,
  }) => showDialog<List<String>>(
    context: context,
    builder: (_) => PhotoBrowser(initialDir: initialDir, multiple: multiple),
  );

  @override
  ConsumerState<PhotoBrowser> createState() => _PhotoBrowserState();
}

class _PhotoBrowserState extends ConsumerState<PhotoBrowser> {
  late final List<UserPlace> _places = userPlaces();
  DirListing? _listing;
  Object? _error;
  bool _loading = false;
  _Sort _sort = _Sort.name;

  /// Show videos / unsupported files that only pretend to be photos.
  bool _showOthers = false;
  final _selected = <String>{};
  String? _focused;
  int? _anchor;
  String? _lastTapPath;
  DateTime _lastTapAt = DateTime(0);

  @override
  void initState() {
    super.initState();
    _open(widget.initialDir);
  }

  Future<void> _open(String dir) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final listing = await listDir(
        path: dir,
        showHidden: ref.read(pickerSettingsProvider).showHidden,
      );
      if (!mounted) return;
      // Reopen here next time (also after Cancel, and in later runs).
      ref
          .read(lastDirsProvider.notifier)
          .remember(DialogKind.photos, listing.path, isDirectory: true);
      setState(() {
        _listing = listing;
        _selected.clear();
        _focused = null;
        _anchor = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<DirEntry> get _folders => [...?_listing?.entries.where((e) => e.isDir)];

  /// Openable: recognised photos, plus unknown content the decoder may handle.
  static bool _isPhoto(DirEntry e) =>
      !e.isDir && (e.kind == 'photo' || e.kind == 'unknown');

  /// Files with a photo extension whose content is something else.
  List<DirEntry> get _others => [
    ...?_listing?.entries.where((e) => !e.isDir && !_isPhoto(e)),
  ];

  List<DirEntry> get _images {
    final list = [...?_listing?.entries.where(_isPhoto)];
    if (_sort == _Sort.date) {
      list.sort((a, b) => b.modifiedMs.compareTo(a.modifiedMs));
    }
    return list;
  }

  void _tapImage(List<DirEntry> images, int i) {
    final path = images[i].path;
    final now = DateTime.now();
    final doubleTap =
        path == _lastTapPath &&
        now.difference(_lastTapAt) < const Duration(milliseconds: 400);
    _lastTapPath = path;
    _lastTapAt = now;
    if (doubleTap) {
      _confirm(only: path);
      return;
    }
    final keys = HardwareKeyboard.instance;
    setState(() {
      if (widget.multiple && keys.isShiftPressed && _anchor != null) {
        final (a, b) = (_anchor!.clamp(0, images.length - 1), i);
        _selected.addAll([
          for (var k = a < b ? a : b; k <= (a < b ? b : a); k++) images[k].path,
        ]);
      } else if (widget.multiple &&
          (keys.isControlPressed || keys.isMetaPressed)) {
        _selected.contains(path) ? _selected.remove(path) : _selected.add(path);
        _anchor = i;
      } else {
        _selected
          ..clear()
          ..add(path);
        _anchor = i;
      }
      _focused = path;
    });
  }

  void _selectAll() {
    if (!widget.multiple) return;
    setState(() => _selected.addAll(_images.map((e) => e.path)));
  }

  void _confirm({String? only}) {
    final order = _images.map((e) => e.path).toList();
    final chosen = only != null
        ? [only]
        : (_selected.isEmpty && _focused != null
              ? [_focused!]
              : order.where(_selected.contains).toList());
    if (chosen.isEmpty) return;
    Navigator.of(context).pop(chosen);
  }

  void _up() {
    final parent = _listing?.parent;
    if (parent != null && parent != _listing!.path) _open(parent);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(pickerSettingsProvider);
    final images = _images;
    final focusedEntry = _listing?.entries
        .where((e) => e.path == _focused)
        .firstOrNull;
    final focusedIsPhoto = focusedEntry != null && _isPhoto(focusedEntry);
    final count = _selected.isEmpty && focusedIsPhoto ? 1 : _selected.length;
    final hiddenOthers = _showOthers ? 0 : _others.length;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): _confirm,
        const SingleActivator(LogicalKeyboardKey.backspace): _up,
        PlatformKeys.up: _up,
        PlatformKeys.primary(LogicalKeyboardKey.keyA): _selectAll,
      },
      child: Focus(
        autofocus: true,
        child: Dialog(
          key: const Key('photo-browser'),
          insetPadding: const EdgeInsets.all(24),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1500, maxHeight: 1000),
            child: SizedBox.expand(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Sidebar(
                    places: _places,
                    current: _listing?.path,
                    onOpen: _open,
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PathBar(
                          path: _listing?.path ?? widget.initialDir,
                          canGoUp:
                              _listing?.parent != null &&
                              _listing!.parent != _listing!.path,
                          onUp: _up,
                          onOpen: _open,
                          sort: _sort,
                          onSort: (s) => setState(() => _sort = s),
                          showHidden: settings.showHidden,
                          onShowHidden: (v) {
                            ref
                                .read(pickerSettingsProvider.notifier)
                                .set(settings.copyWith(showHidden: v));
                            if (_listing != null) _open(_listing!.path);
                          },
                          onRefresh: () =>
                              _open(_listing?.path ?? widget.initialDir),
                        ),
                        if (_loading)
                          const LinearProgressIndicator(minHeight: 2)
                        else
                          const SizedBox(height: 2),
                        Expanded(
                          child: _grid(settings.thumbSize.extent, images),
                        ),
                        const Divider(height: 1),
                        _footer(count, hiddenOthers),
                      ],
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: 320,
                    child: _PreviewPane(entry: focusedEntry),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _grid(double extent, List<DirEntry> images) {
    final text = Theme.of(context).textTheme;
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ErrorDetails(
            title: 'Cannot open this folder',
            error: _error!,
            subject: _listing?.path,
          ),
        ),
      );
    }
    final folders = _folders;
    final others = _showOthers ? _others : const <DirEntry>[];
    if (_listing != null &&
        folders.isEmpty &&
        images.isEmpty &&
        others.isEmpty) {
      return Center(
        child: Text('No photos or folders here', style: text.bodyLarge),
      );
    }
    return GridView.builder(
      key: ValueKey(_listing?.path),
      padding: const EdgeInsets.all(14),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: extent,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.82,
      ),
      itemCount: folders.length + images.length + others.length,
      itemBuilder: (context, i) {
        if (i < folders.length) {
          final f = folders[i];
          return _FolderTile(
            key: Key('folder:${f.name}'),
            entry: f,
            onOpen: () => _open(f.path),
          );
        }
        if (i >= folders.length + images.length) {
          final o = others[i - folders.length - images.length];
          return _OtherTile(
            key: Key('other:${o.name}'),
            entry: o,
            focused: _focused == o.path,
            onTap: () => setState(() => _focused = o.path),
          );
        }
        final k = i - folders.length;
        final e = images[k];
        return _ThumbTile(
          key: ValueKey(e.path),
          entry: e,
          extent: extent,
          selected: _selected.contains(e.path),
          focused: _focused == e.path,
          onTap: () => _tapImage(images, k),
        );
      },
    );
  }

  Widget _footer(int count, int hiddenOthers) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: [
          if (hiddenOthers > 0 || _showOthers && _others.isNotEmpty) ...[
            TextButton.icon(
              key: const Key('toggle-others'),
              onPressed: () => setState(() => _showOthers = !_showOthers),
              icon: Icon(
                _showOthers
                    ? Icons.visibility_off_outlined
                    : Icons.videocam_off_outlined,
                size: 18,
              ),
              label: Text(
                _showOthers
                    ? 'Hide non-photos'
                    : '$hiddenOthers non-photo file${hiddenOthers == 1 ? '' : 's'} hidden · Show',
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              count == 0
                  ? (widget.multiple
                        ? 'Click to select, ${PlatformKeys.primaryName}/Shift+click for more, double-click to open'
                        : 'Pick a photo')
                  : '$count selected',
              key: const Key('browser-selection'),
              style: text.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const Key('browser-open'),
            onPressed: count == 0 ? null : _confirm,
            icon: const Icon(Icons.check),
            label: Text(count > 1 ? 'Open $count photos' : 'Open'),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.places,
    required this.current,
    required this.onOpen,
  });

  final List<UserPlace> places;
  final String? current;
  final ValueChanged<String> onOpen;

  static IconData _icon(String kind) => switch (kind) {
    'home' => Icons.home_outlined,
    'pictures' => Icons.photo_library_outlined,
    'desktop' => Icons.desktop_windows_outlined,
    'downloads' => Icons.download_outlined,
    'drive' => Icons.usb_outlined,
    _ => Icons.computer_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 190,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              'Places',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          for (final p in places)
            ListTile(
              key: Key('place:${p.kind}:${p.label}'),
              dense: true,
              shape: const StadiumBorder(),
              selected: current == p.path,
              selectedTileColor: scheme.primaryContainer,
              leading: Icon(_icon(p.kind), size: 20),
              title: Text(p.label, overflow: TextOverflow.ellipsis),
              onTap: () => onOpen(p.path),
            ),
        ],
      ),
    );
  }
}

class _PathBar extends StatelessWidget {
  const _PathBar({
    required this.path,
    required this.canGoUp,
    required this.onUp,
    required this.onOpen,
    required this.sort,
    required this.onSort,
    required this.showHidden,
    required this.onShowHidden,
    required this.onRefresh,
  });

  final String path;
  final bool canGoUp;
  final VoidCallback onUp;
  final ValueChanged<String> onOpen;
  final _Sort sort;
  final ValueChanged<_Sort> onSort;
  final bool showHidden;
  final ValueChanged<bool> onShowHidden;
  final VoidCallback onRefresh;

  /// (label, full path) for each folder from the root down.
  List<(String, String)> get _crumbs {
    final sep = Platform.pathSeparator;
    final parts = path.split(sep).where((p) => p.isNotEmpty).toList();
    final out = <(String, String)>[if (path.startsWith(sep)) (sep, sep)];
    var acc = path.startsWith(sep) ? '' : null;
    for (final p in parts) {
      acc = acc == null ? p : '$acc$sep$p';
      out.add((
        p,
        path.startsWith(sep)
            ? '$sep${acc.substring(acc.startsWith(sep) ? 1 : 0)}'
            : acc,
      ));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final crumbs = _crumbs;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: Row(
        children: [
          IconButton(
            key: const Key('browser-up'),
            tooltip: 'Up (Backspace)',
            onPressed: canGoUp ? onUp : null,
            icon: const Icon(Icons.arrow_upward),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true, // keep the current folder visible
              child: Row(
                children: [
                  for (final (i, (label, p)) in crumbs.indexed) ...[
                    if (i > 0) const Icon(Icons.chevron_right, size: 18),
                    TextButton(
                      onPressed: i == crumbs.length - 1
                          ? null
                          : () => onOpen(p),
                      child: Text(label),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SegmentedButton<_Sort>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _Sort.name, label: Text('Name')),
              ButtonSegment(value: _Sort.date, label: Text('Newest')),
            ],
            selected: {sort},
            onSelectionChanged: (s) => onSort(s.first),
          ),
          IconButton(
            tooltip: showHidden ? 'Hide hidden files' : 'Show hidden files',
            onPressed: () => onShowHidden(!showHidden),
            icon: Icon(
              showHidden ? Icons.visibility : Icons.visibility_off_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({super.key, required this.entry, required this.onOpen});

  final DirEntry entry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onOpen,
      child: Column(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Icon(
                  Icons.folder_rounded,
                  size: 56,
                  color: scheme.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            entry.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Grid tile that loads its thumbnail through the shared cache.
class _ThumbTile extends ConsumerStatefulWidget {
  const _ThumbTile({
    super.key,
    required this.entry,
    required this.extent,
    required this.selected,
    required this.focused,
    required this.onTap,
  });

  final DirEntry entry;
  final double extent;
  final bool selected, focused;
  final VoidCallback onTap;

  @override
  ConsumerState<_ThumbTile> createState() => _ThumbTileState();
}

class _ThumbTileState extends ConsumerState<_ThumbTile> {
  ui.Image? _img;
  bool _failed = false;
  int? _side;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final side = (widget.extent * dpr).round().clamp(128, 512);
    if (side == _side) return;
    _side = side;
    final cache = ref.read(thumbnailCacheProvider);
    final e = widget.entry;
    final hit = cache.peek(ThumbnailCache.keyOf(e.path, e.modifiedMs, side));
    if (hit != null) {
      _set(hit);
      return;
    }
    cache.load(e.path, e.modifiedMs, side, wanted: () => mounted).then((img) {
      if (!mounted) {
        img?.dispose();
      } else if (img == null) {
        setState(() => _failed = true);
      } else {
        setState(() => _set(img));
      }
    });
  }

  void _set(ui.Image img) {
    _img?.dispose();
    _img = img;
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = widget.entry.name;
    final border = widget.selected
        ? scheme.primary
        : (widget.focused ? scheme.outline : Colors.transparent);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: widget.onTap,
      child: Column(
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: border, width: 2.5),
                color: widget.selected
                    ? scheme.primaryContainer.withValues(alpha: 0.6)
                    : null,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: _img != null
                        ? RawImage(
                            key: Key('thumb:$name'),
                            image: _img,
                            fit: BoxFit.cover,
                          )
                        : ColoredBox(
                            key: Key('thumb-pending:$name'),
                            color: scheme.surfaceContainerHighest.withValues(
                              alpha: 0.6,
                            ),
                            child: Center(
                              child: _failed
                                  ? Tooltip(
                                      message:
                                          'Cannot decode: click for details',
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        color: scheme.outline,
                                      ),
                                    )
                                  : const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                            ),
                          ),
                  ),
                  if (widget.selected)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: CircleAvatar(
                        radius: 11,
                        backgroundColor: scheme.primary,
                        child: Icon(
                          Icons.check,
                          size: 15,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// (icon, short label, explanation) for files that are not usable photos.
(IconData, String, String) _otherKind(DirEntry e) => switch (e.kind) {
  'video' => (
    Icons.videocam_outlined,
    'Video',
    'This file is a video, even though its name looks like a photo. Phone backup apps '
        'sometimes save videos (or the video part of motion photos) this way. '
        'Tile Boss can only use photos.',
  ),
  'unsupported-photo' => (
    Icons.hide_image_outlined,
    'AVIF',
    'This is an AVIF photo, which Tile Boss cannot open yet. Convert it to JPEG to use it.',
  ),
  _ => (
    Icons.do_not_disturb_on_outlined,
    'Empty',
    'This file has no image data, probably an incomplete copy.',
  ),
};

/// Dimmed tile for a file that only looks like a photo by its name.
class _OtherTile extends StatelessWidget {
  const _OtherTile({
    super.key,
    required this.entry,
    required this.focused,
    required this.onTap,
  });

  final DirEntry entry;
  final bool focused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, label, _) = _otherKind(entry);
    return Opacity(
      opacity: 0.6,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: focused ? scheme.outline : Colors.transparent,
                    width: 2.5,
                  ),
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 40, color: scheme.outline),
                    const SizedBox(height: 4),
                    Text(label, style: Theme.of(context).textTheme.labelMedium),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Large preview of the focused photo with its size and print resolution.
class _PreviewPane extends ConsumerWidget {
  const _PreviewPane({required this.entry});

  final DirEntry? entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final e = entry;
    if (e == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Select a photo to see it larger',
            textAlign: TextAlign.center,
            style: text.bodyMedium,
          ),
        ),
      );
    }
    if (!e.isDir && e.kind != 'photo' && e.kind != 'unknown') {
      final (icon, label, why) = _otherKind(e);
      return ListView(
        key: const Key('browser-preview'),
        padding: const EdgeInsets.all(16),
        children: [
          Icon(icon, size: 64, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(e.name, style: text.titleSmall),
          const SizedBox(height: 4),
          Text(
            '$label · ${(e.sizeBytes.toDouble() / 1e6).toStringAsFixed(1)} MB',
            style: text.bodySmall,
          ),
          const SizedBox(height: 12),
          Text(why, key: const Key('not-a-photo'), style: text.bodyMedium),
        ],
      );
    }
    return ListView(
      key: const Key('browser-preview'),
      padding: const EdgeInsets.all(16),
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: _BigPreview(key: ValueKey(e.path), entry: e),
        ),
        const SizedBox(height: 12),
        Text(e.name, style: text.titleSmall),
        const SizedBox(height: 6),
        FutureBuilder(
          key: ValueKey('info:${e.path}'),
          future: photoInfo(path: e.path),
          builder: (context, snap) {
            final info = snap.data;
            if (snap.hasError) {
              return ErrorDetails(
                title: 'Cannot read photo info',
                error: snap.error!,
                subject: e.path,
              );
            }
            if (info == null) {
              return const LinearProgressIndicator(minHeight: 2);
            }
            final dpi = _spreadDpi(ref, info);
            final scheme = Theme.of(context).colorScheme;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${info.width} × ${info.height}  ·  ${(info.width * info.height / 1e6).toStringAsFixed(1)} MP',
                  key: const Key('browser-dims'),
                  style: text.bodyMedium,
                ),
                Text(
                  '${(info.sizeBytes.toDouble() / 1e6).toStringAsFixed(1)} MB  ·  '
                  '${DateTime.fromMillisecondsSinceEpoch(e.modifiedMs).toString().substring(0, 16)}',
                  style: text.bodySmall,
                ),
                if (dpi != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        dpi < 200
                            ? Icons.warning_amber_rounded
                            : Icons.high_quality,
                        size: 18,
                        color: dpi < 200 ? scheme.error : scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Across the whole spread: ${dpi.round()} DPI',
                          style: text.bodySmall?.copyWith(
                            color: dpi < 200 ? scheme.error : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  /// Resolution if this photo covered every pocket of the current album.
  static double? _spreadDpi(WidgetRef ref, PhotoInfo info) {
    final spread = ref.read(resolvedSpreadProvider).spread;
    if (spread == null) return null;
    try {
      return inspectGroup(
        template: ref.read(templateProvider),
        slotIds: [for (final s in spread.slots) s.id],
        mode: GapMode.window,
        imageWidth: info.width,
        imageHeight: info.height,
      ).effectiveDpi;
    } catch (_) {
      return null;
    }
  }
}

class _BigPreview extends ConsumerStatefulWidget {
  const _BigPreview({super.key, required this.entry});

  final DirEntry entry;

  @override
  ConsumerState<_BigPreview> createState() => _BigPreviewState();
}

class _BigPreviewState extends ConsumerState<_BigPreview> {
  ui.Image? _img;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    ref
        .read(thumbnailCacheProvider)
        .load(e.path, e.modifiedMs, 1024, wanted: () => mounted)
        .then((img) {
          if (!mounted) {
            img?.dispose();
          } else {
            setState(() {
              _img = img;
              _error = img == null
                  ? ref.read(thumbnailCacheProvider).errorFor(e.path)
                  : null;
            });
          }
        });
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: _error != null
        ? SingleChildScrollView(
            child: ErrorDetails(
              title: 'Cannot decode photo',
              error: _error!,
              subject: widget.entry.path,
            ),
          )
        : _img == null
        ? const Center(child: CircularProgressIndicator())
        : RawImage(
            key: const Key('browser-big-preview'),
            image: _img,
            fit: BoxFit.contain,
          ),
  );
}
