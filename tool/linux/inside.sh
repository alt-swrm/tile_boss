#!/usr/bin/env bash
# Runs inside the tool/linux/Dockerfile image; see tool/linux/build.sh.

set -euo pipefail

export HOME=/work/home PUB_CACHE=/work/pub-cache CARGO_HOME=/work/cargo
mkdir -p "$HOME" "$PUB_CACHE" "$CARGO_HOME"

# Build outputs, caches and the other platforms stay out; excluded paths
# survive --delete, so app/build keeps the previous run's objects.
rsync -a --delete \
  --exclude=/.git --exclude=/rust/tile_core/target --exclude=/app/build \
  --exclude=/app/.dart_tool --exclude=/app/linux/flutter/ephemeral \
  --exclude=/app/android --exclude=/app/ios --exclude=/app/macos --exclude=/app/windows \
  --exclude='/log*.txt' \
  /src/ /work/src/

cd /work/src/app
version="$(sed -n 's/^version: *//p' pubspec.yaml)"
flutter pub get
flutter build linux --release --build-number="$BUILD"
/work/src/tool/package_linux.sh build/linux/x64/release/bundle "${version%%+*}" "$BUILD" /dist
