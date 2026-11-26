import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/album.dart';
import 'package:tile_boss/core/state.dart';
import 'package:tile_boss/core/template_edit.dart';
import 'package:tile_boss/core/template_library.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  test('Dart pocket ids and mirroring match the Rust resolver', () {
    for (final preset in albumPresets()) {
      for (final mode in RightPageMode.values) {
        var t = TemplateEdit.setRightMode(preset, mode);
        if (mode == RightPageMode.custom) {
          t = TemplateEdit.withPage(
            t,
            EditPage.right,
            TemplateEdit.addColumn(t.rightCustom!),
          );
        }
        final rust = [for (final s in resolveTemplate(template: t).slots) s.id];
        expect(TemplateEdit.slotIds(t), rust, reason: '${preset.name} / $mode');
      }
    }
    // Custom right page initialised from the mirror resolves identically.
    final ref = albumPresets().first;
    final mirrored = resolveTemplate(template: ref);
    final custom = resolveTemplate(
      template: TemplateEdit.setRightMode(ref, RightPageMode.custom),
    );
    for (final s in mirrored.slots) {
      final c = custom.slots.firstWhere((x) => x.id == s.id);
      expect(
        (c.window.x, c.window.y, c.window.width),
        (s.window.x, s.window.y, s.window.width),
      );
    }
  });

  testWidgets('album editor: structure, pocket, nudge, library', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = (await tester.runAsync(
      () => createTempDir('tile_boss_templates'),
    ))!;
    final container = ProviderContainer(
      overrides: [appDataDirProvider.overrideWith((ref) async => store)],
    );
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
    AlbumTemplate template() => container.read(templateProvider);
    ResolvedSpread resolved() => resolveTemplate(template: template());
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Album'));
    await tester.pumpAndSettle();
    expect(find.textContaining('10 pockets'), findsOneWidget);

    // Add a third column (copy of the 3-landscape column), mirrored on the right.
    await tap(find.byKey(const Key('add-column')));
    expect(template().left.columns, hasLength(3));
    expect(find.textContaining('16 pockets'), findsOneWidget);

    // Edit its first pocket: portrait.
    await tap(find.byKey(const Key('pocket-chip-L-c3-r1')));
    expect(find.byKey(const Key('pocket-card')), findsOneWidget);
    await tap(
      find.descendant(
        of: find.byKey(const Key('pocket-orientation')),
        matching: find.text('Portrait'),
      ),
    );
    expect(
      TemplateEdit.specAt(template(), 'L-c3-r1')!.orientation,
      PrintOrientation.portrait,
    );
    // The mirrored pocket on the right follows.
    expect(
      TemplateEdit.specAt(template(), 'R-c1-r1')!.orientation,
      PrintOrientation.portrait,
    );

    // Nudge right twice: window moves 1 mm (nudges coalesce into one undo step).
    final x0 = resolved().slots.firstWhere((s) => s.id == 'L-c3-r1').window.x;
    await tap(find.byKey(const Key('nudge-right')));
    await tap(find.byKey(const Key('nudge-right')));
    expect(TemplateEdit.nudgeOf(template(), 'L-c3-r1')!.dxMm, 1.0);
    expect(
      resolved().slots.firstWhere((s) => s.id == 'L-c3-r1').window.x,
      closeTo(x0 + 1.0, 1e-9),
    );
    // The two clicks merge into one undo step only if they came within the
    // coalescing window (wall clock), so a slow run may leave the first one.
    container.read(projectProvider.notifier).undo();
    await tester.pumpAndSettle();
    expect(
      TemplateEdit.nudgeOf(template(), 'L-c3-r1')?.dxMm ?? 0,
      lessThan(1.0),
    );
    // Deterministic check: edits with the same key in quick succession are
    // one undo step.
    final project = container.read(projectProvider.notifier);
    final beforeBurst = template();
    for (final dx in [0.5, 1.0, 1.5]) {
      project.setTemplate(
        TemplateEdit.setNudge(template(), 'L-c3-r1', dx, 0),
        coalesce: 'nudge-L-c3-r1',
      );
    }
    expect(TemplateEdit.nudgeOf(template(), 'L-c3-r1')!.dxMm, 1.5);
    project.undo();
    expect(
      TemplateEdit.nudgeOf(template(), 'L-c3-r1'),
      TemplateEdit.nudgeOf(beforeBurst, 'L-c3-r1'),
    );
    await tester.pumpAndSettle();

    // Per-side hidden edge fields.
    await tap(find.byKey(const Key('uniform-inset')));
    expect(find.text('Top'), findsWidgets);
    await maybeScreenshot(tester, root, 'album_editor');

    // Save to the library under a new name; a fresh app sees it.
    await tester.enterText(find.byKey(const Key('template-name')), 'My album');
    await tap(find.byKey(const Key('save-template')));
    await pumpUntil(tester, find.textContaining('Saved'));
    expect(template().name, 'My album');
    expect(
      File('${store.path}/templates.json').readAsStringSync(),
      contains('My album'),
    );
    final fresh = ProviderContainer(
      overrides: [appDataDirProvider.overrideWith((ref) async => store)],
    );
    addTearDown(fresh.dispose);
    final saved = (await tester.runAsync(
      () => fresh.read(templateLibraryProvider.future),
    ))!;
    expect(saved.single.left.columns, hasLength(3));

    // Custom right page: edits only the right page.
    await tap(find.text('Custom'));
    expect(template().rightCustom, isNotNull);
    await tap(find.text('Edit right'));
    final before = template().rightCustom!.columns[0].slots.length;
    await tap(find.byKey(const Key('add-pocket-0')));
    expect(template().rightCustom!.columns[0].slots, hasLength(before + 1));
    expect(template().left.columns[0].slots, hasLength(2));

    // An impossible hidden edge shows the resolver's error instead of a spread.
    final t = template();
    container
        .read(projectProvider.notifier)
        .setTemplate(
          t.copyWith(left: t.left.copyWith(pocketInset: InsetsX.all(80))),
        );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('template-error')), findsOneWidget);
  });
}
