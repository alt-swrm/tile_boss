import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/album.dart';
import '../../core/theme/app_theme.dart';
import '../../core/rust_image.dart';

/// Resolution of assembled previews and saved maps.
const assemblyPxPerMm = 4.0;

/// The exported files of one spread (no pixels: those are assembled when
/// a map is saved or the spread is shown).
class SpreadFiles {
  const SpreadFiles({required this.spreadNo, required this.files});

  /// 1-based spread number, 0 for a calibration set.
  final int spreadNo;
  final List<ExportedFile> files;

  String get title => spreadNo == 0 ? 'Calibration' : 'Spread $spreadNo';

  /// File name of its map in `assembly/`.
  String get mapName =>
      spreadNo == 0 ? 'calibration' : 's${spreadNo.toString().padLeft(2, '0')}';
}

/// What an export wrote, by spread, with the album it was exported for.
class ExportResult {
  ExportResult(this.template, ExportReport report)
    : layout = resolveTemplate(template: template),
      spreads = _bySpread(report);

  final AlbumTemplate template;

  /// Pocket geometry the files were exported for.
  final ResolvedSpread layout;
  final List<SpreadFiles> spreads;

  static List<SpreadFiles> _bySpread(ExportReport report) {
    final by = <int, List<ExportedFile>>{};
    for (final f in report.files) {
      (by[f.spread] ??= []).add(f);
    }
    return [
      for (final no in by.keys.toList()..sort())
        SpreadFiles(spreadNo: no, files: by[no]!),
    ];
  }

  /// Put spread [s] back together from its files on disk.
  Future<AssembledSpread> assemble(SpreadFiles s) async {
    final preview = await assembleSpread(
      template: template,
      tiles: [
        for (final f in s.files) AssemblyTile(slotId: f.slotId, path: f.path),
      ],
      pxPerMm: assemblyPxPerMm,
    );
    return AssembledSpread(
      spread: s,
      image: await previewToUiImage(preview),
      layout: layout,
    );
  }
}

/// One spread put back together from its exported files.
class AssembledSpread {
  AssembledSpread({
    required this.spread,
    required this.image,
    required this.layout,
  });

  final SpreadFiles spread;
  final ui.Image image;

  /// Pocket geometry the files were exported for.
  final ResolvedSpread layout;

  List<ExportedFile> get files => spread.files;

  void dispose() => image.dispose();
}

/// Write `<outDir>/assembly/<name>.png` per spread: the assembled spread
/// with the file name printed on each pocket. One spread at a time, so only
/// one assembled image is in memory; [progress] gets (done, total).
Future<List<String>> saveAssemblyMaps(
  ExportResult result,
  String outDir, {
  void Function(int done, int total)? progress,
}) async {
  final paths = <String>[];
  for (final (i, s) in result.spreads.indexed) {
    final a = await result.assemble(s);
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImage(a.image, Offset.zero, Paint());
      paintAssemblyLabels(canvas, a, 1);
      final img = await recorder.endRecording().toImage(
        a.image.width,
        a.image.height,
      );
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final file = File('$outDir/assembly/${s.mapName}.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(png!.buffer.asUint8List());
      paths.add(file.path);
    } finally {
      a.dispose();
    }
    progress?.call(i + 1, result.spreads.length);
  }
  return paths;
}

/// Draw each file's name on its pocket. [scale] maps assembled-image pixels
/// to canvas pixels.
void paintAssemblyLabels(Canvas canvas, AssembledSpread a, double scale) {
  final m = assemblyMarginMm();
  final k = assemblyPxPerMm * scale;
  for (final f in a.files) {
    final slot = a.layout.slots.where((s) => s.id == f.slotId).firstOrNull;
    if (slot == null) continue;
    final w = slot.window;
    final rect = Rect.fromLTWH(
      (w.x + m) * k,
      (w.y + m) * k,
      w.width * k,
      w.height * k,
    );
    final name = f.path.split(RegExp(r'[/\\]')).last;
    final tp = TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
          fontFamily: AppTheme.fontFamily,
          color: Colors.white,
          fontSize: (3.5 * k).clamp(9.0, 28.0),
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: rect.width - 16);
    final pad = tp.height * 0.35;
    final pill = Rect.fromLTWH(
      rect.left + 6,
      rect.top + 6,
      tp.width + 2 * pad,
      tp.height + pad,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, Radius.circular(pill.height / 2)),
      Paint()..color = const Color(0xCC000000),
    );
    tp.paint(canvas, Offset(pill.left + pad, pill.top + pad / 2));
  }
}

/// Full-screen preview of exported spreads, zoomable, labels toggleable.
/// Only the spread shown is assembled (and kept in memory).
class AssemblyDialog extends StatefulWidget {
  const AssemblyDialog({super.key, required this.result});

  final ExportResult result;

  static Future<void> show(BuildContext context, ExportResult result) =>
      showDialog(
        context: context,
        builder: (_) => AssemblyDialog(result: result),
      );

  @override
  State<AssemblyDialog> createState() => _AssemblyDialogState();
}

class _AssemblyDialogState extends State<AssemblyDialog> {
  int _index = 0;
  bool _labels = true;
  AssembledSpread? _shown;
  Object? _error;

  /// Bumped per request, so a slow assembly doesn't replace a newer one.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _show(0);
  }

  @override
  void dispose() {
    _shown?.dispose();
    super.dispose();
  }

  Future<void> _show(int i) async {
    final request = ++_request;
    setState(() {
      _index = i;
      _error = null;
    });
    try {
      final a = await widget.result.assemble(widget.result.spreads[i]);
      if (!mounted || request != _request) {
        a.dispose();
        return;
      }
      final old = _shown;
      setState(() => _shown = a);
      old?.dispose();
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spreads = widget.result.spreads;
    final s = spreads[_index];
    final a = _shown?.spread == s ? _shown : null;
    return Dialog(
      key: const Key('assembly-dialog'),
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(s.title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(width: 16),
                if (spreads.length > 1)
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final (i, sp) in spreads.indexed)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  sp.spreadNo == 0 ? 'Cal' : '${sp.spreadNo}',
                                ),
                                selected: i == _index,
                                onSelected: (_) => _show(i),
                              ),
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  const Spacer(),
                const Text('Labels'),
                Switch(
                  value: _labels,
                  onChanged: (v) => setState(() => _labels = v),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'As it will look in the album: each pocket shows the visible part of its exported file.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _error != null
                  ? Center(child: Text('Cannot assemble ${s.title}: $_error'))
                  : a == null
                  ? const Center(child: CircularProgressIndicator())
                  : InteractiveViewer(
                      maxScale: 8,
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: a.image.width / a.image.height,
                          child: CustomPaint(
                            key: const Key('assembled-spread'),
                            painter: _AssemblyPainter(a, _labels),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssemblyPainter extends CustomPainter {
  _AssemblyPainter(this.a, this.labels);

  final AssembledSpread a;
  final bool labels;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / a.image.width;
    paintImage(
      canvas: canvas,
      rect: Offset.zero & size,
      image: a.image,
      filterQuality: FilterQuality.medium,
    );
    if (labels) paintAssemblyLabels(canvas, a, scale);
  }

  @override
  bool shouldRepaint(_AssemblyPainter old) =>
      old.a != a || old.labels != labels;
}
