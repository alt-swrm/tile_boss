import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state.dart';
import '../../core/widgets/glass_card.dart';

/// Spread navigator: pick, add, duplicate, reorder, delete spreads.
class SpreadStrip extends ConsumerWidget {
  const SpreadStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spreads = ref.watch(projectProvider.select((s) => s.project.spreads));
    final current = ref.watch(editorProvider.select((e) => e.spread));
    final project = ref.read(projectProvider.notifier);
    final editor = ref.read(editorProvider.notifier);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (i, s) in spreads.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        key: Key('spread-chip-$i'),
                        label: Text(
                          s.groups.isEmpty
                              ? '${i + 1}'
                              : '${i + 1} · ${s.groups.length}📷',
                        ),
                        selected: i == current,
                        onSelected: (_) => editor.showSpread(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Move left',
            onPressed: current > 0
                ? () {
                    project.moveSpread(current, current - 1);
                    editor.showSpread(current - 1);
                  }
                : null,
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Move right',
            onPressed: current < spreads.length - 1
                ? () {
                    project.moveSpread(current, current + 1);
                    editor.showSpread(current + 1);
                  }
                : null,
            icon: const Icon(Icons.chevron_right),
          ),
          IconButton(
            tooltip: 'Duplicate spread',
            onPressed: () {
              project.duplicateSpread(current);
              editor.showSpread(current + 1);
            },
            icon: const Icon(Icons.copy_all_outlined),
          ),
          IconButton(
            tooltip: 'Delete spread',
            onPressed: spreads.length > 1
                ? () {
                    project.removeSpread(current);
                    editor.showSpread(
                      (current - 1).clamp(0, spreads.length - 2),
                    );
                  }
                : null,
            icon: const Icon(Icons.delete_outline),
          ),
          FilledButton.tonalIcon(
            key: const Key('add-spread'),
            onPressed: () {
              project.addSpread(after: current);
              editor.showSpread(current + 1);
            },
            icon: const Icon(Icons.add),
            label: const Text('Spread'),
          ),
        ],
      ),
    );
  }
}
