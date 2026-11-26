import 'dart:convert';
import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:tile_boss/core/debug.dart';
import 'package:tile_boss/core/file_dialogs.dart';

/// Records the folder each dialog opened in and answers with [next].
class FakeDialogs extends FileSelectorPlatform with MockPlatformInterfaceMixin {
  final opened = <String?>[];
  String? next;

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    opened.add(initialDirectory);
    return next == null ? [] : [XFile(next!)];
  }

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    opened.add(initialDirectory);
    return next == null ? null : XFile(next!);
  }

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async {
    opened.add(options.initialDirectory);
    return next == null ? null : FileSaveLocation(next!);
  }

  @override
  Future<String?> getDirectoryPath({
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    opened.add(initialDirectory);
    return next;
  }
}

void main() {
  late Directory tmp;
  late FakeDialogs fake;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tile_boss_dialogs');
    debugAppDataDir = Directory('${tmp.path}/appdata');
    fake = FakeDialogs();
    FileSelectorPlatform.instance = fake;
  });

  tearDown(() {
    debugAppDataDir = null;
    tmp.deleteSync(recursive: true);
  });

  Directory dir(String name) =>
      Directory('${tmp.path}/$name')..createSync(recursive: true);

  /// Pump a widget just to get a WidgetRef for [container].
  Future<WidgetRef> refFor(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    late WidgetRef ref;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, r, _) {
            ref = r;
            return const SizedBox();
          },
        ),
      ),
    );
    return ref;
  }

  testWidgets(
    'each dialog kind reopens in its last folder, also after restart',
    (tester) async {
      final photos = dir('photos'),
          projects = dir('projects'),
          out = dir('out');
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ref = await refFor(tester, container);

      await tester.runAsync(() async {
        fake.next = '${photos.path}/a.jpg';
        await FileDialogs.openFiles(ref, DialogKind.photos, const []);
        await FileDialogs.openFile(ref, DialogKind.photos, const []);

        // Other purposes keep their own folder.
        fake.next = '${projects.path}/album.json';
        await FileDialogs.saveLocation(ref, DialogKind.project, const []);
        await FileDialogs.openFile(ref, DialogKind.project, const []);

        // Cancelling remembers nothing.
        fake.next = null;
        await FileDialogs.openFile(ref, DialogKind.template, const []);
        await FileDialogs.openFile(ref, DialogKind.template, const []);

        // Export: the folder already chosen wins; otherwise the remembered one.
        fake.next = out.path;
        await FileDialogs.directory(ref, DialogKind.export, current: '');
        await FileDialogs.directory(
          ref,
          DialogKind.export,
          current: projects.path,
        );
        await FileDialogs.directory(ref, DialogKind.export, current: '');
      });
      expect(fake.opened, [
        null,
        photos.path,
        null,
        projects.path,
        null,
        null,
        null,
        projects.path,
        out.path,
      ]);

      // Persisted: a fresh app starts in the same folders.
      final file = File('${debugAppDataDir!.path}/settings.json');
      await tester.runAsync(() async {
        for (
          var i = 0;
          i < 100 &&
              !(file.existsSync() &&
                  file.readAsStringSync().contains('export'));
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      final saved =
          (jsonDecode(file.readAsStringSync()) as Map)['lastDirs'] as Map;
      expect(saved, {
        'photos': photos.path,
        'project': projects.path,
        'export': out.path,
      });

      final fresh = ProviderContainer();
      addTearDown(fresh.dispose);
      final ref2 = await refFor(tester, fresh);
      await tester.runAsync(() async {
        // First read inside runAsync: the settings load must run on the real
        // event loop, not the test's fake-async zone.
        fresh.read(lastDirsProvider);
        for (var i = 0; i < 100 && fresh.read(lastDirsProvider).isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        fake.next = null;
        await FileDialogs.openFiles(ref2, DialogKind.photos, const []);
      });
      expect(fake.opened.last, photos.path);

      // A folder that no longer exists is not offered.
      photos.deleteSync(recursive: true);
      await tester.runAsync(
        () => FileDialogs.openFiles(ref2, DialogKind.photos, const []),
      );
      expect(fake.opened.last, isNull);
    },
  );
}
