import 'dart:io';
import 'dart:ui' show AppExitType;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/doc_types.dart';
import '../../core/platform_keys.dart';
import '../../core/state.dart';
import '../../core/widgets/fade_indexed_stack.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/gradient_background.dart';
import '../../core/widgets/tile_logo.dart';
import '../../src/rust/api/app.dart';
import '../photos/photos_page.dart';
import '../settings/settings_page.dart';
import '../spreads/spreads_page.dart';
import '../template/template_page.dart';
import 'open_docs.dart';
import 'shortcuts_dialog.dart';

/// Rail on wide windows, bottom bar on narrow ones.
const _wideLayout = 1000.0;

/// Index of the settings page (opened from the gear, not a destination).
const _settingsTab = 3;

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
    if (_tab == 0) {
      final selected = ref.read(photoLibraryProvider).selected;
      if (selected != null) removePhoto(context, ref, selected);
      return;
    }
    if (_tab != 2) return;
    final e = ref.read(editorProvider);
    if (e.selected.isNotEmpty) {
      ref.read(projectProvider.notifier).clearSlots(e.spread, e.selected);
    }
  }

  void _select(int i) => setState(() => _tab = i);

  void _openPhotos() {
    _select(0);
    pickPhotos(context, ref);
  }

  void _quit() =>
      ServicesBinding.instance.exitApplication(AppExitType.cancelable);

  /// Ctrl/Cmd+A on Spreads selects every pocket of the spread, unless a
  /// text field has the focus (then it selects the text, as usual).
  KeyEventResult _selectAllKey(FocusNode _, KeyEvent e) {
    final keys = HardwareKeyboard.instance;
    final primary = PlatformKeys.apple
        ? keys.isMetaPressed
        : keys.isControlPressed;
    if (e is! KeyDownEvent ||
        e.logicalKey != LogicalKeyboardKey.keyA ||
        !primary ||
        keys.isShiftPressed ||
        keys.isAltPressed ||
        _tab != 2 ||
        PlatformKeys.editingText) {
      return KeyEventResult.ignored;
    }
    final spread = ref.read(resolvedSpreadProvider).spread;
    if (spread == null) return KeyEventResult.ignored;
    ref.read(editorProvider.notifier).select({
      for (final s in spread.slots) s.id,
    });
    return KeyEventResult.handled;
  }

  /// New project (asks about unsaved changes), then the Photos tab.
  Future<void> _newProject() async {
    if (await newProject(context, ref) && mounted) _select(0);
  }

  @override
  void initState() {
    super.initState();
    // Photos used by the project but not open (e.g. after undoing a
    // removal) are opened again in the background.
    ref.listenManual(projectProvider, (_, next) {
      final lib = ref.read(photoLibraryProvider.notifier);
      final open = ref.read(photoLibraryProvider).photos;
      for (final s in next.project.spreads) {
        for (final g in s.groups) {
          if (!open.containsKey(g.imagePath) &&
              !lib.failed.contains(g.imagePath)) {
            lib.open(g.imagePath, select: false);
          }
        }
      }
    });
    // Documents from the command line (Linux, Files) or from Finder.
    final docs = docsFromArgs(ref.read(launchArgsProvider));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openDocs(docs);
      SystemOpenRequests.listen(_openDocs);
    });
  }

  /// Open each of [paths]; the last one decides the tab shown.
  Future<void> _openDocs(List<String> paths) async {
    if (paths.isEmpty) return;
    final open = docOpener(ref);
    final messenger = ScaffoldMessenger.maybeOf(context);
    for (final p in paths) {
      try {
        final tab = await open(p);
        if (mounted) _select(tab == DocTab.album ? 1 : 2);
      } catch (e) {
        messenger?.showSnackBar(SnackBar(content: Text('Cannot open $p: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final project = ref.read(projectProvider.notifier);
    final pages = FadeIndexedStack(
      index: _tab,
      children: const [
        PhotosPage(),
        TemplatePage(),
        SpreadsPage(),
        SettingsPage(),
      ],
    );

    final shell = CallbackShortcuts(
      bindings: {
        PlatformKeys.primary(LogicalKeyboardKey.keyZ): project.undo,
        PlatformKeys.primary(LogicalKeyboardKey.keyZ, shift: true):
            project.redo,
        if (!PlatformKeys.apple)
          PlatformKeys.primary(LogicalKeyboardKey.keyY): project.redo,
        for (final key in PlatformKeys.delete) key: _deleteSelection,
        // On macOS the menu bar has these too; its key equivalents take
        // the keys first there.
        PlatformKeys.primary(LogicalKeyboardKey.keyO): _openPhotos,
        PlatformKeys.primary(LogicalKeyboardKey.keyN): _newProject,
        PlatformKeys.primary(LogicalKeyboardKey.keyO, shift: true): () =>
            openProject(ref),
        PlatformKeys.primary(LogicalKeyboardKey.keyS): () => saveProject(ref),
        PlatformKeys.primary(LogicalKeyboardKey.keyS, shift: true): () =>
            saveProject(ref, ask: true),
        PlatformKeys.primary(LogicalKeyboardKey.comma): () =>
            _select(_settingsTab),
        if (!Platform.isMacOS) ...{
          // macOS: Quit comes from the app menu.
          PlatformKeys.primary(LogicalKeyboardKey.keyQ): _quit,
          const SingleActivator(LogicalKeyboardKey.f1): () =>
              showShortcuts(context),
        },
        CharacterActivator(
          '?',
          control: !PlatformKeys.apple,
          meta: PlatformKeys.apple,
        ): () =>
            showShortcuts(context),
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _selectAllKey,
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
                      _Header(
                        showLogo: !wide,
                        onSettings: wide ? null : () => _select(_settingsTab),
                      ),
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
                        selectedIndex: _tab < _destinations.length ? _tab : 0,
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
    return Platform.isMacOS ? _macMenuBar(shell) : shell;
  }

  /// Undo/redo from the menu: a focused text field undoes its own typing
  /// (the menu's key equivalent may reach us instead of the field).
  void _menuUndo({bool redo = false}) {
    final focus = primaryFocus?.context;
    if (PlatformKeys.editingText && focus != null) {
      Actions.maybeInvoke(
        focus,
        redo
            ? const RedoTextIntent(SelectionChangedCause.keyboard)
            : const UndoTextIntent(SelectionChangedCause.keyboard),
      );
      return;
    }
    final project = ref.read(projectProvider.notifier);
    redo ? project.redo() : project.undo();
  }

  /// The native macOS menu bar (replaces the default one from MainMenu.xib).
  Widget _macMenuBar(Widget child) {
    PlatformMenuItem item(
      String label,
      VoidCallback onSelected, [
      MenuSerializableShortcut? shortcut,
    ]) => PlatformMenuItem(
      label: label,
      shortcut: shortcut,
      onSelected: onSelected,
    );
    PlatformMenuItemGroup provided(List<PlatformProvidedMenuItemType> types) =>
        PlatformMenuItemGroup(
          members: [
            for (final t in types)
              if (PlatformProvidedMenuItem.hasMenu(t))
                PlatformProvidedMenuItem(type: t),
          ],
        );
    const cmd = SingleActivator.new;
    return PlatformMenuBar(
      menus: [
        PlatformMenu(
          label: 'Tile Boss',
          menus: [
            provided([PlatformProvidedMenuItemType.about]),
            PlatformMenuItemGroup(
              members: [
                item(
                  'Settings…',
                  () => _select(_settingsTab),
                  cmd(LogicalKeyboardKey.comma, meta: true),
                ),
              ],
            ),
            provided([PlatformProvidedMenuItemType.servicesSubmenu]),
            provided([
              PlatformProvidedMenuItemType.hide,
              PlatformProvidedMenuItemType.hideOtherApplications,
              PlatformProvidedMenuItemType.showAllApplications,
            ]),
            provided([PlatformProvidedMenuItemType.quit]),
          ],
        ),
        PlatformMenu(
          label: 'File',
          menus: [
            item(
              'New Project',
              _newProject,
              cmd(LogicalKeyboardKey.keyN, meta: true),
            ),
            item(
              'Open Photos…',
              _openPhotos,
              cmd(LogicalKeyboardKey.keyO, meta: true),
            ),
            item(
              'Open Project…',
              () => openProject(ref),
              cmd(LogicalKeyboardKey.keyO, meta: true, shift: true),
            ),
            item(
              'Save Project',
              () => saveProject(ref),
              cmd(LogicalKeyboardKey.keyS, meta: true),
            ),
            item(
              'Save Project As…',
              () => saveProject(ref, ask: true),
              cmd(LogicalKeyboardKey.keyS, meta: true, shift: true),
            ),
          ],
        ),
        PlatformMenu(
          label: 'Edit',
          menus: [
            item('Undo', _menuUndo, cmd(LogicalKeyboardKey.keyZ, meta: true)),
            item(
              'Redo',
              () => _menuUndo(redo: true),
              cmd(LogicalKeyboardKey.keyZ, meta: true, shift: true),
            ),
          ],
        ),
        PlatformMenu(
          label: 'Window',
          menus: [
            provided([
              PlatformProvidedMenuItemType.minimizeWindow,
              PlatformProvidedMenuItemType.zoomWindow,
            ]),
            provided([PlatformProvidedMenuItemType.toggleFullScreen]),
          ],
        ),
        PlatformMenu(
          label: 'Help',
          menus: [
            item(
              'Keyboard Shortcuts',
              () => showShortcuts(context),
              const CharacterActivator('?', meta: true),
            ),
          ],
        ),
      ],
      child: child,
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onSettings = selected == _settingsTab;
    return SafeArea(
      right: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 20),
        child: GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Expanded(
                child: NavigationRail(
                  selectedIndex: onSettings ? null : selected,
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
              IconButton(
                key: const Key('settings'),
                tooltip: 'Settings',
                isSelected: onSettings,
                style: IconButton.styleFrom(
                  backgroundColor: onSettings ? scheme.primaryContainer : null,
                ),
                onPressed: () => onSelect(_settingsTab),
                icon: const Icon(Icons.settings_outlined),
                selectedIcon: const Icon(Icons.settings),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.showLogo, this.onSettings});

  final bool showLogo;

  /// Shown as a gear button when the rail (with its own gear) is hidden.
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final mode = ref.watch(themeModeProvider);
    final (:file, :dirty) = ref.watch(
      projectProvider.select(
        (s) => (file: s.path?.split(RegExp(r'[/\\]')).last, dirty: s.dirty),
      ),
    );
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
            file == null
                ? 'One photo, many pockets  ·  core v${coreVersion()}'
                : '$file${dirty ? '  •' : ''}',
            key: const Key('project-file'),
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
        if (onSettings != null)
          IconButton(
            key: const Key('settings'),
            tooltip: 'Settings',
            onPressed: onSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
      ],
    );
  }
}
