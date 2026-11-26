import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../core/rust_image.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/gradient_background.dart';
import '../../src/rust/api/app.dart';
import '../../src/rust/api/image.dart';

/// Milestone 1: open a photo, decode it in Rust, show a downscaled preview.
class PreviewPage extends StatefulWidget {
  const PreviewPage({super.key});

  static const previewMaxSide = 2048;

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  static const _images = XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp', 'tif', 'tiff'],
    mimeTypes: ['image/jpeg', 'image/png', 'image/webp', 'image/tiff'],
  );

  SourceImage? _source;
  ui.Image? _preview;
  int? _previewMs;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _source?.dispose();
    _preview?.dispose();
    super.dispose();
  }

  Future<void> _pickAndOpen() async {
    final file = await openFile(acceptedTypeGroups: const [_images]);
    if (file == null) return;
    await openPath(file.path);
  }

  Future<void> openPath(String path) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final source = await openImage(path: path);
      final preview = await source.preview(maxSide: PreviewPage.previewMaxSide);
      final uiImage = await previewToUiImage(preview);
      if (!mounted) {
        source.dispose();
        uiImage.dispose();
        return;
      }
      setState(() {
        _source?.dispose();
        _preview?.dispose();
        _source = source;
        _preview = uiImage;
        _previewMs = preview.elapsedMs;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tile Boss',
                  style: text.displaySmall?.copyWith(
                    fontWeight: FontWeight.w300,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'One photo, many pockets.  ·  core v${coreVersion()}',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: GlassCard(
                    padding: const EdgeInsets.all(16),
                    child: _buildCanvas(text),
                  ),
                ),
                const SizedBox(height: 16),
                if (_source != null)
                  _InfoRow(source: _source!, previewMs: _previewMs),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: text.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Center(
                  child: FilledButton.icon(
                    key: const Key('open-photo'),
                    onPressed: _busy ? null : _pickAndOpen,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('Open photo'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCanvas(TextTheme text) {
    if (_busy) return const Center(child: CircularProgressIndicator());
    final preview = _preview;
    if (preview == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.photo_outlined, size: 64, color: text.bodyMedium?.color),
            const SizedBox(height: 12),
            Text('Open a photo to start', style: text.titleMedium),
          ],
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: RawImage(
        key: const Key('preview'),
        image: preview,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.source, required this.previewMs});

  final SourceImage source;
  final int? previewMs;

  @override
  Widget build(BuildContext context) {
    final mp = source.width * source.height / 1e6;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        _chip(Icons.aspect_ratio, '${source.width} × ${source.height}'),
        _chip(Icons.grid_on, '${mp.toStringAsFixed(1)} MP'),
        _chip(Icons.memory, 'decode ${source.decodeMs} ms'),
        if (previewMs != null) _chip(Icons.compress, 'preview $previewMs ms'),
      ],
    );
  }

  Widget _chip(IconData icon, String label) => GlassCard(
    radius: 999,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [Icon(icon, size: 16), const SizedBox(width: 6), Text(label)],
    ),
  );
}
