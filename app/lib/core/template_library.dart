import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'album.dart';

/// Where saved templates live (overridden in tests).
final templateStoreDirProvider = FutureProvider<Directory>(
  (ref) => getApplicationSupportDirectory(),
);

/// User-saved album templates, persisted as `templates.json`.
class TemplateLibrary extends AsyncNotifier<List<AlbumTemplate>> {
  Future<File> _file() async => File(
    '${(await ref.read(templateStoreDirProvider.future)).path}/templates.json',
  );

  @override
  Future<List<AlbumTemplate>> build() async {
    final f = await _file();
    if (!f.existsSync()) return const [];
    final list = jsonDecode(await f.readAsString()) as List<dynamic>;
    return [for (final e in list) templateFromJson(json: jsonEncode(e))];
  }

  /// Save [t] under its name (replacing a saved template of the same name).
  Future<void> save(AlbumTemplate t) async {
    final current = await future;
    await _write([...current.where((x) => x.name != t.name), t]);
  }

  Future<void> delete(String name) async =>
      _write([...(await future).where((x) => x.name != name)]);

  Future<void> _write(List<AlbumTemplate> list) async {
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final f = await _file();
    await f.parent.create(recursive: true);
    final json = [
      for (final t in list) jsonDecode(templateToJson(template: t)),
    ];
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert(json));
    state = AsyncData(list);
  }
}

final templateLibraryProvider =
    AsyncNotifierProvider<TemplateLibrary, List<AlbumTemplate>>(
      TemplateLibrary.new,
    );
