import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/app.dart';
import 'package:tile_boss/core/debug.dart';
import 'package:tile_boss/core/file_dialogs.dart';
import 'package:tile_boss/core/state.dart';

import 'support.dart';

void main() {
  setUpIntegration();

  Future<ProviderContainer> pumpApp(WidgetTester tester, Key root) async {
    await tester.binding.setSurfaceSize(const Size(1500, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: UncontrolledProviderScope(
          container: container,
          child: const TileBossApp(),
        ),
      ),
    );
    return container;
  }

  testWidgets(
    'built-in browser: folders, thumbnails, preview, multi-select, open',
    (tester) async {
      const root = Key('root');
      final container = await pumpApp(tester, root);
      final dir = (await tester.runAsync(
        () => createTempDir('tile_boss_browse'),
      ))!;
      final trip = Directory('${dir.path}/trip')..createSync();
      await tester.runAsync(() async {
        await writeTestPng(1500, 1000, path: '${dir.path}/c.png');
        await writeTestPng(600, 400, path: '${trip.path}/a.png');
        await writeTestPng(600, 400, path: '${trip.path}/b.png');
        File('${trip.path}/notes.txt').writeAsStringSync('not a photo');
      });
      container
          .read(pickerSettingsProvider.notifier)
          .set(const PickerSettings());
      container
          .read(lastDirsProvider.notifier)
          .remember(DialogKind.photos, dir.path, isDirectory: true);

      // Add photos opens the built-in browser in the remembered folder.
      await tester.tap(find.byKey(const Key('open-photo')));
      await pumpUntil(tester, find.byKey(const Key('photo-browser')));
      await pumpUntil(tester, find.byKey(const Key('thumb:c.png')));
      expect(find.byKey(const Key('folder:trip')), findsOneWidget);

      await tester.tap(find.byKey(const Key('folder:trip')));
      await pumpUntil(tester, find.byKey(const Key('thumb:b.png')));
      expect(find.text('notes.txt'), findsNothing);

      // Click focuses + previews; Ctrl+click adds.
      await tester.tap(find.byKey(const Key('thumb:a.png')));
      await pumpUntil(tester, find.byKey(const Key('browser-dims')));
      expect(find.textContaining('600 × 400'), findsOneWidget);
      await pumpUntil(tester, find.byKey(const Key('browser-big-preview')));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.tap(find.byKey(const Key('thumb:b.png')));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(find.text('2 selected'), findsOneWidget);
      await maybeScreenshot(tester, root, 'photo_browser');

      await tester.tap(find.byKey(const Key('browser-open')));
      await pumpUntilTrue(
        tester,
        () => container.read(photoLibraryProvider).photos.length == 2,
      );
      await tester.pumpAndSettle(); // dialog close animation
      expect(find.byKey(const Key('photo-browser')), findsNothing);
      expect(
        container
            .read(photoLibraryProvider)
            .photos
            .keys
            .map((p) => p.split('/').last)
            .toSet(),
        {'a.png', 'b.png'},
      );
      expect(
        container.read(lastDirsProvider.notifier).of(DialogKind.photos),
        trip.path,
      );

      // Reopens in trip/; double-click opens a single photo.
      await tester.tap(find.byKey(const Key('open-photo')));
      await pumpUntil(tester, find.byKey(const Key('thumb:a.png')));
      await tester.tap(find.byKey(const Key('thumb:a.png')));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.byKey(const Key('thumb:a.png')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('photo-browser')), findsNothing);

      // Up goes to the parent folder; Cancel returns nothing.
      await tester.tap(find.byKey(const Key('open-photo')));
      await pumpUntil(tester, find.byKey(const Key('photo-browser')));
      await pumpUntil(tester, find.byKey(const Key('thumb:a.png')));
      await tester.tap(find.byKey(const Key('browser-up')));
      await pumpUntil(tester, find.byKey(const Key('folder:trip')));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(container.read(photoLibraryProvider).photos, hasLength(2));
    },
  );

  testWidgets('settings page: picker options persist', (tester) async {
    const root = Key('root');
    final container = await pumpApp(tester, root);
    await tester.tap(find.byKey(const Key('settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-page')), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('thumb-size')),
        matching: find.text('L'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('System dialog'));
    await tester.pumpAndSettle();
    expect(container.read(pickerSettingsProvider).builtIn, isFalse);
    expect(container.read(pickerSettingsProvider).thumbSize, ThumbSize.large);
    await maybeScreenshot(tester, root, 'settings');

    final file = File('${debugAppDataDir!.path}/settings.json');
    await pumpUntilTrue(
      tester,
      () => file.readAsStringSync().contains('"builtIn": false'),
    );
    expect(file.readAsStringSync(), contains('"thumbSize": "large"'));

    // Back to defaults for other tests sharing the app data dir.
    container.read(pickerSettingsProvider.notifier).set(const PickerSettings());
    await pumpUntilTrue(
      tester,
      () => file.readAsStringSync().contains('"builtIn": true'),
    );
  });

  testWidgets('undecodable photo shows an error whose report can be copied', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    const root = Key('root');
    final container = await pumpApp(tester, root);
    final dir = (await tester.runAsync(
      () => createTempDir('tile_boss_broken'),
    ))!;
    File('${dir.path}/broken.jpg').writeAsStringSync('this is not a jpeg');
    // A video saved with a photo name, as phone backup apps do.
    File('${dir.path}/clip.jpg').writeAsBytesSync([
      0,
      0,
      0,
      0x18,
      ...'ftypmp42'.codeUnits,
      0,
      0,
      0,
      0,
      ...'isommp42moov'.codeUnits,
    ]);
    container.read(pickerSettingsProvider.notifier).set(const PickerSettings());
    container
        .read(lastDirsProvider.notifier)
        .remember(DialogKind.photos, dir.path, isDirectory: true);

    await tester.tap(find.byKey(const Key('open-photo')));
    await pumpUntil(tester, find.byTooltip('Cannot decode: click for details'));
    await tester.tap(find.byKey(const Key('thumb-pending:broken.jpg')));
    await pumpUntil(tester, find.byKey(const Key('copy-error')));
    await maybeScreenshot(tester, root, 'browser_error');

    await tester.tap(find.byKey(const Key('copy-error')).first);
    await tester.pump();
    expect(copied, contains('broken.jpg'));
    expect(copied, contains('Tile Boss (core v'));

    // The video is hidden by default, can be shown, and is explained.
    expect(find.byKey(const Key('other:clip.jpg')), findsNothing);
    expect(find.text('1 non-photo file hidden · Show'), findsOneWidget);
    await tester.tap(find.byKey(const Key('toggle-others')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('other:clip.jpg')));
    await tester.pump();
    expect(find.byKey(const Key('not-a-photo')), findsOneWidget);
    expect(find.textContaining('This file is a video'), findsOneWidget);
    await maybeScreenshot(tester, root, 'browser_video');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
  testWidgets('HEIC photo: thumbnail, size and open', (tester) async {
    const root = Key('root');
    final container = await pumpApp(tester, root);
    final dir = (await tester.runAsync(
      () => createTempDir('tile_boss_heic'),
    ))!;
    // 192×128, left half red, right half blue (written by heifer's encoder).
    File(
      'integration_test/fixtures/two_tone.heic',
    ).copySync('${dir.path}/IMG_0001.HEIC');
    container.read(pickerSettingsProvider.notifier).set(const PickerSettings());
    container
        .read(lastDirsProvider.notifier)
        .remember(DialogKind.photos, dir.path, isDirectory: true);

    await tester.tap(find.byKey(const Key('open-photo')));
    await pumpUntil(tester, find.byKey(const Key('thumb:IMG_0001.HEIC')));
    await tester.tap(find.byKey(const Key('thumb:IMG_0001.HEIC')));
    await pumpUntil(tester, find.byKey(const Key('browser-dims')));
    expect(find.textContaining('192 × 128'), findsOneWidget);
    await pumpUntil(tester, find.byKey(const Key('browser-big-preview')));
    await maybeScreenshot(tester, root, 'browser_heic');

    await tester.tap(find.byKey(const Key('browser-open')));
    await pumpUntilTrue(
      tester,
      () => container.read(photoLibraryProvider).photos.length == 1,
    );
    await tester.pumpAndSettle();
    final photo = container.read(photoLibraryProvider).photos.values.single;
    expect(photo.name, 'IMG_0001.HEIC');
    expect((photo.preview.width, photo.preview.height), (192, 128));
    expect(container.read(photoLibraryProvider).error, isNull);
  });
}
