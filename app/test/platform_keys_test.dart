import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tile_boss/core/platform_keys.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('Linux uses Ctrl, Delete and Alt+Up', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final undo = PlatformKeys.primary(LogicalKeyboardKey.keyZ);
    expect((undo.control, undo.meta), (true, false));
    expect(PlatformKeys.label('Z', shift: true), 'Ctrl+Shift+Z');
    expect(PlatformKeys.delete.map((a) => a.trigger), [
      LogicalKeyboardKey.delete,
    ]);
    expect((PlatformKeys.up.alt, PlatformKeys.up.meta), (true, false));
  });

  test('macOS uses Cmd, Backspace deletes, Cmd+Up', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final undo = PlatformKeys.primary(LogicalKeyboardKey.keyZ, shift: true);
    expect((undo.control, undo.meta, undo.shift), (false, true, true));
    expect(PlatformKeys.label('Z', shift: true), '⇧⌘Z');
    expect(PlatformKeys.primaryName, 'Cmd');
    expect(PlatformKeys.delete.map((a) => a.trigger), [
      LogicalKeyboardKey.delete,
      LogicalKeyboardKey.backspace,
    ]);
    expect((PlatformKeys.up.alt, PlatformKeys.up.meta), (false, true));
  });
}
