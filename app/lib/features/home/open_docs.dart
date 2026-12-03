import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/album.dart';
import '../../core/doc_types.dart';
import '../../core/state.dart';
import '../spreads/spreads_page.dart';

/// Arguments the app was started with (set in `main`).
final launchArgsProvider = Provider<List<String>>((_) => const []);

/// Which tab an opened document is shown on.
enum DocTab { album, spreads }

/// Opens `.tbalbum` / `.tblayout` (or older `.json`) files: albums replace
/// the project, layouts become the album template (one undo step).
/// Returns the tab to show; throws when the file isn't ours or unreadable.
Future<DocTab> Function(String path) docOpener(WidgetRef ref) {
  final loadProject = projectLoader(ref);
  final projects = ref.read(projectProvider.notifier);
  return (path) async {
    final kind = kindOf(path);
    if (kind == null) throw FormatException('Not a Tile Boss file: $path');
    if (kind == DocKind.album) {
      await loadProject(path);
      return DocTab.spreads;
    }
    final json = await File(path).readAsString();
    if (kind == DocKind.layout) {
      projects.setTemplate(templateFromJson(json: json));
      return DocTab.album;
    }
    // .json: whichever it parses as.
    try {
      projectFromJson(json: json);
    } catch (_) {
      projects.setTemplate(templateFromJson(json: json));
      return DocTab.album;
    }
    await loadProject(path);
    return DocTab.spreads;
  };
}

/// Files Finder asks the app to open (double click, drop on the Dock icon):
/// the macOS runner keeps them until [listen] asks, then sends new ones.
abstract final class SystemOpenRequests {
  static const _channel = MethodChannel('tile_boss/files');

  /// Calls [open] with the files already waiting and with each later request.
  static Future<void> listen(void Function(List<String> paths) open) async {
    if (!Platform.isMacOS) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') {
        open((call.arguments as List).cast<String>());
      }
    });
    final pending = await _channel.invokeListMethod<String>('pending');
    if (pending != null && pending.isNotEmpty) open(pending);
  }
}
