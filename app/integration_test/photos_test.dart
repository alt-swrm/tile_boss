import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/state.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  Future<(ProviderContainer, List<String>)> setUp(
    WidgetTester tester,
    Size size,
    int count,
  ) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('root'),
        child: UncontrolledProviderScope(
          container: container,
          child: const TileBossApp(),
        ),
      ),
    );
    final dir = (await tester.runAsync(() => createTempDir('tile_boss_lib')))!;
    final paths = <String>[];
    await tester.runAsync(() async {
      for (var i = 0; i < count; i++) {
        paths.add(
          await writeTestPng(
            300,
            200,
            path: '${dir.path}/p${i.toString().padLeft(2, '0')}.png',
          ),
        );
      }
      for (final p in paths) {
        await container.read(photoLibraryProvider.notifier).open(p);
      }
    });
    await tester.pumpAndSettle();
    return (container, paths);
  }

  Finder tileOf(String path) => find.byKey(ValueKey('library:$path'));

  Future<void> wheel(WidgetTester tester, Offset at, double dy) async {
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(at));
    await tester.sendEventToBinding(mouse.scroll(Offset(0, dy)));
    await tester.pumpAndSettle();
  }

  testWidgets('side library grid scrolls with the mouse wheel', (tester) async {
    final (_, paths) = await setUp(tester, const Size(1500, 900), 30);
    expect(find.text('Library · 30'), findsOneWidget);
    expect(tileOf(paths.last), findsNothing); // beyond the visible rows
    await wheel(
      tester,
      tester.getCenter(find.byKey(const Key('photo-library'))),
      5000,
    );
    expect(tileOf(paths.last), findsOneWidget);
    await maybeScreenshot(tester, const Key('root'), 'library_grid');
  });

  testWidgets('narrow strip scrolls sideways with the mouse wheel', (
    tester,
  ) async {
    final (_, paths) = await setUp(tester, const Size(800, 900), 14);
    expect(tileOf(paths.last), findsNothing);
    await wheel(
      tester,
      tester.getCenter(find.byKey(const Key('photo-library'))),
      5000,
    );
    expect(tileOf(paths.last), findsOneWidget);
  });

  testWidgets('remove photos: unused, used (confirm + undo), Delete key', (
    tester,
  ) async {
    final (container, paths) = await setUp(tester, const Size(1500, 900), 3);
    final lib = container.read(photoLibraryProvider.notifier);
    final project = container.read(projectProvider.notifier);
    String name(String p) => p.split('/').last;

    // Unused: removed right away, selection moves on.
    container.read(photoLibraryProvider.notifier).select(paths[0]);
    await tester.pump();
    await tester.tap(find.byKey(Key('remove-photo:${name(paths[0])}')));
    await tester.pumpAndSettle();
    expect(container.read(photoLibraryProvider).photos.keys, [
      paths[1],
      paths[2],
    ]);
    expect(container.read(photoLibraryProvider).selected, paths[1]);

    // Used on spread 1: asks, then empties those pockets too.
    final ids = {
      for (final s in container.read(resolvedSpreadProvider).spread!.slots)
        s.id,
    };
    project.assignPhoto(0, ids, paths[1]);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('remove-photo:${name(paths[1])}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('remove-photo-dialog')), findsOneWidget);
    expect(find.textContaining('spread 1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-remove-photo')));
    await tester.pumpAndSettle();
    expect(
      container.read(photoLibraryProvider).photos.containsKey(paths[1]),
      isFalse,
    );
    expect(project.project.spreads[0].groups, isEmpty);

    // Undo puts the pockets back and the photo is reopened automatically.
    project.undo();
    await pumpUntilTrue(
      tester,
      () => container.read(photoLibraryProvider).photos.containsKey(paths[1]),
    );
    expect(project.project.spreads[0].groups.single.imagePath, paths[1]);

    // Delete key removes the selected (unused) photo.
    lib.select(paths[2]);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(
      container.read(photoLibraryProvider).photos.containsKey(paths[2]),
      isFalse,
    );
  });
}
