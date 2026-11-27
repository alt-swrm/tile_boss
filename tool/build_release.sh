#!/usr/bin/env bash
# Builds release artifacts and collects them in app/build/dist/ named after
# the pubspec version and the build number (tool/build_number.sh).
#
#   Linux:   the desktop bundle as a .tar.gz (runs from the extracted folder:
#            ./tile_boss) and an AppImage, built on Ubuntu 22.04 in Docker
#            (tool/linux/build.sh) so they run on older distros too.
#   Android: not yet (milestone 8).
#
# Usage: tool/build_release.sh [--clean]
#   --clean  start the Docker build from scratch (drops the cached volume)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

CLEAN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --clean) CLEAN=1 ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

cd "$ROOT/app"
VERSION="$(sed -n 's/^version: *//p' pubspec.yaml)"   # e.g. 1.0.0+1
VERSION_NAME="${VERSION%%+*}"
BUILD="$("$ROOT/tool/build_number.sh")"
DIST="$ROOT/app/build/dist"

step() { printf '\n▶ %s\n' "$*"; }

if [ $CLEAN -eq 1 ]; then
  step "Dropping the cached Docker build volume"
  docker volume rm -f tile-boss-linux-work >/dev/null
fi
rm -rf "$DIST"
mkdir -p "$DIST"

step "Linux: .tar.gz and AppImage (Ubuntu 22.04 in Docker)"
"$ROOT/tool/linux/build.sh" "$BUILD" "$DIST"
# dist/tile_boss runs the AppImage just built (relative link, same dir).
appimage="$(cd "$DIST" && ls tile_boss-*-linux-*.AppImage | head -n 1)"
ln -sfn "$appimage" "$DIST/tile_boss"

step "Done ($VERSION_NAME build $BUILD) — $DIST"
ls -lh "$DIST" | tail -n +2
