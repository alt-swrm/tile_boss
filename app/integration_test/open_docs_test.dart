import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/album.dart';
import 'package:tile_boss/core/state.dart';
import 'package:tile_boss/features/home/open_docs.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  Future<ProviderContainer> launch(
    WidgetTester tester,
    List<String> args,
  ) async {
    final c = ProviderContainer(
      overrides: [launchArgsProvider.overrideWithValue(args)],
    );
    addTearDown(c.dispose);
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
    return c;
  }

  testWidgets('a .tblayout from the command line becomes the album', (
    tester,
  ) async {
    final dir = (await tester.runAsync(() => createTempDir('tb_open_docs')))!;
    final layout = albumPresets()[1].copyWith(name: 'From Files');
    final path = '${dir.path}/mine.tblayout';
    File(path).writeAsStringSync(templateToJson(template: layout));

    final c = await launch(tester, ['--verbose', path]);
    await pumpUntilTrue(
      tester,
      () => c.read(templateProvider).name == 'From Files',
    );
  });

  testWidgets('a .tbalbum (or an old .json album) opens as the project', (
    tester,
  ) async {
    final dir = (await tester.runAsync(() => createTempDir('tb_open_docs')))!;
    final project = Project(
      template: albumPresets()[1].copyWith(name: 'Trip'),
      spreads: const [
        SpreadPlan(groups: []),
        SpreadPlan(groups: []),
      ],
    );
    for (final name in ['trip.tbalbum', 'trip.json']) {
      final path = '${dir.path}/$name';
      File(path).writeAsStringSync(projectToJson(project: project));
      final c = await launch(tester, [path]);
      await pumpUntilTrue(
        tester,
        () => c.read(projectProvider).project.spreads.length == 2,
      );
      expect(c.read(templateProvider).name, 'Trip');
    }
  });
}
