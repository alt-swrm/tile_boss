import 'package:flutter/material.dart';

import '../../core/platform_keys.dart';

/// Every keyboard shortcut and mouse gesture, in the platform's notation.
List<(String, String)> shortcutRows() {
  final p = PlatformKeys.apple ? '⌘' : 'Ctrl+';
  final shiftP = PlatformKeys.apple ? '⇧⌘' : 'Ctrl+Shift+';
  final shift = PlatformKeys.apple ? '⇧' : 'Shift+';
  final alt = PlatformKeys.apple ? '⌥' : 'Alt+';
  return [
    ('Open photos', '${p}O'),
    ('New project', '${p}N'),
    ('Open project', '${shiftP}O'),
    ('Save project', '${p}S'),
    ('Save project as', '${shiftP}S'),
    ('Undo', '${p}Z'),
    ('Redo', PlatformKeys.apple ? '⇧⌘Z' : 'Ctrl+Shift+Z / Ctrl+Y'),
    (
      'Remove selected photo / empty selected pockets',
      PlatformKeys.apple ? '⌫' : 'Delete',
    ),
    ('Select several pockets', '${p}click / ${shift}click'),
    ('Select all pockets of the spread', '${p}A'),
    ('Zoom the photo', 'Scroll wheel / pinch'),
    ('Rotate the photo', '${shift}scroll / two-finger rotate'),
    ('Move a freeform pocket without snapping', '${alt}drag'),
    (
      'Photo browser: parent folder',
      PlatformKeys.apple ? '⌘↑ / ⌫' : 'Alt+↑ / Backspace',
    ),
    ('Photo browser: open selected', PlatformKeys.apple ? 'Return' : 'Enter'),
    ('Settings', '$p,'),
    ('Keyboard shortcuts', PlatformKeys.apple ? '⌘?' : 'F1 / Ctrl+?'),
    ('Quit', '${p}Q'),
  ];
}

Future<void> showShortcuts(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      key: const Key('shortcuts-dialog'),
      title: const Text('Keyboard Shortcuts'),
      content: SizedBox(
        width: 480,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final (what, keys) in shortcutRows())
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(what, style: text.bodyMedium)),
                    const SizedBox(width: 16),
                    Text(
                      keys,
                      style: text.bodyMedium?.copyWith(
                        color: text.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  },
);
