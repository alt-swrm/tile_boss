import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/album.dart';
import 'package:tile_boss/core/state.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  testWidgets('save to the open file, unsaved changes, new project', (
    tester,
  ) async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const TileBossApp()),
    );
    await tester.pumpAndSettle();
    final projects = c.read(projectProvider.notifier);
    ProjectState state() => c.read(projectProvider);

    // An opened file: clean, its name in the header.
    final dir = (await tester.runAsync(() => createTempDir('tb_project')))!;
    final path = '${dir.path}/trip.tbalbum';
    final template = albumPresets().first;
    projects.load(
      Project(
        template: template,
        spreads: const [SpreadPlan(groups: [])],
      ),
      path: path,
    );
    await tester.pumpAndSettle();
    expect(state().dirty, isFalse);
    expect(find.text('trip.tbalbum'), findsOneWidget);

    // An edit makes it dirty; undo makes it clean again.
    projects.addSpread();
    await tester.pumpAndSettle();
    expect(state().dirty, isTrue);
    expect(find.text('trip.tbalbum  •'), findsOneWidget);
    projects.undo();
    expect(state().dirty, isFalse);
    projects.redo();
    expect(state().dirty, isTrue);

    // Save writes the open file without asking.
    await tester.tap(find.text('Spreads').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save project'));
    await pumpUntilTrue(tester, () => !state().dirty);
    final saved = File(path).readAsStringSync();
    expect(projectFromJson(json: saved).spreads, hasLength(2));
    expect(state().path, path);

    // New project with unsaved changes asks first; Cancel keeps everything.
    projects.addSpread();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-project')));
    await tester.pumpAndSettle();
    expect(find.text('Start a new project?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(state().project.spreads, hasLength(3));

    // Discard: one empty spread, same album, no file, no history.
    await tester.tap(find.byKey(const Key('new-project')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('discard-changes')));
    await tester.pumpAndSettle();
    expect(state().project.spreads, hasLength(1));
    expect(state().project.template.name, template.name);
    expect(state().path, isNull);
    expect(state().dirty, isFalse);
    expect(state().canUndo, isFalse);

    // A clean project starts over without asking.
    await tester.tap(find.byKey(const Key('new-project')));
    await tester.pumpAndSettle();
    expect(find.text('Start a new project?'), findsNothing);
  });
}
