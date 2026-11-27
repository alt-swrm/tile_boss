import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'album.dart';
import 'debug.dart';
import 'project.dart';
import 'settings.dart';

/// Remembers the album template in use (with unsaved edits) in settings.json
/// and selects it again on the next launch, unless a project was loaded or
/// something was edited before the saved value was read. Watched by the app.
final lastTemplateProvider = Provider<void>((ref) {
  const key = 'lastTemplate';
  final store = ref.read(settingsStoreProvider);
  if (debugRestoreLastTemplate) {
    store.read().then((data) {
      final json = data[key];
      if (json is! String || !ref.mounted) return;
      try {
        ref
            .read(projectProvider.notifier)
            .restoreTemplate(templateFromJson(json: json));
      } catch (_) {} // unreadable (older format): keep the default
    });
  }

  // Debounced: a drag changes the template many times a second.
  Timer? pending;
  ref.listen(templateProvider, (_, t) {
    pending?.cancel();
    pending = Timer(const Duration(milliseconds: 300), () {
      try {
        store.write(key, templateToJson(template: t));
      } catch (_) {}
    });
  });
  ref.onDispose(() => pending?.cancel());
});
