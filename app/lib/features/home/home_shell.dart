import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state.dart';
import '../../core/widgets/gradient_background.dart';
import '../../src/rust/api/app.dart';
import '../photos/photos_page.dart';
import '../spreads/spreads_page.dart';
import '../template/template_page.dart';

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

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final project = ref.read(projectProvider.notifier);
    // Gradient wraps the whole Scaffold so the nav bar sits on it too.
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
          child: Scaffold(
            body: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          'Tile Boss',
                          style: text.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'One photo, many pockets  ·  core v${coreVersion()}',
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: IndexedStack(
                        index: _tab,
                        children: const [
                          PhotosPage(),
                          TemplatePage(),
                          SpreadsPage(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            bottomNavigationBar: NavigationBar(
              backgroundColor: Colors.transparent,
              height: 64,
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.photo_library_outlined),
                  label: 'Photos',
                ),
                NavigationDestination(
                  icon: Icon(Icons.auto_stories_outlined),
                  label: 'Album',
                ),
                NavigationDestination(
                  icon: Icon(Icons.dashboard_customize_outlined),
                  label: 'Spreads',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
