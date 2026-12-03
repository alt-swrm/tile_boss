#!/usr/bin/env bash
# Packages a Linux release bundle (flutter build linux) as a .tar.gz and an
# AppImage. Used by tool/linux/build.sh (Ubuntu 22.04 in Docker).
#
# Usage: tool/package_linux.sh <bundle dir> <version name> <build> <dist dir>
#
# Needs rsvg-convert (librsvg2-bin) for the PNG icon. appimagetool is
# downloaded once into ~/.cache/tile_boss, or taken from $APPIMAGETOOL.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE="$(cd "$1" && pwd)"
VERSION_NAME="$2"
BUILD="$3"
DIST="$4"

APP_ID=dev.tileboss.tile_boss
PACKAGING="$ROOT/app/linux/packaging"
APPIMAGETOOL_VERSION=1.9.1
APPIMAGETOOL_SHA256=ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0

arch="$(uname -m)"
name="tile_boss-$VERSION_NAME-$BUILD-linux-$arch"
mkdir -p "$DIST"

# Runs from the extracted folder: ./tile_boss
tar -czf "$DIST/$name.tar.gz" -C "$(dirname "$BUNDLE")" \
  --transform "s|^$(basename "$BUNDLE")|tile_boss-$VERSION_NAME|" "$(basename "$BUNDLE")"

tool="${APPIMAGETOOL:-$HOME/.cache/tile_boss/appimagetool-$APPIMAGETOOL_VERSION-$arch.AppImage}"
if [ ! -x "$tool" ]; then
  mkdir -p "$(dirname "$tool")"
  curl -fsSL -o "$tool.part" \
    "https://github.com/AppImage/appimagetool/releases/download/$APPIMAGETOOL_VERSION/appimagetool-$arch.AppImage"
  if [ "$arch" = x86_64 ]; then
    echo "$APPIMAGETOOL_SHA256  $tool.part" | sha256sum -c --quiet
  fi
  chmod +x "$tool.part"
  mv "$tool.part" "$tool"
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
appdir="$work/TileBoss.AppDir"
mkdir -p "$appdir/usr/share/applications" "$appdir/usr/share/mime/packages" \
  "$appdir/usr/share/icons/hicolor/scalable/apps" \
  "$appdir/usr/share/icons/hicolor/256x256/apps"
# The Flutter bundle as it is: the runner finds lib/ and data/ next to its
# own (resolved) path, so AppRun can be a plain symlink.
cp -a "$BUNDLE/." "$appdir/"
ln -s tile_boss "$appdir/AppRun"
cp "$PACKAGING/$APP_ID.desktop" "$appdir/"
cp "$PACKAGING/$APP_ID.desktop" "$appdir/usr/share/applications/"
cp "$PACKAGING/$APP_ID.svg" "$appdir/usr/share/icons/hicolor/scalable/apps/"
cp "$PACKAGING/$APP_ID.xml" "$appdir/usr/share/mime/packages/"
rsvg-convert -w 256 -h 256 "$PACKAGING/$APP_ID.svg" \
  -o "$appdir/usr/share/icons/hicolor/256x256/apps/$APP_ID.png"
cp "$appdir/usr/share/icons/hicolor/256x256/apps/$APP_ID.png" "$appdir/$APP_ID.png"
ln -s "$APP_ID.png" "$appdir/.DirIcon"

# No FUSE in containers: the tool unpacks itself instead of mounting.
ARCH="$arch" APPIMAGE_EXTRACT_AND_RUN=1 "$tool" --no-appstream \
  "$appdir" "$DIST/$name.AppImage"
