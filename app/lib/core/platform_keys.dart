import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

/// Keyboard conventions that differ on Apple platforms: Cmd instead of Ctrl,
/// and the Mac "delete" key (Backspace) deleting selections.
abstract final class PlatformKeys {
  static bool get apple =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// Ctrl+[key] elsewhere, Cmd+[key] on macOS.
  static SingleActivator primary(
    LogicalKeyboardKey key, {
    bool shift = false,
  }) => SingleActivator(key, control: !apple, meta: apple, shift: shift);

  /// "Ctrl" or "Cmd", for hints such as "Ctrl/Shift+click".
  static String get primaryName => apple ? 'Cmd' : 'Ctrl';

  /// Shortcut label for tooltips: `Ctrl+Shift+Z` or `⇧⌘Z`.
  static String label(String key, {bool shift = false}) =>
      apple ? '${shift ? '⇧' : ''}⌘$key' : 'Ctrl+${shift ? 'Shift+' : ''}$key';

  /// Keys that delete the selection (the Mac keyboard's delete is Backspace).
  static List<SingleActivator> get delete => [
    const SingleActivator(LogicalKeyboardKey.delete),
    if (apple) const SingleActivator(LogicalKeyboardKey.backspace),
  ];

  /// Go to the parent folder: Cmd+↑ like Finder, Alt+↑ like Files/Explorer.
  static SingleActivator get up =>
      SingleActivator(LogicalKeyboardKey.arrowUp, meta: apple, alt: !apple);

  /// Whether the focused widget is a text field, which owns its own undo.
  static bool get editingText =>
      primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() !=
      null;
}
