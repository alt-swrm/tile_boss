import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/file_dialogs.dart';

import '../../core/state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/info_chip.dart';

const imageTypes = XTypeGroup(
  label: 'Images',
  extensions: ['jpg', 'jpeg', 'png', 'webp', 'tif', 'tiff'],
  mimeTypes: ['image/jpeg', 'image/png', 'image/webp', 'image/tiff'],
);

/// Pick photos (several at once) and open them in the library.
Future<void> pickPhotos(BuildContext context, WidgetRef ref) async {
  final paths = await FileDialogs.pickPhotos(context, ref, const [imageTypes]);
  final lib = ref.read(photoLibraryProvider.notifier);
  for (final (i, p) in paths.indexed) {
    await lib.open(p, select: i == 0);
  }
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

    final library = GlassCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Expanded(
            child: lib.photos.isEmpty
                ? Text('No photos yet', style: text.bodyMedium)
                : ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final p in lib.photos.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Tooltip(
                            message: p.name,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => ref
                                  .read(photoLibraryProvider.notifier)
                                  .select(p.path),
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    width: 2,
                                    color: p.path == lib.selected
                                        ? Theme.of(context).colorScheme.primary
                                        : Colors.transparent,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: RawImage(
                                    image: p.preview,
                                    fit: BoxFit.cover,
                                    width: 96,
                                    height: 72,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(width: 12),
          if (lib.loading > 0)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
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
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: preview),
        const SizedBox(height: 12),
        if (photo != null)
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
        if (lib.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              lib.error.toString(),
              style: text.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        const SizedBox(height: 12),
        SizedBox(height: 104, child: library),
      ],
    );
  }
}
