import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/file_dialogs.dart';

import '../../core/album.dart';
import '../../core/doc_types.dart';
import '../../core/state.dart';
import '../../core/template_edit.dart';
import '../../core/template_library.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/mm_field.dart';

AlbumTemplate _template(WidgetRef ref) => ref.read(templateProvider);

void _apply(WidgetRef ref, AlbumTemplate t, {String? coalesce}) =>
    ref.read(projectProvider.notifier).setTemplate(t, coalesce: coalesce);

void _applyPage(
  WidgetRef ref,
  EditPage page,
  PageLayout layout, {
  String? coalesce,
}) => _apply(
  ref,
  TemplateEdit.withPage(_template(ref), page, layout),
  coalesce: coalesce,
);

// --- Library ---------------------------------------------------------------

/// Built-in presets and saved templates; name, save, delete, import, export.
class LibraryCard extends ConsumerStatefulWidget {
  const LibraryCard({super.key});

  @override
  ConsumerState<LibraryCard> createState() => _LibraryCardState();
}

class _LibraryCardState extends ConsumerState<LibraryCard> {
  late final _presets = albumPresets();
  late final _name = TextEditingController(text: _template(ref).name);
  String? _message;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _load(AlbumTemplate t) {
    _apply(ref, t);
    _name.text = t.name;
    setState(() => _message = null);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final t = _template(ref).copyWith(name: name);
    _apply(ref, t);
    await ref.read(templateLibraryProvider.notifier).save(t);
    if (mounted) setState(() => _message = 'Saved “$name”');
  }

  Future<void> _import() async {
    final f = await FileDialogs.openFile(ref, DialogKind.template, const [
      layoutTypes,
      olderJsonTypes,
    ]);
    if (f == null) return;
    try {
      _load(templateFromJson(json: await File(f.path).readAsString()));
    } catch (e) {
      setState(() => _message = 'Not a template: $e');
    }
  }

  Future<void> _export() async {
    final t = _template(ref);
    final loc = await FileDialogs.saveLocation(
      ref,
      DialogKind.template,
      const [layoutTypes],
      suggestedName: suggestName(
        null,
        t.name.replaceAll(RegExp(r'[^\w\- ]'), '_'),
        layoutExt,
      ),
    );
    if (loc == null) return;
    final path = ensureExt(loc.path, layoutExt);
    await File(path).writeAsString(templateToJson(template: t));
    if (mounted) setState(() => _message = 'Exported to $path');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final saved =
        ref.watch(templateLibraryProvider).value ?? const <AlbumTemplate>[];
    final current = ref.watch(templateProvider);
    ref.listen(templateProvider.select((t) => t.name), (_, name) {
      if (_name.text != name) _name.text = name;
    });
    final isSaved = saved.any((t) => t.name == current.name);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Album', style: text.titleMedium),
              const Spacer(),
              MenuAnchor(
                menuChildren: [
                  for (final p in _presets)
                    MenuItemButton(
                      onPressed: () => _load(p),
                      child: Text(p.name),
                    ),
                  if (saved.isNotEmpty) const Divider(),
                  for (final t in saved)
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.bookmark_outline),
                      onPressed: () => _load(t),
                      child: Text(t.name),
                    ),
                ],
                builder: (context, controller, _) => TextButton.icon(
                  key: const Key('template-menu'),
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  icon: const Icon(Icons.auto_stories_outlined),
                  label: const Text('Templates'),
                ),
              ),
            ],
          ),
          TextField(
            key: const Key('template-name'),
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name'),
            onSubmitted: (v) => v.trim().isEmpty
                ? null
                : _apply(ref, _template(ref).copyWith(name: v.trim())),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                key: const Key('save-template'),
                onPressed: _save,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('Save'),
              ),
              IconButton(
                tooltip: 'Delete from library',
                onPressed: isSaved
                    ? () async {
                        await ref
                            .read(templateLibraryProvider.notifier)
                            .delete(current.name);
                        if (mounted) {
                          setState(
                            () => _message = 'Deleted “${current.name}”',
                          );
                        }
                      }
                    : null,
                icon: const Icon(Icons.bookmark_remove_outlined),
              ),
              IconButton(
                tooltip: 'Import template…',
                onPressed: _import,
                icon: const Icon(Icons.file_open_outlined),
              ),
              IconButton(
                tooltip: 'Export template…',
                onPressed: _export,
                icon: const Icon(Icons.ios_share),
              ),
            ],
          ),
          if (_message != null)
            Text(
              _message!,
              key: const Key('library-message'),
              style: text.bodySmall,
            ),
        ],
      ),
    );
  }
}

// --- Pages & columns ---------------------------------------------------------

class PagesCard extends ConsumerWidget {
  const PagesCard({
    super.key,
    required this.editPage,
    required this.selected,
    required this.onEditPage,
    required this.onSelect,
  });

  final EditPage editPage;
  final String? selected;
  final ValueChanged<EditPage> onEditPage;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final t = ref.watch(templateProvider);
    final page = TemplateEdit.pageOf(t, editPage);
    final prefix = editPage == EditPage.right ? 'R' : 'L';
    final pageName = switch ((editPage, t.rightMode)) {
      (EditPage.right, _) => 'Right page',
      (_, RightPageMode.none) => 'Page',
      (_, RightPageMode.custom) => 'Left page',
      _ => 'Left page (right page follows)',
    };

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Right page', style: text.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<RightPageMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: RightPageMode.none, label: Text('None')),
              ButtonSegment(value: RightPageMode.same, label: Text('Same')),
              ButtonSegment(value: RightPageMode.mirror, label: Text('Mirror')),
              ButtonSegment(value: RightPageMode.custom, label: Text('Custom')),
            ],
            selected: {t.rightMode},
            onSelectionChanged: (s) =>
                _apply(ref, TemplateEdit.setRightMode(t, s.first)),
          ),
          if (t.rightMode == RightPageMode.custom) ...[
            const SizedBox(height: 8),
            SegmentedButton<EditPage>(
              segments: const [
                ButtonSegment(
                  value: EditPage.left,
                  label: Text('Edit left'),
                  icon: Icon(Icons.chevron_left),
                ),
                ButtonSegment(
                  value: EditPage.right,
                  label: Text('Edit right'),
                  icon: Icon(Icons.chevron_right),
                ),
              ],
              selected: {editPage},
              onSelectionChanged: (s) => onEditPage(s.first),
            ),
          ],
          const SizedBox(height: 16),
          if (page.freeform != null)
            _FreeformPockets(
              pageName: pageName,
              editPage: editPage,
              selected: selected,
              onSelect: onSelect,
            )
          else ...[
            Text('$pageName: columns', style: text.titleSmall),
            const SizedBox(height: 4),
            for (final (c, col) in page.columns.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 44,
                      child: Text('C${c + 1}', style: text.labelLarge),
                    ),
                    Expanded(
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final (r, s) in col.slots.indexed)
                            InputChip(
                              key: Key(
                                'pocket-chip-$prefix-c${c + 1}-r${r + 1}',
                              ),
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                s.orientation == PrintOrientation.portrait
                                    ? Icons.crop_portrait
                                    : Icons.crop_landscape,
                                size: 18,
                              ),
                              label: Text(s.print.label),
                              selected:
                                  selected == '$prefix-c${c + 1}-r${r + 1}',
                              onSelected: (_) =>
                                  onSelect('$prefix-c${c + 1}-r${r + 1}'),
                              onDeleted: () => _applyPage(
                                ref,
                                editPage,
                                TemplateEdit.removePocket(page, c, r),
                              ),
                              deleteButtonTooltipMessage: 'Remove pocket',
                            ),
                          IconButton(
                            key: Key('add-pocket-$c'),
                            tooltip: 'Add pocket to column ${c + 1}',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _applyPage(
                              ref,
                              editPage,
                              TemplateEdit.addPocket(page, c),
                            ),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      key: Key('column-menu-$c'),
                      tooltip: 'Column ${c + 1}',
                      onSelected: (a) {
                        final next = switch (a) {
                          'left' => TemplateEdit.moveColumn(page, c, c - 1),
                          'right' => TemplateEdit.moveColumn(page, c, c + 1),
                          'portrait' => TemplateEdit.setColumnOrientation(
                            page,
                            c,
                            PrintOrientation.portrait,
                          ),
                          'landscape' => TemplateEdit.setColumnOrientation(
                            page,
                            c,
                            PrintOrientation.landscape,
                          ),
                          _ => TemplateEdit.removeColumn(page, c),
                        };
                        _applyPage(ref, editPage, next);
                      },
                      itemBuilder: (_) => [
                        if (c > 0)
                          const PopupMenuItem(
                            value: 'left',
                            child: Text('Move left'),
                          ),
                        if (c < page.columns.length - 1)
                          const PopupMenuItem(
                            value: 'right',
                            child: Text('Move right'),
                          ),
                        const PopupMenuItem(
                          value: 'portrait',
                          child: Text('All portrait'),
                        ),
                        const PopupMenuItem(
                          value: 'landscape',
                          child: Text('All landscape'),
                        ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete column'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('add-column'),
                  onPressed: () =>
                      _applyPage(ref, editPage, TemplateEdit.addColumn(page)),
                  icon: const Icon(Icons.view_column_outlined),
                  label: const Text('Add column'),
                ),
                Tooltip(
                  message:
                      'Place pockets freely: drag them on the album, add or '
                      'remove any pocket. Everything stays where it is now.',
                  child: OutlinedButton.icon(
                    key: const Key('to-freeform'),
                    onPressed: () => _toFreeform(context, ref, editPage),
                    icon: const Icon(Icons.open_with),
                    label: const Text('Convert to freeform'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _toFreeform(BuildContext context, WidgetRef ref, EditPage page) {
    try {
      _apply(
        ref,
        templateToFreeform(
          template: _template(ref),
          side: page == EditPage.right ? PageSide.right : PageSide.left,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Fix the template first: $e')));
    }
  }
}

/// Pockets of a freeform page: select, remove, add; back to columns.
class _FreeformPockets extends ConsumerWidget {
  const _FreeformPockets({
    required this.pageName,
    required this.editPage,
    required this.selected,
    required this.onSelect,
  });

  final String pageName;
  final EditPage editPage;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final t = ref.watch(templateProvider);
    final page = TemplateEdit.pageOf(t, editPage);
    final pockets = page.freeform!;
    final prefix = editPage == EditPage.right ? 'R' : 'L';
    final selectedSource = selected == null
        ? null
        : TemplateEdit.sourceOf(t, selected!);
    final like = selectedSource?.page == editPage
        ? TemplateEdit.specAt(t, TemplateEdit.sourceId(t, selectedSource!))
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('$pageName: freeform pockets', style: text.titleSmall),
        Text(
          'Drag pockets on the album; they snap to other pockets and to the '
          'gaps below (hold Alt to place freely).',
          style: text.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final (i, f) in pockets.indexed)
              InputChip(
                key: Key('pocket-chip-$prefix-${f.name}'),
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  f.spec.orientation == PrintOrientation.portrait
                      ? Icons.crop_portrait
                      : Icons.crop_landscape,
                  size: 18,
                ),
                label: Text('${f.name} · ${f.spec.print.label}'),
                selected: selected == '$prefix-${f.name}',
                onSelected: (_) => onSelect('$prefix-${f.name}'),
                onDeleted: pockets.length > 1
                    ? () => _applyPage(
                        ref,
                        editPage,
                        TemplateEdit.removeFree(page, i),
                      )
                    : null,
                deleteButtonTooltipMessage: 'Remove pocket',
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              key: const Key('add-free-pocket'),
              onPressed: () {
                final next = TemplateEdit.addFree(page, like: like);
                _applyPage(ref, editPage, next);
                onSelect('$prefix-${next.freeform!.last.name}');
              },
              icon: const Icon(Icons.add),
              label: Text(like == null ? 'Add pocket' : 'Add pocket like it'),
            ),
            Tooltip(
              message:
                  'Go back to the columns this page had before it became '
                  'freeform (freeform changes are dropped; Undo restores them).',
              child: OutlinedButton.icon(
                key: const Key('back-to-columns'),
                onPressed: () =>
                    _applyPage(ref, editPage, TemplateEdit.backToColumns(page)),
                icon: const Icon(Icons.view_column_outlined),
                label: const Text('Back to columns'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// --- Measurements ------------------------------------------------------------

class MeasurementsCard extends ConsumerStatefulWidget {
  const MeasurementsCard({super.key, required this.editPage});

  final EditPage editPage;

  @override
  ConsumerState<MeasurementsCard> createState() => _MeasurementsCardState();
}

class _MeasurementsCardState extends ConsumerState<MeasurementsCard> {
  /// Show four per-side fields even while all sides happen to be equal.
  bool _perSide = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final editPage = widget.editPage;
    final t = ref.watch(templateProvider);
    final page = TemplateEdit.pageOf(t, editPage);
    final inset = page.pocketInset;
    final perSide = _perSide || !inset.isUniform;
    final free = page.freeform != null;
    void setPage(PageLayout p, String key) =>
        _applyPage(ref, editPage, p, coalesce: key);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Measurements', style: text.titleSmall),
          Text(
            free
                ? 'Freeform pockets snap to these gaps (between the visible '
                      'photo areas).'
                : 'Gaps are measured between the visible photo areas.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 4),
          MmSliderField(
            key: const Key('column-gap'),
            label: free ? 'Gap side by side' : 'Column gap',
            value: page.columnGapMm,
            max: 40,
            onChanged: (v) => setPage(page.copyWith(columnGapMm: v), 'colgap'),
          ),
          MmSliderField(
            key: const Key('row-gap'),
            label: free ? 'Gap stacked' : 'Row gap',
            value: page.rowGapMm,
            max: 20,
            onChanged: (v) => setPage(page.copyWith(rowGapMm: v), 'rowgap'),
          ),
          if (t.rightMode != RightPageMode.none)
            MmSliderField(
              key: const Key('spine-gap'),
              label: 'Spine gap',
              value: t.spineGapMm,
              max: 100,
              onChanged: (v) =>
                  _apply(ref, t.copyWith(spineGapMm: v), coalesce: 'spine'),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Hidden edge', style: text.bodyMedium),
              const Spacer(),
              const Text('Same on all sides'),
              Switch(
                key: const Key('uniform-inset'),
                value: !perSide,
                onChanged: (same) {
                  setState(() => _perSide = !same);
                  if (same && !inset.isUniform) {
                    setPage(
                      page.copyWith(pocketInset: InsetsX.all(inset.top)),
                      'inset',
                    );
                  }
                },
              ),
            ],
          ),
          if (!perSide)
            MmSliderField(
              key: const Key('hidden-edge'),
              label: 'All sides',
              value: inset.top,
              max: 10,
              onChanged: (v) =>
                  setPage(page.copyWith(pocketInset: InsetsX.all(v)), 'inset'),
            )
          else
            InsetsEditor(
              insets: inset,
              onChanged: (i) => setPage(page.copyWith(pocketInset: i), 'inset'),
            ),
          const SizedBox(height: 12),
          Text(
            free ? 'Vertical alignment of the pages' : 'Column alignment',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 6),
          SegmentedButton<VAlign>(
            segments: const [
              ButtonSegment(value: VAlign.top, label: Text('Top')),
              ButtonSegment(value: VAlign.center, label: Text('Center')),
              ButtonSegment(value: VAlign.bottom, label: Text('Bottom')),
            ],
            selected: {t.vAlign},
            onSelectionChanged: (s) => _apply(ref, t.copyWith(vAlign: s.first)),
          ),
        ],
      ),
    );
  }
}

/// Four per-side mm fields.
class InsetsEditor extends StatelessWidget {
  const InsetsEditor({
    super.key,
    required this.insets,
    required this.onChanged,
  });

  final Insets insets;
  final ValueChanged<Insets> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      MmField(
        label: 'Top',
        value: insets.top,
        max: 50,
        onChanged: (v) => onChanged(insets.copyWith(top: v)),
      ),
      MmField(
        label: 'Right',
        value: insets.right,
        max: 50,
        onChanged: (v) => onChanged(insets.copyWith(right: v)),
      ),
      MmField(
        label: 'Bottom',
        value: insets.bottom,
        max: 50,
        onChanged: (v) => onChanged(insets.copyWith(bottom: v)),
      ),
      MmField(
        label: 'Left',
        value: insets.left,
        max: 50,
        onChanged: (v) => onChanged(insets.copyWith(left: v)),
      ),
    ],
  );
}

/// Slider (one undo step per drag) plus an exact mm field.
class MmSliderField extends ConsumerWidget {
  const MmSliderField({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value, max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.read(projectProvider.notifier);
    return Row(
      children: [
        SizedBox(width: 92, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.clamp(0, max),
            max: max,
            divisions: (max * 2).round(),
            onChangeStart: (_) => project.beginGesture(),
            onChanged: onChanged,
            onChangeEnd: (_) => project.endGesture(),
          ),
        ),
        MmField(value: value, max: 200, width: 92, onChanged: onChanged),
      ],
    );
  }
}

// --- Single pocket -----------------------------------------------------------

class PocketCard extends ConsumerWidget {
  const PocketCard({super.key, required this.slotId, required this.onClose});

  final String slotId;
  final VoidCallback onClose;

  static const _nudgeStep = 0.5;

  Future<PrintSize?> _customSize(
    BuildContext context,
    PrintSize current,
  ) async {
    final label = TextEditingController(text: current.label);
    var short = current.shortMm, long = current.longMm;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Custom print size'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: label,
              decoration: const InputDecoration(
                labelText: 'Label (folder name)',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                MmField(
                  label: 'Short side',
                  value: short,
                  min: 10,
                  max: 1000,
                  width: 120,
                  onChanged: (v) => short = v,
                ),
                const SizedBox(width: 12),
                MmField(
                  label: 'Long side',
                  value: long,
                  min: 10,
                  max: 1000,
                  width: 120,
                  onChanged: (v) => long = v,
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    final name = label.text.trim();
    label.dispose();
    if (ok != true || name.isEmpty) return null;
    return PrintSize(
      label: name,
      shortMm: short < long ? short : long,
      longMm: short < long ? long : short,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final t = ref.watch(templateProvider);
    final spec = TemplateEdit.specAt(t, slotId);
    final src = TemplateEdit.sourceOf(t, slotId);
    if (spec == null || src == null) return const SizedBox.shrink();
    final nudge = TemplateEdit.nudgeOf(t, slotId);
    final dx = nudge?.dxMm ?? 0, dy = nudge?.dyMm ?? 0;
    final page = TemplateEdit.pageOf(t, src.page);
    final pageInset = src.mirrored
        ? page.pocketInset.mirrored
        : page.pocketInset;
    final standard = standardPrintSizes();
    final sizes = [
      ...standard,
      if (!standard.any((s) => s.label == spec.print.label)) spec.print,
    ];
    final linked =
        slotId.startsWith('R') && t.rightMode != RightPageMode.custom;
    final linkedTo = TemplateEdit.sourceId(t, src);
    final free = src.free != null ? page.freeform![src.free!] : null;
    void setPosition(double x, double y) => _apply(
      ref,
      TemplateEdit.moveFree(t, src, x, y),
      coalesce: 'position-$slotId',
    );

    void setSpec(SlotSpec s) =>
        _apply(ref, TemplateEdit.setSpecAt(t, slotId, s));
    void setNudge(double x, double y) => _apply(
      ref,
      TemplateEdit.setNudge(t, slotId, x, y),
      coalesce: 'nudge-$slotId',
    );

    return GlassCard(
      key: const Key('pocket-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Pocket $slotId', style: text.titleSmall),
              const Spacer(),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (linked)
            Text(
              '${src.mirrored ? 'Mirrors' : 'Same as'} $linkedTo: size and hidden edge change both. '
              'The nudge is only for this pocket.',
              style: text.bodySmall,
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(width: 72, child: Text('Print')),
              Expanded(
                child: DropdownButton<String>(
                  key: const Key('pocket-size'),
                  isExpanded: true,
                  value: spec.print.label,
                  items: [
                    for (final s in sizes)
                      DropdownMenuItem(
                        value: s.label,
                        child: Text(s.description),
                      ),
                    const DropdownMenuItem(
                      value: '\u0000custom',
                      child: Text('Custom…'),
                    ),
                  ],
                  onChanged: (v) async {
                    if (v == '\u0000custom') {
                      final custom = await _customSize(context, spec.print);
                      if (custom != null) setSpec(spec.copyWith(print: custom));
                    } else if (v != null) {
                      setSpec(
                        spec.copyWith(
                          print: sizes.firstWhere((s) => s.label == v),
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SegmentedButton<PrintOrientation>(
            key: const Key('pocket-orientation'),
            segments: const [
              ButtonSegment(
                value: PrintOrientation.portrait,
                label: Text('Portrait'),
                icon: Icon(Icons.crop_portrait),
              ),
              ButtonSegment(
                value: PrintOrientation.landscape,
                label: Text('Landscape'),
                icon: Icon(Icons.crop_landscape),
              ),
            ],
            selected: {spec.orientation},
            onSelectionChanged: (s) =>
                setSpec(spec.copyWith(orientation: s.first)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(child: Text('Own hidden edge')),
              Switch(
                key: const Key('own-inset'),
                value: spec.insetOverride != null,
                onChanged: (on) => setSpec(
                  spec.copyWith(insetOverride: on ? pageInset : null),
                ),
              ),
            ],
          ),
          if (spec.insetOverride case final o?)
            InsetsEditor(
              insets: o,
              onChanged: (i) => setSpec(spec.copyWith(insetOverride: i)),
            ),
          if (free != null && !linked) ...[
            const SizedBox(height: 12),
            Text('Position', style: text.bodyMedium),
            Text(
              'Top-left of the visible area, in mm. Only the distances '
              'between pockets matter.',
              style: text.bodySmall,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MmField(
                  key: const Key('free-x'),
                  width: 112,
                  label: '→ x',
                  value: free.xMm,
                  min: -2000,
                  max: 2000,
                  onChanged: (v) => setPosition(v, free.yMm),
                ),
                MmField(
                  key: const Key('free-y'),
                  width: 112,
                  label: '↓ y',
                  value: free.yMm,
                  min: -2000,
                  max: 2000,
                  onChanged: (v) => setPosition(free.xMm, v),
                ),
                TextButton.icon(
                  key: const Key('delete-free-pocket'),
                  onPressed: page.freeform!.length > 1
                      ? () {
                          _applyPage(
                            ref,
                            src.page,
                            TemplateEdit.removeFree(page, src.free!),
                          );
                          onClose();
                        }
                      : null,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete pocket'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text('Nudge (fine position)', style: text.bodyMedium),
          const SizedBox(height: 6),
          Row(
            children: [
              Column(
                children: [
                  IconButton(
                    key: const Key('nudge-up'),
                    onPressed: () => setNudge(dx, dy - _nudgeStep),
                    icon: const Icon(Icons.keyboard_arrow_up),
                  ),
                  Row(
                    children: [
                      IconButton(
                        key: const Key('nudge-left'),
                        onPressed: () => setNudge(dx - _nudgeStep, dy),
                        icon: const Icon(Icons.keyboard_arrow_left),
                      ),
                      IconButton(
                        key: const Key('nudge-right'),
                        onPressed: () => setNudge(dx + _nudgeStep, dy),
                        icon: const Icon(Icons.keyboard_arrow_right),
                      ),
                    ],
                  ),
                  IconButton(
                    key: const Key('nudge-down'),
                    onPressed: () => setNudge(dx, dy + _nudgeStep),
                    icon: const Icon(Icons.keyboard_arrow_down),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MmField(
                      label: '→ x',
                      value: dx,
                      min: -50,
                      max: 50,
                      onChanged: (v) => setNudge(v, dy),
                    ),
                    MmField(
                      label: '↓ y',
                      value: dy,
                      min: -50,
                      max: 50,
                      onChanged: (v) => setNudge(dx, v),
                    ),
                    TextButton(
                      onPressed: nudge == null ? null : () => setNudge(0, 0),
                      child: const Text('Reset'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
