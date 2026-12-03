import 'dart:io';

import 'package:file_selector/file_selector.dart' show XTypeGroup;

/// Document file types: albums (projects) `.tbalbum`, layouts (album
/// templates) `.tblayout`. Both are JSON inside; plain `.json` files from
/// older versions still open.
const albumExt = 'tbalbum';
const layoutExt = 'tblayout';

enum DocKind {
  album,
  layout,

  /// `.json`: an album or a layout, the content decides.
  json,
}

const albumTypes = XTypeGroup(
  label: 'Tile Boss album',
  extensions: [albumExt],
  uniformTypeIdentifiers: ['dev.tileboss.album'],
);
const layoutTypes = XTypeGroup(
  label: 'Tile Boss album layout',
  extensions: [layoutExt],
  uniformTypeIdentifiers: ['dev.tileboss.layout'],
);

/// Second filter in open dialogs, for files saved by older versions.
const olderJsonTypes = XTypeGroup(
  label: 'Older files (.json)',
  extensions: ['json'],
  uniformTypeIdentifiers: ['public.json'],
);

/// What a file is, from its extension (any case); null = not ours.
DocKind? kindOf(String path) {
  final name = path.split(RegExp(r'[/\\]')).last;
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return null;
  return switch (name.substring(dot + 1).toLowerCase()) {
    albumExt => DocKind.album,
    layoutExt => DocKind.layout,
    'json' => DocKind.json,
    _ => null,
  };
}

/// The name a Save dialog suggests: the current file's name with [ext]
/// (`album.tileboss.json` → `album.tbalbum`), else `stem.ext`.
String suggestName(String? current, String stem, String ext) {
  final name = current == null ? stem : current.split(RegExp(r'[/\\]')).last;
  final lower = name.toLowerCase();
  var base = name;
  for (final suffix in const [
    '.tileboss.json',
    '.json',
    '.$albumExt',
    '.$layoutExt',
  ]) {
    if (lower.endsWith(suffix) && name.length > suffix.length) {
      base = name.substring(0, name.length - suffix.length);
      break;
    }
  }
  return '$base.$ext';
}

/// A saved path gets [ext] when the user typed a name without one.
String ensureExt(String path, String ext) {
  final name = path.split(RegExp(r'[/\\]')).last;
  final has = name.replaceFirst(RegExp(r'^\.+'), '').contains('.');
  return has ? path : '$path.$ext';
}

/// Paths from the command line worth opening: existing files of our kinds.
/// Skips options and anything else a launcher may pass (`-psn_…` on macOS).
List<String> docsFromArgs(Iterable<String> args) => [
  for (final a in args)
    if (!a.startsWith('-') && kindOf(a) != null && File(a).existsSync()) a,
];
