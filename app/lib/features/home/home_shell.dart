import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state.dart';
import '../../core/widgets/fade_indexed_stack.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/gradient_background.dart';
import '../../core/widgets/tile_logo.dart';
import '../../src/rust/api/app.dart';
import '../photos/photos_page.dart';
import '../spreads/spreads_page.dart';
import '../template/template_page.dart';

/// Rail on wide windows, bottom bar on narrow ones.
const _wideLayout = 1000.0;

const _destinations = [
  (Icons.photo_library_outlined, Icons.photo_library, 'Photos'),
  (Icons.auto_stories_outlined, Icons.auto_stories, 'Album'),
  (Icons.dashboard_customize_outlined, Icons.dashboard_customize, 'Spreads'),
];

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tab = 0;

  void _deleteSelection() {
    if (_tab != 2) return;
    final e = ref.read(editorProvider);
    if (e.selected.isNotEmpty) {
      ref.read(projectProvider.notifier).clearSlots(e.spread, e.selected);
    }
  }

  void _select(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final project = ref.read(projectProvider.notifier);
    final pages = FadeIndexedStack(
      index: _tab,
      children: const [PhotosPage(), TemplatePage(), SpreadsPage()],
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            project.undo,
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): project.redo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true):
            project.redo,
        const SingleActivator(LogicalKeyboardKey.delete): _deleteSelection,
      },
      child: Focus(
        autofocus: true,
        child: GradientBackground(
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= _wideLayout;
              final content = SafeArea(
                bottom: false,
                left: !wide,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 8 : 20,
                    16,
                    20,
                    wide ? 20 : 0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(showLogo: !wide),
                      const SizedBox(height: 14),
                      Expanded(child: pages),
                      if (!wide) const SizedBox(height: 8),
                    ],
                  ),
                ),
              );
              return Scaffold(
                body: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Rail(selected: _tab, onSelect: _select),
                          Expanded(child: content),
                        ],
                      )
                    : content,
                bottomNavigationBar: wide
                    ? null
                    : NavigationBar(
                        height: 64,
                        selectedIndex: _tab,
                        onDestinationSelected: _select,
                        destinations: [
                          for (final (icon, selected, label) in _destinations)
                            NavigationDestination(
                              icon: Icon(icon),
                              selectedIcon: Icon(selected),
                              label: label,
                            ),
                        ],
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      right: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 20),
        child: GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: NavigationRail(
            selectedIndex: selected,
            onDestinationSelected: onSelect,
            labelType: NavigationRailLabelType.all,
            groupAlignment: -0.85,
            leading: const Padding(
              padding: EdgeInsets.only(bottom: 20),
              child: TileLogo(size: 36),
            ),
            destinations: [
              for (final (icon, sel, label) in _destinations)
                NavigationRailDestination(
                  icon: Icon(icon),
                  selectedIcon: Icon(sel),
                  label: Text(label),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.showLogo});

  final bool showLogo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final mode = ref.watch(themeModeProvider);
    final (icon, label) = switch (mode) {
      ThemeMode.system => (Icons.brightness_auto_outlined, 'Theme: system'),
      ThemeMode.light => (Icons.light_mode_outlined, 'Theme: light'),
      ThemeMode.dark => (Icons.dark_mode_outlined, 'Theme: dark'),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (showLogo) ...[const TileLogo(size: 30), const SizedBox(width: 12)],
        Text('Tile Boss', style: text.headlineMedium),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            'One photo, many pockets  ·  core v${coreVersion()}',
            style: text.bodySmall?.copyWith(
              color: text.bodySmall?.color?.withValues(alpha: 0.7),
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconButton(
          key: const Key('theme-toggle'),
          tooltip: label,
          onPressed: ref.read(themeModeProvider.notifier).cycle,
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (child, a) => RotationTransition(
              turns: Tween(begin: 0.75, end: 1.0).animate(a),
              child: FadeTransition(opacity: a, child: child),
            ),
            child: Icon(icon, key: ValueKey(mode)),
          ),
        ),
      ],
    );
  }
}
