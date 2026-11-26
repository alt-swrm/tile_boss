import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/album.dart';
import '../../core/theme/app_theme.dart';
import '../../core/rust_image.dart';

/// Resolution of assembled previews and saved maps.
const assemblyPxPerMm = 4.0;

/// One spread put back together from its exported files.
class AssembledSpread {
  AssembledSpread({
    required this.spreadNo,
    required this.image,
    required this.files,
    required this.layout,
  });

  /// 1-based spread number, 0 for a calibration set.
  final int spreadNo;
  final ui.Image image;
  final List<ExportedFile> files;

  /// Pocket geometry the files were exported for.
  final ResolvedSpread layout;

  String get title => spreadNo == 0 ? 'Calibration' : 'Spread $spreadNo';

  void dispose() => image.dispose();
}

/// Assemble every spread in [report] from the files on disk.
Future<List<AssembledSpread>> assembleReport(
  AlbumTemplate template,
  ExportReport report,
) async {
  final layout = resolveTemplate(template: template);
  final bySpread = <int, List<ExportedFile>>{};
  for (final f in report.files) {
    (bySpread[f.spread] ??= []).add(f);
  }
  final out = <AssembledSpread>[];
  for (final no in bySpread.keys.toList()..sort()) {
    final files = bySpread[no]!;
    final preview = await assembleSpread(
      template: template,
      tiles: [
        for (final f in files) AssemblyTile(slotId: f.slotId, path: f.path),
      ],
      pxPerMm: assemblyPxPerMm,
    );
    out.add(
      AssembledSpread(
        spreadNo: no,
        image: await previewToUiImage(preview),
        files: files,
        layout: layout,
      ),
    );
  }
  return out;
}

/// Write `<outDir>/assembly/<name>.png` per spread: the assembled spread
/// with the file name printed on each pocket.
Future<List<String>> saveAssemblyMaps(
  List<AssembledSpread> spreads,
  String outDir,
) async {
  final paths = <String>[];
  for (final a in spreads) {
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
    final name = a.spreadNo == 0
        ? 'calibration'
        : 's${a.spreadNo.toString().padLeft(2, '0')}';
    final file = File('$outDir/assembly/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(png!.buffer.asUint8List());
    paths.add(file.path);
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

/// Full-screen preview of assembled spreads, zoomable, labels toggleable.
class AssemblyDialog extends StatefulWidget {
  const AssemblyDialog({super.key, required this.spreads});

  final List<AssembledSpread> spreads;

  static Future<void> show(
    BuildContext context,
    List<AssembledSpread> spreads,
  ) => showDialog(
    context: context,
    builder: (_) => AssemblyDialog(spreads: spreads),
  );

  @override
  State<AssemblyDialog> createState() => _AssemblyDialogState();
}

class _AssemblyDialogState extends State<AssemblyDialog> {
  int _index = 0;
  bool _labels = true;

  @override
  Widget build(BuildContext context) {
    final a = widget.spreads[_index];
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
                Text(a.title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(width: 16),
                if (widget.spreads.length > 1)
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final (i, s) in widget.spreads.indexed)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  s.spreadNo == 0 ? 'Cal' : '${s.spreadNo}',
                                ),
                                selected: i == _index,
                                onSelected: (_) => setState(() => _index = i),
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
              child: InteractiveViewer(
                maxScale: 8,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: a.image.width / a.image.height,
                    child: CustomPaint(painter: _AssemblyPainter(a, _labels)),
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
