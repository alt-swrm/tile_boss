import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'album.dart';
import 'state.dart';

/// Project plus undo/redo history, the file it was loaded from or saved to,
/// and the version that file holds.
class ProjectState {
  const ProjectState({
    required this.project,
    this.undo = const [],
    this.redo = const [],
    this.path,
    this.saved,
  });

  final Project project;
  final List<Project> undo;
  final List<Project> redo;

  /// The `.tbalbum` file the project was opened from or last saved to.
  final String? path;

  /// The project as saved (or as started/loaded); null = same as [project].
  final Project? saved;

  bool get canUndo => undo.isNotEmpty;
  bool get canRedo => redo.isNotEmpty;

  /// Changed since it was started, loaded or saved (undoing back to the
  /// saved version makes it clean again).
  bool get dirty => saved != null && !identical(project, saved);

  /// Same file and saved version, new project and history.
  ProjectState next(
    Project project, {
    List<Project>? undo,
    List<Project>? redo,
  }) => ProjectState(
    project: project,
    undo: undo ?? this.undo,
    redo: redo ?? this.redo,
    path: path,
    saved: saved ?? this.project,
  );
}

class ProjectNotifier extends Notifier<ProjectState> {
  static const _historyLimit = 100;

  /// Snapshot taken when a continuous edit (drag, slider) started.
  Project? _gestureStart;
  String? _lastCoalesceKey;
  DateTime _lastCoalesceAt = DateTime(0);

  /// The project the app starts with, until anything changes it.
  late Project _initial;

  @override
  ProjectState build() {
    _initial = Project(
      template: albumPresets().first,
      spreads: const [SpreadPlan(groups: [])],
    );
    return ProjectState(project: _initial);
  }

  Project get project => state.project;

  /// Replace the project. With [coalesce], repeated edits with the same key
  /// within a short time form one undo step (e.g. scroll-wheel zoom).
  void apply(Project next, {String? coalesce}) {
    if (_gestureStart != null) {
      state = state.next(next);
      return;
    }
    final now = DateTime.now();
    final merge =
        coalesce != null &&
        coalesce == _lastCoalesceKey &&
        now.difference(_lastCoalesceAt) < const Duration(milliseconds: 700);
    _lastCoalesceKey = coalesce;
    _lastCoalesceAt = now;
    state = state.next(
      next,
      undo: merge ? state.undo : _push(state.undo, state.project),
      redo: const [],
    );
  }

  /// Start a continuous edit: intermediate [apply] calls are not recorded.
  void beginGesture() => _gestureStart ??= state.project;

  /// Finish a continuous edit as a single undo step.
  void endGesture() {
    final start = _gestureStart;
    _gestureStart = null;
    if (start == null || identical(start, state.project)) return;
    state = state.next(
      state.project,
      undo: _push(state.undo, start),
      redo: const [],
    );
  }

  void undo() {
    if (!state.canUndo) return;
    _gestureStart = null;
    state = state.next(
      state.undo.last,
      undo: state.undo.sublist(0, state.undo.length - 1),
      redo: [...state.redo, state.project],
    );
  }

  void redo() {
    if (!state.canRedo) return;
    _gestureStart = null;
    state = state.next(
      state.redo.last,
      undo: _push(state.undo, state.project),
      redo: state.redo.sublist(0, state.redo.length - 1),
    );
  }

  /// Load a project (clears history), opened from [path] if given.
  void load(Project p, {String? path}) =>
      state = ProjectState(project: p, path: path);

  /// The project as it is now was written to [path].
  void markSaved(String path) => state = ProjectState(
    project: state.project,
    undo: state.undo,
    redo: state.redo,
    path: path,
    saved: state.project,
  );

  /// Start over with the current album: one empty spread, no history, no file.
  void newProject() {
    _gestureStart = null;
    state = ProjectState(
      project: Project(
        template: state.project.template,
        spreads: const [SpreadPlan(groups: [])],
      ),
    );
  }

  /// Start with [t] instead of the default preset (no undo step), unless the
  /// project was already edited or loaded.
  void restoreTemplate(AlbumTemplate t) {
    if (!identical(state.project, _initial)) return;
    state = ProjectState(
      project: Project(template: t, spreads: _initial.spreads),
    );
  }

  List<Project> _push(List<Project> list, Project p) {
    final out = [...list, p];
    return out.length > _historyLimit
        ? out.sublist(out.length - _historyLimit)
        : out;
  }

  // --- Edits -------------------------------------------------------------

  /// Change the album; pockets that no longer exist are dropped from groups.
  void setTemplate(AlbumTemplate t, {String? coalesce}) {
    Set<String>? ids;
    try {
      ids = {for (final s in resolveTemplate(template: t).slots) s.id};
    } catch (_) {
      ids = null; // invalid while editing: keep groups untouched
    }
    final spreads = ids == null
        ? project.spreads
        : [
            for (final s in project.spreads)
              SpreadPlan(
                groups: [
                  for (final g in s.groups)
                    if (g.slotIds.where(ids.contains).isNotEmpty)
                      g.copyWith(
                        slotIds: g.slotIds.where(ids.contains).toList(),
                      ),
                ],
              ),
          ];
    apply(
      Project(template: t, spreads: spreads),
      coalesce: coalesce,
    );
  }

  void addSpread({int? after}) {
    final i = (after ?? project.spreads.length - 1) + 1;
    apply(
      _withSpreads(
        [...project.spreads]..insert(i, const SpreadPlan(groups: [])),
      ),
    );
  }

  void duplicateSpread(int i) => apply(
    _withSpreads([...project.spreads]..insert(i + 1, project.spreads[i])),
  );

  void removeSpread(int i) {
    final list = [...project.spreads]..removeAt(i);
    apply(_withSpreads(list.isEmpty ? const [SpreadPlan(groups: [])] : list));
  }

  void moveSpread(int from, int to) {
    if (to < 0 || to >= project.spreads.length || from == to) return;
    final list = [...project.spreads];
    list.insert(to, list.removeAt(from));
    apply(_withSpreads(list));
  }

  /// Put photo [path] over [slotIds] of spread [spread] as a new group
  /// (the pockets leave any group they were in). Returns the group index.
  int assignPhoto(
    int spread,
    Set<String> slotIds,
    String path, {
    GapMode mode = GapMode.window,
  }) {
    final groups = _withoutSlots(project.spreads[spread].groups, slotIds);
    groups.add(
      ImageGroup(
        imagePath: path,
        slotIds: slotIds.toList()..sort(),
        mode: mode,
      ),
    );
    _setGroups(spread, groups);
    return groups.length - 1;
  }

  /// 1-based numbers of the spreads that use photo [path].
  List<int> spreadsUsing(String path) => [
    for (final (i, s) in project.spreads.indexed)
      if (s.groups.any((g) => g.imagePath == path)) i + 1,
  ];

  /// Take photo [path] off every spread (one undo step).
  void removePhotoEverywhere(String path) {
    if (spreadsUsing(path).isEmpty) return;
    apply(
      _withSpreads([
        for (final s in project.spreads)
          SpreadPlan(
            groups: [
              for (final g in s.groups)
                if (g.imagePath != path) g,
            ],
          ),
      ]),
    );
  }

  void clearSlots(int spread, Set<String> slotIds) => _setGroups(
    spread,
    _withoutSlots(project.spreads[spread].groups, slotIds),
  );

  void updateGroup(int spread, int group, ImageGroup g, {String? coalesce}) {
    final groups = [...project.spreads[spread].groups];
    groups[group] = g;
    _setGroups(spread, groups, coalesce: coalesce);
  }

  /// Window and Split mode place the photo in different image spaces; the
  /// placement is converted so zoom, rotation and the spot shown in the
  /// middle of the pockets stay (an auto fit stays an auto fit).
  void setMode(int spread, int group, GapMode mode) {
    final g = project.spreads[spread].groups[group];
    if (g.mode == mode) return;
    final p = g.placement;
    updateGroup(
      spread,
      group,
      g.copyWith(
        mode: mode,
        placement: p == null
            ? null
            : convertPlacement(
                template: project.template,
                slotIds: g.slotIds,
                placement: p,
                from: g.mode,
                to: mode,
              ),
      ),
    );
  }

  List<ImageGroup> _withoutSlots(
    List<ImageGroup> groups,
    Set<String> slotIds,
  ) => [
    for (final g in groups)
      if (g.slotIds.any((id) => !slotIds.contains(id)))
        g.copyWith(
          slotIds: g.slotIds.where((id) => !slotIds.contains(id)).toList(),
        ),
  ];

  void _setGroups(int spread, List<ImageGroup> groups, {String? coalesce}) {
    final list = [...project.spreads];
    list[spread] = SpreadPlan(groups: groups);
    apply(_withSpreads(list), coalesce: coalesce);
  }

  Project _withSpreads(List<SpreadPlan> spreads) =>
      Project(template: project.template, spreads: spreads);
}

final projectProvider = NotifierProvider<ProjectNotifier, ProjectState>(
  ProjectNotifier.new,
);

/// The album template of the project.
final templateProvider = Provider<AlbumTemplate>(
  (ref) => ref.watch(projectProvider).project.template,
);

/// The current template resolved, or the error explaining why it is invalid.
final resolvedSpreadProvider =
    Provider<({ResolvedSpread? spread, String? error})>((ref) {
      final t = ref.watch(templateProvider);
      try {
        return (spread: resolveTemplate(template: t), error: null);
      } catch (e) {
        return (spread: null, error: e.toString());
      }
    });

/// Editor selection (not part of undo history).
class EditorState {
  const EditorState({
    this.spread = 0,
    this.selected = const {},
    this.activeGroup,
  });

  final int spread;
  final Set<String> selected;
  final int? activeGroup;

  EditorState copyWith({
    int? spread,
    Set<String>? selected,
    int? Function()? activeGroup,
  }) => EditorState(
    spread: spread ?? this.spread,
    selected: selected ?? this.selected,
    activeGroup: activeGroup != null ? activeGroup() : this.activeGroup,
  );
}

class EditorNotifier extends Notifier<EditorState> {
  @override
  EditorState build() {
    // Keep indices valid when spreads/groups change (undo, delete...).
    ref.listen(projectProvider, (_, next) {
      final spreads = next.project.spreads;
      final spread = state.spread.clamp(0, spreads.length - 1);
      final groups = spreads[spread].groups.length;
      final active = state.activeGroup;
      if (spread != state.spread || (active != null && active >= groups)) {
        state = state.copyWith(
          spread: spread,
          activeGroup: () => active != null && active < groups ? active : null,
        );
      }
    });
    return const EditorState();
  }

  void showSpread(int i) => state = EditorState(spread: i);

  /// Plain click selects one pocket (and its group); [add] toggles it.
  void tapSlot(String id, {bool add = false}) {
    final groups = ref
        .read(projectProvider)
        .project
        .spreads[state.spread]
        .groups;
    final group = groups.indexWhere((g) => g.slotIds.contains(id));
    final selected = add
        ? (state.selected.contains(id)
              ? ({...state.selected}..remove(id))
              : {...state.selected, id})
        : {id};
    state = state.copyWith(
      selected: selected,
      activeGroup: () => group >= 0 ? group : state.activeGroup,
    );
  }

  void select(Set<String> ids) => state = state.copyWith(selected: ids);

  void setActiveGroup(int? g) => state = state.copyWith(activeGroup: () => g);

  void clearSelection() => state = state.copyWith(selected: const {});
}

final editorProvider = NotifierProvider<EditorNotifier, EditorState>(
  EditorNotifier.new,
);

/// A group of the current spread with its photo (if loaded) and live info.
class PlacedGroup {
  const PlacedGroup({
    required this.index,
    required this.group,
    this.photo,
    this.info,
  });

  final int index;
  final ImageGroup group;
  final Photo? photo;
  final GroupInspection? info;

  double? get effectiveDpi => info?.effectiveDpi;
}

final currentGroupsProvider = Provider<List<PlacedGroup>>((ref) {
  final project = ref.watch(projectProvider).project;
  final spreadIndex = ref.watch(editorProvider.select((e) => e.spread));
  final photos = ref.watch(photoLibraryProvider.select((l) => l.photos));
  if (ref.watch(resolvedSpreadProvider).spread == null) return const [];
  final groups =
      project.spreads[spreadIndex.clamp(0, project.spreads.length - 1)].groups;
  return [
    for (final (i, g) in groups.indexed)
      () {
        final photo = photos[g.imagePath];
        GroupInspection? info;
        if (photo != null) {
          try {
            info = inspectGroup(
              template: project.template,
              slotIds: g.slotIds,
              mode: g.mode,
              placement: g.placement,
              imageWidth: photo.source.width,
              imageHeight: photo.source.height,
            );
          } catch (_) {}
        }
        return PlacedGroup(index: i, group: g, photo: photo, info: info);
      }(),
  ];
});

extension ImageGroupCopy on ImageGroup {
  ImageGroup copyWith({
    String? imagePath,
    List<String>? slotIds,
    Object? placement = _unset,
    GapMode? mode,
  }) => ImageGroup(
    imagePath: imagePath ?? this.imagePath,
    slotIds: slotIds ?? this.slotIds,
    placement: identical(placement, _unset)
        ? this.placement
        : placement as Placement?,
    mode: mode ?? this.mode,
  );
}

const _unset = Object();
