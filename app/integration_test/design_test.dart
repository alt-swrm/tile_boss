import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/debug.dart';
import 'package:tile_boss/core/state.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  testWidgets('theme toggle cycles and persists; screenshots of every tab', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1400, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    const root = Key('root');
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: UncontrolledProviderScope(
          container: container,
          child: const TileBossApp(),
        ),
      ),
    );
    final photo = (await tester.runAsync(() => writeTestPng(3000, 2000)))!;
    await tester.runAsync(
      () => container.read(photoLibraryProvider.notifier).open(photo),
    );
    final ids = [
      for (final s in container.read(resolvedSpreadProvider).spread!.slots)
        s.id,
    ];
    container.read(projectProvider.notifier).assignPhoto(0, ids.toSet(), photo);
    await tester.pumpAndSettle();

    expect(container.read(themeModeProvider), ThemeMode.system);
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await tester.tap(find.byKey(const Key('theme-toggle')));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), mode);
      for (final tab in ['Photos', 'Album', 'Spreads']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        await maybeScreenshot(
          tester,
          root,
          '${mode.name}_${tab.toLowerCase()}',
        );
      }
    }

    // Saved to settings.json in the (test) app data dir; a fresh app loads it.
    final file = File('${debugAppDataDir!.path}/settings.json');
    await pumpUntilTrue(
      tester,
      () => file.existsSync() && file.readAsStringSync().contains('"dark"'),
    );
    final fresh = ProviderContainer();
    addTearDown(fresh.dispose);
    fresh.read(themeModeProvider);
    await pumpUntilTrue(
      tester,
      () => fresh.read(themeModeProvider) == ThemeMode.dark,
    );

    // Back to system for the other tests.
    await tester.tap(find.byKey(const Key('theme-toggle')));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.system);
  });

  testWidgets('export settings are remembered', (tester) async {
    final a = ProviderContainer();
    addTearDown(a.dispose);
    a
        .read(exportSettingsProvider.notifier)
        .set(
          a
              .read(exportSettingsProvider)
              .copyWith(outDir: '/tmp/prints', dpi: 400),
        );
    final file = File('${debugAppDataDir!.path}/settings.json');
    await pumpUntilTrue(
      tester,
      () =>
          file.existsSync() && file.readAsStringSync().contains('/tmp/prints'),
    );
    // The theme setting written earlier survives (writes are serialised).
    expect(file.readAsStringSync(), contains('themeMode'));
    final b = ProviderContainer();
    addTearDown(b.dispose);
    b.read(exportSettingsProvider);
    await pumpUntilTrue(
      tester,
      () => b.read(exportSettingsProvider).outDir == '/tmp/prints',
    );
    expect(b.read(exportSettingsProvider).dpi, 400);
  });
}
