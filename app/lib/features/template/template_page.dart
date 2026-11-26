import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/album.dart';
import '../../core/state.dart';
import '../../core/template_edit.dart';
import '../../core/viewport.dart';
import '../../core/widgets/appear.dart';
import '../../core/widgets/glass_card.dart';
import '../spreads/spread_canvas.dart';
import 'template_panels.dart';

/// Album template editor: structure, measurements, per-pocket tweaks, library.
class TemplatePage extends ConsumerStatefulWidget {
  const TemplatePage({super.key});

  @override
  ConsumerState<TemplatePage> createState() => _TemplatePageState();
}

class _TemplatePageState extends ConsumerState<TemplatePage> {
  String? _selected;
  EditPage _editPage = EditPage.left;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final template = ref.watch(templateProvider);
    final (:spread, :error) = ref.watch(resolvedSpreadProvider);
    final selected = TemplateEdit.slotIds(template).contains(_selected)
        ? _selected
        : null;
    final editPage = template.rightMode == RightPageMode.custom
        ? _editPage
        : EditPage.left;

    final schematic = GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            template.name,
            style: text.titleMedium,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            spread == null
                ? 'Invalid template'
                : '${spread.slots.length} pockets  ·  '
                      '${spread.widthMm.toStringAsFixed(1)} × '
                      '${spread.heightMm.toStringAsFixed(1)} mm visible  ·  click a pocket to edit it',
            key: const Key('spread-summary'),
            style: text.bodyMedium,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: spread != null
                ? LayoutBuilder(
                    builder: (context, c) => GestureDetector(
                      key: const Key('template-canvas'),
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => setState(
                        () => _selected = SpreadViewport(
                          c.biggest,
                          spread,
                        ).slotAt(d.localPosition)?.id,
                      ),
                      child: SpreadCanvas(
                        spread: spread,
                        selected: {?selected},
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      error ?? '',
                      key: const Key('template-error'),
                      style: text.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
          ),
          for (final w in spread?.warnings ?? const <String>[])
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(w, style: text.bodySmall)),
                ],
              ),
            ),
        ],
      ),
    );

    final panels = [
      const LibraryCard(),
      const SizedBox(height: 12),
      PagesCard(
        editPage: editPage,
        selected: selected,
        onEditPage: (p) => setState(() => _editPage = p),
        onSelect: (id) => setState(() => _selected = id),
      ),
      const SizedBox(height: 12),
      MeasurementsCard(editPage: editPage),
      Appear(
        child: selected == null
            ? null
            : PocketCard(
                slotId: selected,
                onClose: () => setState(() => _selected = null),
              ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: schematic),
              const SizedBox(width: 16),
              SizedBox(
                width: 400,
                child: SingleChildScrollView(child: Column(children: panels)),
              ),
            ],
          );
        }
        return ListView(
          children: [
            SizedBox(height: c.maxHeight * 0.55, child: schematic),
            const SizedBox(height: 12),
            ...panels,
          ],
        );
      },
    );
  }
}
