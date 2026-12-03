import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform_keys.dart';
import '../../core/file_dialogs.dart';

import '../../core/album.dart';
import '../../core/doc_types.dart';
import '../../core/state.dart';
import '../../core/widgets/appear.dart';
import '../../core/widgets/glass_card.dart';
import 'export_panel.dart';
import 'panels.dart';
import 'spread_editor.dart';
import 'spread_strip.dart';

/// Save the project as a `.tbalbum` file (JSON inside).
Future<void> saveProject(WidgetRef ref) async {
  // Read providers before awaiting: the calling widget may be rebuilt while
  // the dialog is open, and its `ref` is then unusable.
  final project = ref.read(projectProvider).project;
  final loc = await FileDialogs.saveLocation(ref, DialogKind.project, const [
    albumTypes,
  ], suggestedName: suggestName(null, 'album', albumExt));
  if (loc == null) return;
  await File(ensureExt(loc.path, albumExt))
      .writeAsString(projectToJson(project: project));
}

/// Load a project (`.tbalbum`, or `.json` from older versions) and open its
/// photos.
Future<void> openProject(WidgetRef ref) async {
  final load = projectLoader(ref);
  final file = await FileDialogs.openFile(ref, DialogKind.project, const [
    albumTypes,
    olderJsonTypes,
  ]);
  if (file == null) return;
  await load(file.path);
}

Future<void> loadProjectFile(WidgetRef ref, String path) =>
    projectLoader(ref)(path);

/// Reads the providers now, so the returned loader still works after awaits
/// (when the widget that owned `ref` may be gone).
Future<void> Function(String path) projectLoader(WidgetRef ref) {
  final projects = ref.read(projectProvider.notifier);
  final editor = ref.read(editorProvider.notifier);
  final lib = ref.read(photoLibraryProvider.notifier);
  return (path) async {
    final project = projectFromJson(json: await File(path).readAsString());
    projects.load(project);
    editor.showSpread(0);
    final paths = {
      for (final s in project.spreads)
        for (final g in s.groups) g.imagePath,
    };
    for (final p in paths) {
      await lib.open(p, select: false);
    }
  };
}

/// Lay photos over the album's spreads and export them.
class SpreadsPage extends ConsumerWidget {
  const SpreadsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:spread, :error) = ref.watch(resolvedSpreadProvider);
    final groups = ref.watch(currentGroupsProvider);
    final active = ref.watch(editorProvider.select((e) => e.activeGroup));
    final activeGroup = active != null && active < groups.length
        ? groups[active]
        : null;

    final canvas = GlassCard(
      padding: const EdgeInsets.all(12),
      child: spread != null
          ? SpreadEditor(spread: spread)
          : Center(child: Text(error ?? '')),
    );

    final panels = [
      if (spread != null) SelectionPanel(spread: spread),
      Appear(
        child: activeGroup == null ? null : GroupPanel(group: activeGroup),
      ),
      const SizedBox(height: 12),
      const ExportPanel(),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final editor = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Toolbar(),
            const SizedBox(height: 8),
            Expanded(child: canvas),
            const SizedBox(height: 8),
            const SpreadStrip(),
          ],
        );
        if (c.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: editor),
              const SizedBox(width: 16),
              SizedBox(
                width: 360,
                child: SingleChildScrollView(child: Column(children: panels)),
              ),
            ],
          );
        }
        return ListView(
          children: [
            SizedBox(height: c.maxHeight * 0.75, child: editor),
            const SizedBox(height: 12),
            ...panels,
          ],
        );
      },
    );
  }
}

class _Toolbar extends ConsumerWidget {
  const _Toolbar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(projectProvider);
    final current = ref.watch(editorProvider.select((e) => e.spread));
    final project = ref.read(projectProvider.notifier);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Spread ${current + 1} of ${state.project.spreads.length}  ·  ${state.project.template.name}',
              style: Theme.of(context).textTheme.titleSmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            key: const Key('undo'),
            tooltip: 'Undo (${PlatformKeys.label('Z')})',
            onPressed: state.canUndo ? project.undo : null,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            key: const Key('redo'),
            tooltip: 'Redo (${PlatformKeys.label('Z', shift: true)})',
            onPressed: state.canRedo ? project.redo : null,
            icon: const Icon(Icons.redo),
          ),
          const VerticalDivider(),
          IconButton(
            tooltip: 'Open project',
            onPressed: () => openProject(ref),
            icon: const Icon(Icons.file_open_outlined),
          ),
          IconButton(
            tooltip: 'Save project',
            onPressed: () => saveProject(ref),
            icon: const Icon(Icons.save_outlined),
          ),
        ],
      ),
    );
  }
}
