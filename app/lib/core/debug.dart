import 'dart:io';

/// Test hooks, set by `integration_test/support.dart`.
///
/// The animated background never settles, which would make `pumpAndSettle`
/// hang; tests turn it off.
bool debugAnimateBackground = true;

/// Where settings and saved templates go instead of the real app data dir,
/// so tests never touch the user's files.
Directory? debugAppDataDir;

/// Whether the app selects the template from the previous run on launch.
/// Off in tests (they expect the default preset); a test turns it on.
bool debugRestoreLastTemplate = true;
