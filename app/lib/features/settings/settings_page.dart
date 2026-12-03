import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/file_dialogs.dart';
import '../../core/state.dart';
import '../../core/widgets/glass_card.dart';
import '../../src/rust/api/app.dart';
import '../../src/rust/api/export.dart';

/// App preferences: appearance, photo picker, storage.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final picker = ref.watch(pickerSettingsProvider);
    final setPicker = ref.read(pickerSettingsProvider.notifier).set;
    final dataDir = ref.watch(appDataDirProvider).value?.path;
    final export = ref.watch(exportSettingsProvider);
    final setExport = ref.read(exportSettingsProvider.notifier).set;
    final maxAtOnce = maxPhotosAtOnce();

    Widget row(String title, String subtitle, Widget control) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.bodyLarge),
                Text(subtitle, style: text.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 16),
          control,
        ],
      ),
    );

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          key: const Key('settings-page'),
          children: [
            Text('Settings', style: text.headlineSmall),
            const SizedBox(height: 16),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Appearance', style: text.titleMedium),
                  row(
                    'Theme',
                    'Follow the system or force light / dark',
                    SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text('System'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text('Light'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text('Dark'),
                        ),
                      ],
                      selected: {ref.watch(themeModeProvider)},
                      onSelectionChanged: (s) =>
                          ref.read(themeModeProvider.notifier).set(s.first),
                    ),
                  ),
                  row(
                    'Animated background',
                    'Slowly drifting colours behind the app (always still '
                        'when the system asks for reduced motion)',
                    Switch(
                      key: const Key('animate-background'),
                      value: ref.watch(animateBackgroundProvider),
                      onChanged: ref
                          .read(animateBackgroundProvider.notifier)
                          .set,
                    ),
                  ),
                  row(
                    'Glass blur',
                    'Frosted blur behind panels (off uses less graphics '
                        'memory, especially on large screens)',
                    Switch(
                      key: const Key('glass-blur'),
                      value: ref.watch(glassBlurProvider),
                      onChanged: ref.read(glassBlurProvider.notifier).set,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Photo picker', style: text.titleMedium),
                  row(
                    'Picker',
                    FileDialogs.builtInAvailable
                        ? 'Built-in browser shows thumbnails and a large preview'
                        : 'This platform uses the system photo picker',
                    SegmentedButton<bool>(
                      key: const Key('picker-mode'),
                      segments: const [
                        ButtonSegment(
                          value: true,
                          label: Text('Built-in'),
                          icon: Icon(Icons.grid_view),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text('System dialog'),
                          icon: Icon(Icons.folder_open),
                        ),
                      ],
                      selected: {picker.builtIn},
                      onSelectionChanged: FileDialogs.builtInAvailable
                          ? (s) => setPicker(picker.copyWith(builtIn: s.first))
                          : null,
                    ),
                  ),
                  row(
                    'Thumbnail size',
                    'Size of photos in the browser grid',
                    SegmentedButton<ThumbSize>(
                      key: const Key('thumb-size'),
                      segments: const [
                        ButtonSegment(value: ThumbSize.small, label: Text('S')),
                        ButtonSegment(
                          value: ThumbSize.medium,
                          label: Text('M'),
                        ),
                        ButtonSegment(value: ThumbSize.large, label: Text('L')),
                      ],
                      selected: {picker.thumbSize},
                      onSelectionChanged: picker.builtIn
                          ? (s) =>
                                setPicker(picker.copyWith(thumbSize: s.first))
                          : null,
                    ),
                  ),
                  row(
                    'Show hidden files',
                    'Folders and files whose names start with a dot',
                    Switch(
                      key: const Key('show-hidden'),
                      value: picker.showHidden,
                      onChanged: picker.builtIn
                          ? (v) => setPicker(picker.copyWith(showHidden: v))
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Performance', style: text.titleMedium),
                  row(
                    'Photos at once when exporting',
                    'More is faster but needs memory for each photo at full '
                        'size: about 150 MB for 50 MP',
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Fewer',
                          onPressed: export.photosAtOnce > 1
                              ? () => setExport(
                                  export.copyWith(
                                    photosAtOnce: export.photosAtOnce - 1,
                                  ),
                                )
                              : null,
                          icon: const Icon(Icons.remove),
                        ),
                        SizedBox(
                          width: 32,
                          child: Text(
                            '${export.photosAtOnce}',
                            key: const Key('photos-at-once'),
                            textAlign: TextAlign.center,
                            style: text.titleMedium,
                          ),
                        ),
                        IconButton(
                          key: const Key('photos-at-once-more'),
                          tooltip: 'More',
                          onPressed: export.photosAtOnce < maxAtOnce
                              ? () => setExport(
                                  export.copyWith(
                                    photosAtOnce: export.photosAtOnce + 1,
                                  ),
                                )
                              : null,
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('About', style: text.titleMedium),
                  const SizedBox(height: 8),
                  SelectableText(
                    'Settings and saved templates: ${dataDir ?? '…'}',
                    style: text.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tile Boss core v${coreVersion()}  ·  Font: Onest (SIL Open Font License 1.1)',
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
