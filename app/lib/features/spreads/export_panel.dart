import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/file_dialogs.dart';

import '../../core/album.dart';
import '../../core/state.dart';
import '../../core/widgets/glass_card.dart';
import 'assembly.dart';

/// Export settings, export of all spreads / calibration, and the assembled
/// result preview (also saved as `assembly/*.png` maps).
class ExportPanel extends ConsumerStatefulWidget {
  const ExportPanel({super.key});

  @override
  ConsumerState<ExportPanel> createState() => _ExportPanelState();
}

class _ExportPanelState extends ConsumerState<ExportPanel> {
  late final _prefix = TextEditingController(
    text: ref.read(exportSettingsProvider).filePrefix,
  );
  bool _busy = false;
  double? _progress;
  String? _status;
  ExportReport? _report;
  List<AssembledSpread> _assembled = const [];
  String? _error;

  @override
  void dispose() {
    _prefix.dispose();
    for (final a in _assembled) {
      a.dispose();
    }
    super.dispose();
  }

  void _setSettings(ExportSettings s) =>
      ref.read(exportSettingsProvider.notifier).set(s);

  Future<void> _chooseFolder() async {
    final dir = await FileDialogs.directory(
      ref,
      DialogKind.export,
      current: ref.read(exportSettingsProvider).outDir,
      confirmButtonText: 'Export here',
    );
    if (dir != null) {
      _setSettings(ref.read(exportSettingsProvider).copyWith(outDir: dir));
    }
  }

  /// Run [job], then assemble the result, save the maps and offer a preview.
  Future<void> _run(Future<ExportReport> Function() job) async {
    final template = ref.read(templateProvider);
    final outDir = ref.read(exportSettingsProvider).outDir;
    setState(() {
      _busy = true;
      _progress = null;
      _status = 'Rendering…';
      _report = null;
      _error = null;
    });
    try {
      final report = await job();
      if (!mounted) return;
      setState(() {
        _report = report;
        _status = 'Assembling preview…';
        _progress = null;
      });
      final assembled = await assembleReport(template, report);
      await saveAssemblyMaps(assembled, outDir);
      if (!mounted) {
        for (final a in assembled) {
          a.dispose();
        }
        return;
      }
      final old = _assembled;
      setState(() {
        _assembled = assembled;
        _busy = false;
        _status = null;
      });
      for (final a in old) {
        a.dispose();
      }
      // Not busy while the preview is open (no spinner behind the dialog).
      await AssemblyDialog.show(context, assembled);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted && _busy) {
        setState(() {
          _busy = false;
          _status = null;
        });
      }
    }
  }

  Future<void> _exportProject() => _run(() async {
    ExportReport? report;
    await for (final e in exportProject(
      project: ref.read(projectProvider).project,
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
    final settings = ref.watch(exportSettingsProvider);
    final hasFolder = settings.outDir.isNotEmpty;
    final valid = ref.watch(resolvedSpreadProvider).spread != null;
    final hasPhotos = ref.watch(
      projectProvider.select(
        (s) => s.project.spreads.any((sp) => sp.groups.isNotEmpty),
      ),
    );

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Export', style: text.titleSmall),
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(width: 48, child: Text('DPI')),
              DropdownButton<int>(
                value: settings.dpi,
                items: [
                  for (final d in ({
                    150,
                    200,
                    300,
                    400,
                    600,
                    settings.dpi,
                  }.toList()..sort()))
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
            decoration: const InputDecoration(
              labelText: 'File prefix',
              helperText: 'Spread number is appended: s → s01_L-c1-r1.jpg',
            ),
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
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('export'),
            onPressed: _busy || !hasFolder || !valid || !hasPhotos
                ? null
                : _exportProject,
            icon: const Icon(Icons.print_outlined),
            label: const Text('Export all spreads'),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            key: const Key('calibration'),
            onPressed: _busy || !hasFolder || !valid
                ? null
                : _exportCalibration,
            icon: const Icon(Icons.straighten),
            label: const Text('Export calibration sheet'),
          ),
          if (_busy) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: _progress),
            if (_status != null) Text(_status!, style: text.bodySmall),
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
            Text('Spread maps saved in assembly/', style: text.bodySmall),
            for (final w in r.warnings)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '⚠ $w',
                  style: text.bodySmall?.copyWith(color: scheme.error),
                ),
              ),
            if (_assembled.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('show-result'),
                  onPressed: () => AssemblyDialog.show(context, _assembled),
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Show result'),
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
  }
}
