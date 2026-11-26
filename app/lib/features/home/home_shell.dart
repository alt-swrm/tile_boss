import 'package:flutter/material.dart';

import '../../core/widgets/gradient_background.dart';
import '../../src/rust/api/app.dart';
import '../preview/preview_page.dart';
import '../print/print_page.dart';
import '../template/template_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Gradient wraps the whole Scaffold so the nav bar sits on it too.
    return GradientBackground(
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tile Boss',
                  style: text.displaySmall?.copyWith(
                    fontWeight: FontWeight.w300,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'One photo, many pockets.  ·  core v${coreVersion()}',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    children: const [
                      PreviewPage(),
                      TemplatePage(),
                      PrintPage(),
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
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.photo_outlined),
              label: 'Photo',
            ),
            NavigationDestination(
              icon: Icon(Icons.auto_stories_outlined),
              label: 'Album',
            ),
            NavigationDestination(
              icon: Icon(Icons.print_outlined),
              label: 'Print',
            ),
          ],
        ),
      ),
    );
  }
}
