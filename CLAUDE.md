# Tile Boss

Flutter app (`app/`) + Rust core (`rust/tile_core/`) via flutter_rust_bridge.
Design and milestones: `PLAN.md`.

## Testing

- Run everything with `tool/test_all.sh` (Rust tests, clippy `-D warnings`,
  rustfmt, flutter analyze, Linux integration tests).
- Linux integration tests must run off screen: the script wraps them in
  `env -u WAYLAND_DISPLAY GDK_BACKEND=x11 xvfb-run -a -s "-screen 0 1920x1080x24"`.
  Never run `flutter test integration_test -d linux` bare (it pops up windows);
  use the script, or that same prefix for a one-off run. `TB_SHOW=1` shows windows.
- Integration test files are combined into one generated entry
  (`integration_test/all_files.g.dart`); every file must call
  `setUpIntegration()` from `integration_test/support.dart` (idempotent Rust init).
- Screenshots for visual checks: `TB_SCREENSHOT_DIR=<dir> tool/test_all.sh` with
  tests calling `maybeScreenshot(tester, key, name)`.

- Never call Rust at test *declaration* time (top of `main()`); the bridge is
  initialised in `setUpAll`. Use `late final` or compute inside tests.
- `pumpAndSettle` hangs (10 min) while any indeterminate progress indicator is
  on screen; use `pumpUntil` from `support.dart` while work is running.
- `setUpIntegration()` sets the hooks in `lib/core/debug.dart`: no background
  animation (it would hang `pumpAndSettle`) and a temp app-data dir, so tests
  never touch the user's real settings/templates. Keep it that way for new
  persisted state (use `appDataDirProvider`).
- Pure-Dart logic (e.g. `lib/core/viewport.dart` placement maths) has unit
  tests in `app/test/` that run without Rust.

## Codegen

After changing `rust/tile_core/src/api/**` or types they expose, run
`flutter_rust_bridge_codegen generate` in `app/`. Avoid Rust type names that
clash with Flutter/dart:ui (`Rect`, `Column`, `Orientation`, `Image`, `Size`...).
Modules holding FRB-exposed types must be `pub`. A Rust error returned from a
`StreamSink` function never reaches Dart: send it with `sink.add_error`.
