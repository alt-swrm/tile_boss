import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/album.dart';
import 'package:tile_boss/core/debug.dart';
import 'package:tile_boss/core/project.dart';
import 'package:tile_boss/core/settings.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  testWidgets('the last used template is selected on the next launch', (
    tester,
  ) async {
    debugRestoreLastTemplate = true;
    addTearDown(() => debugRestoreLastTemplate = false);
    final store = (await tester.runAsync(
      () => createTempDir('tile_boss_last_template'),
    ))!;
    ProviderContainer launch() {
      final c = ProviderContainer(
        overrides: [appDataDirProvider.overrideWith((ref) async => store)],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<void> show(ProviderContainer c) async {
      // Close the previous app first: macOS allows one PlatformMenuBar at a
      // time, and a replaced one only lets go at the end of the frame.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          key: UniqueKey(),
          container: c,
          child: const TileBossApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    final presets = albumPresets();
    // First run: nothing saved yet, the default preset.
    final a = launch();
    await show(a);
    expect(a.read(templateProvider).name, presets.first.name);

    // Pick another preset and edit it (unsaved): that is what comes back.
    final picked = presets[1].copyWith(name: 'Her album', spineGapMm: 21);
    a.read(projectProvider.notifier).setTemplate(picked);
    final file = File('${store.path}/settings.json');
    await pumpUntilTrue(
      tester,
      () => file.existsSync() && file.readAsStringSync().contains('Her album'),
    );

    final b = launch();
    await show(b);
    await pumpUntilTrue(
      tester,
      () => b.read(templateProvider).name == 'Her album',
    );
    expect(b.read(templateProvider).spineGapMm, 21);
    expect(
      b.read(templateProvider).left.columns.length,
      presets[1].left.columns.length,
    );
    // Restoring is not an edit: nothing to undo.
    expect(b.read(projectProvider).canUndo, isFalse);

    // A project loaded before the saved template was read keeps its own.
    final c = launch();
    final own = Project(
      template: presets.last.copyWith(name: 'Loaded'),
      spreads: const [SpreadPlan(groups: [])],
    );
    c.read(projectProvider.notifier).load(own);
    await show(c);
    await tester.runAsync(() => c.read(settingsStoreProvider).read());
    await tester.pumpAndSettle();
    expect(c.read(templateProvider).name, 'Loaded');
  });
}
