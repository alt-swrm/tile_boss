import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state.dart';
import '../../core/widgets/glass_card.dart';

const imageTypes = XTypeGroup(
  label: 'Images',
  extensions: ['jpg', 'jpeg', 'png', 'webp', 'tif', 'tiff'],
  mimeTypes: ['image/jpeg', 'image/png', 'image/webp', 'image/tiff'],
);

/// Open a photo, decode it in Rust, show a downscaled preview.
class PreviewPage extends ConsumerWidget {
  const PreviewPage({super.key});

  Future<void> _pickAndOpen(WidgetRef ref) async {
    final file = await openFile(acceptedTypeGroups: const [imageTypes]);
    if (file == null) return;
    await ref.read(photoProvider.notifier).open(file.path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final state = ref.watch(photoProvider);
    final photo = state.photo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: GlassCard(
            padding: const EdgeInsets.all(16),
            child: state.loading
                ? const Center(child: CircularProgressIndicator())
                : photo == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.photo_outlined,
                          size: 64,
                          color: text.bodyMedium?.color,
                        ),
                        const SizedBox(height: 12),
                        Text('Open a photo to start', style: text.titleMedium),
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
          ),
        ),
        const SizedBox(height: 16),
        if (photo != null) _InfoRow(photo: photo),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              state.error.toString(),
              style: text.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        const SizedBox(height: 16),
        Center(
          child: FilledButton.icon(
            key: const Key('open-photo'),
            onPressed: state.loading ? null : () => _pickAndOpen(ref),
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('Open photo'),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.photo});

  final Photo photo;

  @override
  Widget build(BuildContext context) {
    final s = photo.source;
    final mp = s.width * s.height / 1e6;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        InfoChip(icon: Icons.aspect_ratio, label: '${s.width} × ${s.height}'),
        InfoChip(icon: Icons.grid_on, label: '${mp.toStringAsFixed(1)} MP'),
        InfoChip(icon: Icons.memory, label: 'decode ${s.decodeMs} ms'),
        InfoChip(icon: Icons.compress, label: 'preview ${photo.previewMs} ms'),
      ],
    );
  }
}

/// Small glass pill with an icon and a label.
class InfoChip extends StatelessWidget {
  const InfoChip({
    super.key,
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => GlassCard(
    radius: 999,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: color)),
      ],
    ),
  );
}
