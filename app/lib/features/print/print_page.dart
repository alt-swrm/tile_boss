import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/album.dart';
import '../../core/state.dart';
import '../../core/widgets/glass_card.dart';
import '../preview/preview_page.dart' show InfoChip;
import '../template/spread_schematic.dart';

/// Lowest source resolution that still prints sharply.
const lowDpi = 200.0;

/// Lay the photo over the album and export one print per pocket.
class PrintPage extends ConsumerStatefulWidget {
  const PrintPage({super.key});

  @override
  ConsumerState<PrintPage> createState() => _PrintPageState();
}

class _PrintPageState extends ConsumerState<PrintPage> {
  late final _prefix = TextEditingController(
    text: ref.read(exportSettingsProvider).filePrefix,
  );
  bool _busy = false;
  double? _progress;
  ExportReport? _report;
  String? _error;

  @override
  void dispose() {
    _prefix.dispose();
    super.dispose();
  }

  void _setSettings(ExportSettings s) =>
      ref.read(exportSettingsProvider.notifier).set(s);

  Future<void> _chooseFolder() async {
    final dir = await getDirectoryPath(confirmButtonText: 'Export here');
    if (dir != null) {
      _setSettings(ref.read(exportSettingsProvider).copyWith(outDir: dir));
    }
  }

  Future<void> _run(Future<ExportReport> Function() job) async {
    setState(() {
      _busy = true;
      _progress = null;
      _report = null;
      _error = null;
    });
    try {
      final report = await job();
      if (mounted) setState(() => _report = report);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPhoto(PlacedPhoto placed) => _run(() async {
    final composition = Composition(
      template: ref.read(templateProvider),
      groups: [
        ImageGroup(
          imagePath: placed.photo.source.path,
          slotIds: placed.slotIds,
          placement: placed.placement,
          mode: ref.read(gapModeProvider),
        ),
      ],
    );
    ExportReport? report;
    await for (final e in exportComposition(
      composition: composition,
      settings: ref.read(exportSettingsProvider),
    )) {
      if (mounted && e.total > 0) setState(() => _progress = e.done / e.total);
      report = e.report ?? report;
    }
    return report!;
  });

  Future<void> _exportCalibration() => _run(
    () => exportCalibration(
      template: ref.read(templateProvider),
      settings: ref.read(exportSettingsProvider).copyWith(filePrefix: 'calib'),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final (:spread, :error) = ref.watch(resolvedSpreadProvider);
    final placed = ref.watch(placedPhotoProvider);
    final settings = ref.watch(exportSettingsProvider);
    final mode = ref.watch(gapModeProvider);
    final hasFolder = settings.outDir.isNotEmpty;

    final preview = GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(ref.watch(templateProvider).name, style: text.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (placed == null)
                const InfoChip(
                  icon: Icons.photo_outlined,
                  label: 'Open a photo on the Photo tab',
                )
              else
                InfoChip(
                  key: const Key('effective-dpi'),
                  icon: placed.effectiveDpi < lowDpi
                      ? Icons.warning_amber_rounded
                      : Icons.high_quality,
                  label: '${placed.effectiveDpi.round()} DPI at print size',
                  color: placed.effectiveDpi < lowDpi ? scheme.error : null,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: spread != null
                ? SpreadSchematic(spread: spread, photo: placed)
                : Center(child: Text(error ?? '')),
          ),
        ],
      ),
    );

    final controls = GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Gaps', style: text.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<GapMode>(
            segments: const [
              ButtonSegment(
                value: GapMode.window,
                label: Text('Window'),
                tooltip: 'Picture continues behind gaps; lines stay straight',
              ),
              ButtonSegment(
                value: GapMode.split,
                label: Text('Split'),
                tooltip: 'No pixels lost; pieces pushed apart',
              ),
            ],
            selected: {mode},
            onSelectionChanged: (s) =>
                ref.read(gapModeProvider.notifier).set(s.first),
          ),
          const SizedBox(height: 16),
          Text('Output', style: text.titleSmall),
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(width: 72, child: Text('DPI')),
              DropdownButton<int>(
                value: settings.dpi,
                items: [
                  for (final d in const [150, 200, 300, 400, 600])
                    DropdownMenuItem(value: d, child: Text('$d')),
                ],
                onChanged: (d) => _setSettings(settings.copyWith(dpi: d)),
              ),
              const Spacer(),
              SegmentedButton<OutputFormat>(
                segments: const [
                  ButtonSegment(value: OutputFormat.jpeg, label: Text('JPEG')),
                  ButtonSegment(value: OutputFormat.png, label: Text('PNG')),
                ],
                selected: {settings.format},
                onSelectionChanged: (s) =>
                    _setSettings(settings.copyWith(format: s.first)),
              ),
            ],
          ),
          TextField(
            controller: _prefix,
            decoration: const InputDecoration(labelText: 'File prefix'),
            onChanged: (v) => _setSettings(settings.copyWith(filePrefix: v)),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _chooseFolder,
            icon: const Icon(Icons.folder_open),
            label: Text(
              hasFolder ? settings.outDir : 'Choose output folder',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('export'),
            onPressed: _busy || placed == null || !hasFolder || spread == null
                ? null
                : () => _exportPhoto(placed),
            icon: const Icon(Icons.print_outlined),
            label: const Text('Export prints'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            key: const Key('calibration'),
            onPressed: _busy || !hasFolder || spread == null
                ? null
                : _exportCalibration,
            icon: const Icon(Icons.straighten),
            label: const Text('Export calibration sheet'),
          ),
          if (_busy) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(value: _progress),
          ],
          if (_report case final r?) ...[
            const SizedBox(height: 12),
            Text(
              'Exported ${r.files.length} files',
              key: const Key('export-result'),
              style: text.titleSmall,
            ),
            for (final label in {for (final f in r.files) f.printLabel})
              Text(
                '$label: ${r.files.where((f) => f.printLabel == label).length} prints',
                style: text.bodySmall,
              ),
            for (final w in r.warnings)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '⚠ $w',
                  style: text.bodySmall?.copyWith(color: scheme.error),
                ),
              ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: text.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: preview),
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
            SizedBox(height: c.maxHeight * 0.55, child: preview),
            const SizedBox(height: 16),
            controls,
          ],
        );
      },
    );
  }
}
