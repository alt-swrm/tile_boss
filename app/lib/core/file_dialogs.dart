import 'dart:io';

import 'package:file_selector/file_selector.dart' as fs;
import 'package:file_selector/file_selector.dart'
    show FileSaveLocation, XFile, XTypeGroup;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/browser/photo_browser.dart';
import '../src/rust/api/browse.dart';

import 'settings.dart';

/// What a dialog is for; each remembers its own last folder.
enum DialogKind { photos, project, template, export }

/// Last folder used per [DialogKind], persisted in settings.json.
class LastDirsNotifier extends PersistedNotifier<Map<String, String>> {
  @override
  String get key => 'lastDirs';
  @override
  Map<String, String> get fallback => const {};
  @override
  Map<String, String> decode(Object? json) =>
      (json as Map).cast<String, String>();
  @override
  Object? encode(Map<String, String> value) => value;

  /// The remembered folder for [kind], if it still exists, once the folders
  /// saved in earlier runs are loaded (right after start they are not yet).
  Future<String?> dirOf(DialogKind kind) async {
    await loaded;
    return of(kind);
  }

  /// The remembered folder for [kind], if it still exists. May miss folders
  /// from earlier runs right after start: dialogs use [dirOf].
  String? of(DialogKind kind) {
    final dir = state[kind.name];
    return dir != null && Directory(dir).existsSync() ? dir : null;
  }

  /// Remember the folder of [path] (a file or a directory) for [kind].
  void remember(DialogKind kind, String path, {bool isDirectory = false}) {
    final dir = isDirectory ? path : File(path).parent.path;
    if (state[kind.name] == dir) return;
    set({...state, kind.name: dir});
  }
}

final lastDirsProvider =
    NotifierProvider<LastDirsNotifier, Map<String, String>>(
      LastDirsNotifier.new,
    );

/// File dialogs that open in the folder used last time for the same purpose.
abstract final class FileDialogs {
  /// The built-in browser runs on desktop; mobile keeps the system picker.
  static bool get builtInAvailable =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  /// Pick photos with the built-in browser (thumbnails, preview) or the
  /// system dialog, as chosen in Settings. Returns the chosen paths.
  static Future<List<String>> pickPhotos(
    BuildContext context,
    WidgetRef ref,
    List<XTypeGroup> types, {
    bool multiple = true,
  }) async {
    if (!builtInAvailable || !ref.read(pickerSettingsProvider).builtIn) {
      if (multiple) {
        return [
          for (final f in await openFiles(ref, DialogKind.photos, types))
            f.path,
        ];
      }
      final f = await openFile(ref, DialogKind.photos, types);
      return [?f?.path];
    }
    final dirs = ref.read(lastDirsProvider.notifier);
    final places = userPlaces();
    String? place(String kind) =>
        places.where((p) => p.kind == kind).firstOrNull?.path;
    final start =
        await dirs.dirOf(DialogKind.photos) ??
        place('pictures') ??
        place('home') ??
        Directory.current.path;
    if (!context.mounted) return const [];
    final picked = await PhotoBrowser.show(
      context,
      initialDir: start,
      multiple: multiple,
    );
    if (picked == null || picked.isEmpty) return const [];
    dirs.remember(DialogKind.photos, picked.first);
    return picked;
  }

  static Future<List<XFile>> openFiles(
    WidgetRef ref,
    DialogKind kind,
    List<XTypeGroup> types,
  ) async {
    final dirs = ref.read(lastDirsProvider.notifier);
    final files = await fs.openFiles(
      acceptedTypeGroups: types,
      initialDirectory: await dirs.dirOf(kind),
    );
    if (files.isNotEmpty) dirs.remember(kind, files.first.path);
    return files;
  }

  static Future<XFile?> openFile(
    WidgetRef ref,
    DialogKind kind,
    List<XTypeGroup> types,
  ) async {
    final dirs = ref.read(lastDirsProvider.notifier);
    final file = await fs.openFile(
      acceptedTypeGroups: types,
      initialDirectory: await dirs.dirOf(kind),
    );
    if (file != null) dirs.remember(kind, file.path);
    return file;
  }

  static Future<FileSaveLocation?> saveLocation(
    WidgetRef ref,
    DialogKind kind,
    List<XTypeGroup> types, {
    String? suggestedName,
  }) async {
    final dirs = ref.read(lastDirsProvider.notifier);
    final loc = await fs.getSaveLocation(
      acceptedTypeGroups: types,
      initialDirectory: await dirs.dirOf(kind),
      suggestedName: suggestedName,
    );
    if (loc != null) dirs.remember(kind, loc.path);
    return loc;
  }

  /// [current] (e.g. the export folder already set) wins over the
  /// remembered one when it exists.
  static Future<String?> directory(
    WidgetRef ref,
    DialogKind kind, {
    String? current,
    String? confirmButtonText,
  }) async {
    final dirs = ref.read(lastDirsProvider.notifier);
    final initial =
        current != null && current.isNotEmpty && Directory(current).existsSync()
        ? current
        : await dirs.dirOf(kind);
    final dir = await fs.getDirectoryPath(
      initialDirectory: initial,
      confirmButtonText: confirmButtonText,
    );
    if (dir != null) dirs.remember(kind, dir, isDirectory: true);
    return dir;
  }
}
