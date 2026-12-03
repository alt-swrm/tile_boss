import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform_keys.dart';
import '../../core/file_dialogs.dart';

import '../../core/album.dart';
import '../../core/state.dart';
import '../../core/viewport.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/info_chip.dart';
import '../photos/photos_page.dart' show imageTypes;

/// Lowest source resolution that still prints sharply.
const lowDpi = 200.0;

/// Pocket selection and assigning photos to it.
class SelectionPanel extends ConsumerWidget {
  const SelectionPanel({super.key, required this.spread});

  final ResolvedSpread spread;

  Future<void> _assign(
    BuildContext context,
    WidgetRef ref,
    String? path,
  ) async {
    // Read providers before awaiting: this widget may be rebuilt while the
    // picker is open, and its `ref` is then unusable.
    final editor = ref.read(editorProvider);
    final library = ref.read(photoLibraryProvider.notifier);
    final project = ref.read(projectProvider.notifier);
    final editorNotifier = ref.read(editorProvider.notifier);
    if (path == null) {
      final picked = await FileDialogs.pickPhotos(context, ref, const [
        imageTypes,
      ], multiple: false);
      if (picked.isEmpty) return;
      path = picked.first;
    }
    final photo = await library.open(path, select: false);
    if (photo == null) return;
    final g = project.assignPhoto(editor.spread, editor.selected, path);
    editorNotifier.setActiveGroup(g);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final editor = ref.watch(editorProvider);
    final photos = ref.watch(photoLibraryProvider.select((l) => l.photos));
    final notifier = ref.read(editorProvider.notifier);
    final ids = [for (final s in spread.slots) s.id];
    Set<String> page(PageSide side) => {
      for (final s in spread.slots.where((s) => s.page == side)) s.id,
    };
    final hasSel = editor.selected.isNotEmpty;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            hasSel
                ? '${editor.selected.length} pockets selected'
                : 'Select pockets',
            key: const Key('selection-title'),
            style: text.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Click a pocket; Shift/${PlatformKeys.primaryName}+click adds more, '
            '${PlatformKeys.label('A')} selects all.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ActionChip(
                key: const Key('select-all'),
                label: const Text('All'),
                onPressed: () => notifier.select(ids.toSet()),
              ),
              ActionChip(
                label: const Text('Left page'),
                onPressed: () => notifier.select(page(PageSide.left)),
              ),
              if (spread.spine != null)
                ActionChip(
                  label: const Text('Right page'),
                  onPressed: () => notifier.select(page(PageSide.right)),
                ),
              ActionChip(
                label: const Text('None'),
                onPressed: notifier.clearSelection,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: MenuAnchor(
                  menuChildren: [
                    for (final p in photos.values)
                      MenuItemButton(
                        leadingIcon: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: RawImage(
                            image: p.preview,
                            width: 40,
                            height: 30,
                            fit: BoxFit.cover,
                          ),
                        ),
                        onPressed: () => _assign(context, ref, p.path),
                        child: Text(p.name),
                      ),
                    MenuItemButton(
                      leadingIcon: const Icon(
                        Icons.add_photo_alternate_outlined,
                      ),
                      onPressed: () => _assign(context, ref, null),
                      child: const Text('Open photo…'),
                    ),
                  ],
                  builder: (context, controller, _) => FilledButton.icon(
                    key: const Key('assign-photo'),
                    onPressed: hasSel
                        ? () => controller.isOpen
                              ? controller.close()
                              : controller.open()
                        : null,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Put photo here'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Remove photo from selected pockets (Delete)',
                onPressed: hasSel
                    ? () => ref
                          .read(projectProvider.notifier)
                          .clearSlots(editor.spread, editor.selected)
                    : null,
                icon: const Icon(Icons.layers_clear_outlined),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Controls for the active photo group: gap mode, zoom, rotation, fit.
class GroupPanel extends ConsumerWidget {
  const GroupPanel({super.key, required this.group});

  final PlacedGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final spreadNo = ref.watch(editorProvider.select((e) => e.spread));
    final project = ref.read(projectProvider.notifier);
    final g = group.group;
    final info = group.info;
    final photo = group.photo;

    void setPlacement(Placement? p) =>
        project.updateGroup(spreadNo, group.index, g.copyWith(placement: p));

    Widget body;
    if (photo == null || info == null) {
      body = Text(
        'Photo not loaded: ${g.imagePath}',
        style: text.bodySmall?.copyWith(color: scheme.error),
      );
    } else {
      final auto = inspectGroup(
        template: ref.read(templateProvider),
        slotIds: g.slotIds,
        mode: g.mode,
        imageWidth: photo.source.width,
        imageHeight: photo.source.height,
      ).placement;
      final p = info.placement;
      final focus = _windowsCenter(info.mappings);
      final zoom = p.mmPerPx / auto.mmPerPx;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              InfoChip(
                key: const Key('group-dpi'),
                icon: info.effectiveDpi < lowDpi
                    ? Icons.warning_amber_rounded
                    : Icons.high_quality,
                label: '${info.effectiveDpi.round()} DPI',
                color: info.effectiveDpi < lowDpi ? scheme.error : null,
              ),
              InfoChip(
                icon: Icons.grid_view,
                label: '${g.slotIds.length} pockets',
              ),
            ],
          ),
          if (info.uncovered.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Not fully covered: ${info.uncovered.join(', ')}',
                style: text.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
          const SizedBox(height: 12),
          SegmentedButton<GapMode>(
            segments: const [
              ButtonSegment(
                value: GapMode.window,
                label: Text('Window'),
                tooltip: 'Lines stay straight across gaps',
              ),
              ButtonSegment(
                value: GapMode.split,
                label: Text('Split'),
                tooltip: 'No pixels lost under gaps',
              ),
            ],
            selected: {g.mode},
            onSelectionChanged: (s) =>
                project.setMode(spreadNo, group.index, s.first),
          ),
          const SizedBox(height: 8),
          _LabeledSlider(
            label: 'Zoom',
            valueText: '${(zoom * 100).round()}%',
            value: (math.log(zoom) / math.ln2).clamp(-1.0, 2.0),
            min: -1,
            max: 2,
            onChanged: (v) => setPlacement(
              PlacementMath.zoom(p, focus, math.pow(2, v) / zoom),
            ),
          ),
          _LabeledSlider(
            label: 'Rotate',
            valueText: '${p.rotationDeg.toStringAsFixed(1)}°',
            value: p.rotationDeg.clamp(-180.0, 180.0),
            min: -180,
            max: 180,
            divisions: 720,
            onChanged: (v) => setPlacement(PlacementMath.rotateTo(p, focus, v)),
          ),
          Row(
            children: [
              IconButton(
                tooltip: 'Rotate 90° left',
                onPressed: () => setPlacement(
                  PlacementMath.rotateTo(p, focus, p.rotationDeg - 90),
                ),
                icon: const Icon(Icons.rotate_left),
              ),
              IconButton(
                tooltip: 'Rotate 90° right',
                onPressed: () => setPlacement(
                  PlacementMath.rotateTo(p, focus, p.rotationDeg + 90),
                ),
                icon: const Icon(Icons.rotate_right),
              ),
              const Spacer(),
              TextButton.icon(
                key: const Key('fit-photo'),
                onPressed: g.placement == null
                    ? null
                    : () => setPlacement(null),
                icon: const Icon(Icons.fit_screen_outlined),
                label: const Text('Fit'),
              ),
            ],
          ),
          Text(
            'Drag the photo to move it; scroll or pinch to zoom.',
            style: text.bodySmall,
          ),
        ],
      );
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            photo?.name ?? g.imagePath.split(RegExp(r'[/\\]')).last,
            style: text.titleSmall,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          body,
        ],
      ),
    );
  }

  static Offset _windowsCenter(List<TileMapping> ms) {
    if (ms.isEmpty) return Offset.zero;
    var r = Rect.fromLTWH(
      ms[0].windowImage.x,
      ms[0].windowImage.y,
      ms[0].windowImage.width,
      ms[0].windowImage.height,
    );
    for (final m in ms.skip(1)) {
      r = r.expandToInclude(
        Rect.fromLTWH(
          m.windowImage.x,
          m.windowImage.y,
          m.windowImage.width,
          m.windowImage.height,
        ),
      );
    }
    return r.center;
  }
}

/// Slider whose drag is a single undo step.
class _LabeledSlider extends ConsumerWidget {
  const _LabeledSlider({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
  });

  final String label;
  final String valueText;
  final double value, min, max;
  final int? divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.read(projectProvider.notifier);
    return Row(
      children: [
        SizedBox(width: 56, child: Text(label)),
        Expanded(
          child: Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChangeStart: (_) => project.beginGesture(),
            onChanged: onChanged,
            onChangeEnd: (_) => project.endGesture(),
          ),
        ),
        SizedBox(width: 56, child: Text(valueText, textAlign: TextAlign.end)),
      ],
    );
  }
}
