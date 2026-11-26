import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/file_dialogs.dart';
import '../../core/state.dart';
import '../../core/widgets/error_details.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/info_chip.dart';

const imageTypes = XTypeGroup(
  label: 'Images',
  extensions: [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'tif',
    'tiff',
    'heic',
    'heif',
    'hif',
  ],
  mimeTypes: [
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/tiff',
    'image/heic',
    'image/heif',
  ],
);

/// Library beside the preview from this content width on.
const _sideLibraryWidth = 860.0;

/// Pick photos (several at once) and open them in the library.
Future<void> pickPhotos(BuildContext context, WidgetRef ref) async {
  // Read providers before awaiting: the page may be rebuilt (e.g. the window
  // resized across a layout breakpoint) while the picker is open, and its
  // `ref` is then unusable.
  final lib = ref.read(photoLibraryProvider.notifier);
  final paths = await FileDialogs.pickPhotos(context, ref, const [imageTypes]);
  for (final (i, p) in paths.indexed) {
    await lib.open(p, select: i == 0);
  }
}

/// Remove a photo from the library. When spreads use it, ask first and take
/// it off those pockets too (undoable; undo also brings the photo back).
Future<void> removePhoto(
  BuildContext context,
  WidgetRef ref,
  String path,
) async {
  final project = ref.read(projectProvider.notifier);
  final library = ref.read(photoLibraryProvider.notifier);
  final used = project.spreadsUsing(path);
  if (used.isNotEmpty) {
    final name = path.split(RegExp(r'[/\\]')).last;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('remove-photo-dialog'),
        title: const Text('Remove photo?'),
        content: Text(
          '“$name” is placed on spread${used.length == 1 ? '' : 's'} ${used.join(', ')}. '
          'Removing it also empties those pockets. You can undo this on the Spreads tab.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm-remove-photo'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    project.removePhotoEverywhere(path);
  }
  library.remove(path);
}

/// Photo library: everything opened this session, one shown large.
class PhotosPage extends ConsumerWidget {
  const PhotosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final lib = ref.watch(photoLibraryProvider);
    final photo = lib.selectedPhoto;

    final preview = GlassCard(
      padding: const EdgeInsets.all(16),
      child: photo == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (lib.loading > 0)
                    const CircularProgressIndicator()
                  else
                    Icon(
                      Icons.photo_outlined,
                      size: 64,
                      color: text.bodyMedium?.color,
                    ),
                  const SizedBox(height: 12),
                  Text('Open photos to start', style: text.titleMedium),
                ],
              ),
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: RawImage(
                key: const Key('preview'),
                image: photo.preview,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            ),
    );

    final details = [
      if (photo != null) ...[
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            InfoChip(icon: Icons.image_outlined, label: photo.name),
            InfoChip(
              icon: Icons.aspect_ratio,
              label: '${photo.source.width} × ${photo.source.height}',
            ),
            InfoChip(
              icon: Icons.grid_on,
              label:
                  '${(photo.source.width * photo.source.height / 1e6).toStringAsFixed(1)} MP',
            ),
            InfoChip(
              icon: Icons.memory,
              label: 'decode ${photo.source.decodeMs} ms',
            ),
          ],
        ),
      ],
      if (lib.error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ErrorDetails(title: 'Cannot open photo', error: lib.error!),
        ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final side = c.maxWidth >= _sideLibraryWidth;
        final previewColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: preview),
            ...details,
          ],
        );
        if (side) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: previewColumn),
              const SizedBox(width: 16),
              const SizedBox(width: 340, child: _Library(vertical: true)),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: previewColumn),
            const SizedBox(height: 12),
            const SizedBox(height: 168, child: _Library(vertical: false)),
          ],
        );
      },
    );
  }
}

/// Scrollable thumbnails of the library: a grid beside the preview, or a
/// strip below it (the mouse wheel scrolls the strip sideways).
class _Library extends ConsumerStatefulWidget {
  const _Library({required this.vertical});

  final bool vertical;

  @override
  ConsumerState<_Library> createState() => _LibraryState();
}

class _LibraryState extends ConsumerState<_Library> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Vertical wheel → horizontal scroll for the strip.
  void _onWheel(PointerSignalEvent e) {
    if (widget.vertical || e is! PointerScrollEvent || !_scroll.hasClients) {
      return;
    }
    final delta = e.scrollDelta.dy != 0 ? e.scrollDelta.dy : e.scrollDelta.dx;
    final pos = _scroll.position;
    _scroll.jumpTo(
      (pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final lib = ref.watch(photoLibraryProvider);
    final photos = lib.photos.values.toList();

    Widget tile(Photo p) => _PhotoTile(
      key: ValueKey('library:${p.path}'),
      photo: p,
      selected: p.path == lib.selected,
      onTap: () => ref.read(photoLibraryProvider.notifier).select(p.path),
      onRemove: () => removePhoto(context, ref, p.path),
    );

    final Widget list = photos.isEmpty
        ? Center(child: Text('No photos yet', style: text.bodyMedium))
        : Listener(
            onPointerSignal: _onWheel,
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: widget.vertical
                  ? GridView.builder(
                      key: const Key('photo-library'),
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(0, 0, 12, 0),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 150,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      itemCount: photos.length,
                      itemBuilder: (_, i) => tile(photos[i]),
                    )
                  : ListView.separated(
                      key: const Key('photo-library'),
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: photos.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) =>
                          AspectRatio(aspectRatio: 1, child: tile(photos[i])),
                    ),
            ),
          );

    return GlassCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  photos.isEmpty ? 'Library' : 'Library · ${photos.length}',
                  key: const Key('library-title'),
                  style: text.titleSmall,
                ),
              ),
              if (lib.loading > 0)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              FilledButton.icon(
                key: const Key('open-photo'),
                onPressed: () => pickPhotos(context, ref),
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Add photos'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(child: list),
        ],
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    super.key,
    required this.photo,
    required this.selected,
    required this.onTap,
    required this.onRemove,
  });

  final Photo photo;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: photo.name,
      waitDuration: const Duration(milliseconds: 700),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              width: 2.5,
              color: selected ? scheme.primary : Colors.transparent,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: RawImage(image: photo.preview, fit: BoxFit.cover),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: const CircleBorder(),
                  child: InkWell(
                    key: Key('remove-photo:${photo.name}'),
                    customBorder: const CircleBorder(),
                    onTap: onRemove,
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.close, size: 16, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
