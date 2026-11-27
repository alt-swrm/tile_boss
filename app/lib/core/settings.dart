import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'debug.dart';

/// App data directory (settings, saved templates); overridable in tests.
final appDataDirProvider = FutureProvider<Directory>(
  (ref) async => debugAppDataDir ?? await getApplicationSupportDirectory(),
);

/// Small JSON key/value store in `settings.json`.
class SettingsStore {
  SettingsStore(this.ref);

  final Ref ref;

  Future<File> _file() async =>
      File('${(await ref.read(appDataDirProvider.future)).path}/settings.json');

  Future<Map<String, dynamic>> read() async {
    try {
      final f = await _file();
      if (!f.existsSync()) return {};
      return (jsonDecode(await f.readAsString()) as Map)
          .cast<String, dynamic>();
    } catch (_) {
      return {}; // unreadable settings are not worth failing for
    }
  }

  /// Writes run one after another so concurrent changes of different keys
  /// cannot overwrite each other (each write is read-modify-write).
  Future<void> _queue = Future.value();

  Future<void> write(String key, Object? value) =>
      _queue = _queue.then((_) async {
        final data = await read();
        data[key] = value;
        final f = await _file();
        await f.parent.create(recursive: true);
        await f.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
      });
}

final settingsStoreProvider = Provider<SettingsStore>(SettingsStore.new);

/// A setting that starts at a default, loads its saved value once, and saves
/// on change. A change made before loading finishes wins over the saved value.
abstract class PersistedNotifier<T> extends Notifier<T> {
  String get key;
  T get fallback;
  T decode(Object? json);
  Object? encode(T value);

  bool _changed = false;
  final _loaded = Completer<void>();

  /// Completes once the saved value has been applied (or found missing).
  /// Await it before reading [state] for something that must reflect what
  /// was saved in an earlier run, e.g. the folder a dialog opens in.
  Future<void> get loaded => _loaded.future;

  @override
  T build() {
    ref.read(settingsStoreProvider).read().then((data) {
      try {
        if (_changed || !data.containsKey(key) || !ref.mounted) return;
        state = decode(data[key]);
      } catch (_) {
      } finally {
        if (!_loaded.isCompleted) _loaded.complete();
      }
    });
    return fallback;
  }

  void set(T value) {
    _changed = true;
    state = value;
    ref.read(settingsStoreProvider).write(key, encode(value));
  }
}

class ThemeModeNotifier extends PersistedNotifier<ThemeMode> {
  @override
  String get key => 'themeMode';
  @override
  ThemeMode get fallback => ThemeMode.system;
  @override
  ThemeMode decode(Object? json) => ThemeMode.values.byName(json as String);
  @override
  Object? encode(ThemeMode value) => value.name;

  /// System → light → dark → system.
  void cycle() =>
      set(ThemeMode.values[(state.index + 1) % ThemeMode.values.length]);
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Whether the background gradient drifts (it stays still when off, and
/// always when the system asks for reduced motion).
class AnimateBackgroundNotifier extends PersistedNotifier<bool> {
  @override
  String get key => 'animateBackground';
  @override
  bool get fallback => true;
  @override
  bool decode(Object? json) => json as bool;
  @override
  Object? encode(bool value) => value;
}

final animateBackgroundProvider =
    NotifierProvider<AnimateBackgroundNotifier, bool>(
      AnimateBackgroundNotifier.new,
    );

/// Whether glass cards blur what is behind them.
class GlassBlurNotifier extends PersistedNotifier<bool> {
  @override
  String get key => 'glassBlur';
  @override
  bool get fallback => true;
  @override
  bool decode(Object? json) => json as bool;
  @override
  Object? encode(bool value) => value;
}

final glassBlurProvider = NotifierProvider<GlassBlurNotifier, bool>(
  GlassBlurNotifier.new,
);

enum ThumbSize {
  small(120),
  medium(170),
  large(240);

  const ThumbSize(this.extent);

  /// Grid tile width in logical pixels.
  final double extent;
}

/// How photos are picked.
class PickerSettings {
  const PickerSettings({
    this.builtIn = true,
    this.thumbSize = ThumbSize.medium,
    this.showHidden = false,
  });

  /// Built-in browser with previews instead of the system file dialog.
  final bool builtIn;
  final ThumbSize thumbSize;
  final bool showHidden;

  PickerSettings copyWith({
    bool? builtIn,
    ThumbSize? thumbSize,
    bool? showHidden,
  }) => PickerSettings(
    builtIn: builtIn ?? this.builtIn,
    thumbSize: thumbSize ?? this.thumbSize,
    showHidden: showHidden ?? this.showHidden,
  );
}

class PickerSettingsNotifier extends PersistedNotifier<PickerSettings> {
  @override
  String get key => 'picker';
  @override
  PickerSettings get fallback => const PickerSettings();
  @override
  PickerSettings decode(Object? json) {
    final m = (json as Map).cast<String, dynamic>();
    return PickerSettings(
      builtIn: m['builtIn'] as bool? ?? true,
      thumbSize:
          ThumbSize.values.asNameMap()[m['thumbSize']] ?? ThumbSize.medium,
      showHidden: m['showHidden'] as bool? ?? false,
    );
  }

  @override
  Object? encode(PickerSettings s) => {
    'builtIn': s.builtIn,
    'thumbSize': s.thumbSize.name,
    'showHidden': s.showHidden,
  };
}

final pickerSettingsProvider =
    NotifierProvider<PickerSettingsNotifier, PickerSettings>(
      PickerSettingsNotifier.new,
    );
