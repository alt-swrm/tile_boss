import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/album.dart';
import '../../core/state.dart';
import '../../core/widgets/glass_card.dart';
import '../spreads/spread_canvas.dart';

/// Pick a preset album and tune its measurements live.
class TemplatePage extends ConsumerStatefulWidget {
  const TemplatePage({super.key});

  @override
  ConsumerState<TemplatePage> createState() => _TemplatePageState();
}

class _TemplatePageState extends ConsumerState<TemplatePage> {
  late final List<AlbumTemplate> _presets = albumPresets();

  AlbumTemplate get _template => ref.read(templateProvider);

  void _update(AlbumTemplate t) =>
      ref.read(projectProvider.notifier).setTemplate(t);

  void _updatePage(PageLayout p) => _update(_template.copyWith(left: p));

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final template = ref.watch(templateProvider);
    final (:spread, :error) = ref.watch(resolvedSpreadProvider);

    final schematic = GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(template.name, style: text.titleMedium),
          const SizedBox(height: 4),
          Text(
            spread == null
                ? 'Invalid template'
                : '${spread.slots.length} pockets  ·  '
                      '${spread.widthMm.toStringAsFixed(1)} × '
                      '${spread.heightMm.toStringAsFixed(1)} mm visible',
            key: const Key('spread-summary'),
            style: text.bodyMedium,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: spread != null
                ? SpreadCanvas(spread: spread)
                : Center(child: Text(error ?? '')),
          ),
          for (final w in spread?.warnings ?? const <String>[])
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(w, style: text.bodySmall)),
                ],
              ),
            ),
        ],
      ),
    );

    final controls = _Controls(
      presets: _presets,
      template: template,
      onTemplate: _update,
      onPage: _updatePage,
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: schematic),
              const SizedBox(width: 16),
              SizedBox(
                width: 360,
                child: SingleChildScrollView(child: controls),
              ),
            ],
          );
        }
        return ListView(
          children: [
            SizedBox(height: c.maxHeight * 0.55, child: schematic),
            const SizedBox(height: 16),
            controls,
          ],
        );
      },
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.presets,
    required this.template,
    required this.onTemplate,
    required this.onPage,
  });

  final List<AlbumTemplate> presets;
  final AlbumTemplate template;
  final ValueChanged<AlbumTemplate> onTemplate;
  final ValueChanged<PageLayout> onPage;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final page = template.left;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Album', style: text.titleMedium),
          const SizedBox(height: 8),
          DropdownButton<String>(
            isExpanded: true,
            value: presets.any((p) => p.name == template.name)
                ? template.name
                : null,
            items: [
              for (final p in presets)
                DropdownMenuItem(
                  value: p.name,
                  child: Text(p.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (name) =>
                onTemplate(presets.firstWhere((p) => p.name == name)),
          ),
          const SizedBox(height: 16),
          Text('Measurements (visible gaps)', style: text.titleSmall),
          _MmSlider(
            label: 'Column gap',
            value: page.columnGapMm,
            max: 30,
            onChanged: (v) => onPage(page.copyWith(columnGapMm: v)),
          ),
          _MmSlider(
            label: 'Row gap',
            value: page.rowGapMm,
            max: 20,
            onChanged: (v) => onPage(page.copyWith(rowGapMm: v)),
          ),
          _MmSlider(
            label: 'Spine gap',
            value: template.spineGapMm,
            max: 80,
            onChanged: (v) => onTemplate(template.copyWith(spineGapMm: v)),
          ),
          _MmSlider(
            label: 'Hidden edge',
            value: page.pocketInset.top,
            max: 10,
            onChanged: (v) =>
                onPage(page.copyWith(pocketInset: InsetsX.all(v))),
          ),
          const SizedBox(height: 16),
          Text('Right page', style: text.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<RightPageMode>(
            segments: const [
              ButtonSegment(value: RightPageMode.none, label: Text('None')),
              ButtonSegment(value: RightPageMode.same, label: Text('Same')),
              ButtonSegment(value: RightPageMode.mirror, label: Text('Mirror')),
            ],
            selected: {template.rightMode},
            onSelectionChanged: (s) =>
                onTemplate(template.copyWith(rightMode: s.first)),
          ),
          const SizedBox(height: 16),
          Text('Column alignment', style: text.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<VAlign>(
            segments: const [
              ButtonSegment(value: VAlign.top, label: Text('Top')),
              ButtonSegment(value: VAlign.center, label: Text('Center')),
              ButtonSegment(value: VAlign.bottom, label: Text('Bottom')),
            ],
            selected: {template.vAlign},
            onSelectionChanged: (s) =>
                onTemplate(template.copyWith(vAlign: s.first)),
          ),
        ],
      ),
    );
  }
}

/// Millimetre slider; one drag is one undo step.
class _MmSlider extends ConsumerWidget {
  const _MmSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.read(projectProvider.notifier);
    return Row(
      children: [
        SizedBox(width: 96, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.clamp(0, max),
            max: max,
            divisions: (max * 2).round(), // 0.5 mm steps
            onChangeStart: (_) => project.beginGesture(),
            onChanged: onChanged,
            onChangeEnd: (_) => project.endGesture(),
          ),
        ),
        SizedBox(
          width: 64,
          child: Text(
            '${value.toStringAsFixed(1)} mm',
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}
