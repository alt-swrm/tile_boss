#!/usr/bin/env bash
# Builds the Linux release (.tar.gz and AppImage) on Ubuntu 22.04 in Docker,
# so it runs on older distros than the host. Called by tool/build_release.sh.
#
# The sources are copied into a Docker volume (tile-boss-linux-work) and
# built there: incremental between runs, and app/build on the host stays
# untouched (so a running `flutter run` is not disturbed).
#
# Usage: tool/linux/build.sh <build number> <dist dir>
# Env:   FLUTTER_VERSION  Flutter tag to build with (default: the host's)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUILD="$1"
DIST="$(mkdir -p "$2" && cd "$2" && pwd)"

FLUTTER_VERSION="${FLUTTER_VERSION:-$(flutter --version --machine 2>/dev/null |
  sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p')}"
[ -n "$FLUTTER_VERSION" ] || { echo "cannot tell the Flutter version; set FLUTTER_VERSION" >&2; exit 1; }
IMAGE="tile-boss-linux:flutter-$FLUTTER_VERSION"

docker build -q -t "$IMAGE" --build-arg FLUTTER_VERSION="$FLUTTER_VERSION" "$ROOT/tool/linux" >/dev/null
docker run --rm -u "$(id -u):$(id -g)" \
  -v "$ROOT:/src:ro" -v tile-boss-linux-work:/work -v "$DIST:/dist" \
  -e BUILD="$BUILD" \
  "$IMAGE" /src/tool/linux/inside.sh
