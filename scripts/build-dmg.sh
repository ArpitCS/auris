#!/bin/bash
# Builds an ad-hoc signed, Apple Silicon Release of Auris and packages it as dist/Auris-<version>.dmg.
# Usage: scripts/build-dmg.sh [version]   (default 1.0.0)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:-1.0.0}"
BUILD=build/release
DIST=dist
STAGE="$BUILD/dmg-stage"

rm -rf "$BUILD" && mkdir -p "$STAGE" "$DIST"

xcodebuild -project Auris/Auris.xcodeproj -scheme Auris -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$BUILD/derived" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" \
  build | tail -5

APP="$BUILD/derived/Build/Products/Release/Auris.app"
[ -d "$APP" ] || { echo "Auris.app not found"; exit 1; }
codesign --verify --deep --strict "$APP"

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
OUT="$DIST/Auris-$VERSION.dmg"
rm -f "$OUT"
hdiutil create -volname "Auris" -srcfolder "$STAGE" -ov -format UDZO "$OUT"
shasum -a 256 "$OUT"
echo "Built $OUT"
