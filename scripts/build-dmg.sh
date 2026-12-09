#!/bin/bash
# Builds an ad-hoc signed, Apple Silicon Release of Auris and packages it as a styled dist/Auris-<version>.dmg.
# Needs Pillow for the background image (pip install pillow).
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

# --- Styled DMG: writable image -> Finder layout via AppleScript -> compressed read-only ---
RW="$BUILD/rw.dmg"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir -p "$STAGE/.background"
python3 scripts/dmg/make-background.py "$BUILD"
tiffutil -cathidpicheck "$BUILD/background.png" "$BUILD/background@2x.png" -out "$STAGE/.background/background.tiff"

# Volume icon: the dark app icon from the asset catalog.
ICON_PNG="Auris/Auris/Assets.xcassets/AppIcon.appiconset/Icon-iOS-Dark-1024x1024@1x.png"
ICONSET="$BUILD/AppIcon.iconset"; mkdir -p "$ICONSET"
for sz in 16 32 128 256 512; do
  sips -z $sz $sz "$ICON_PNG" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
  sips -z $((sz*2)) $((sz*2)) "$ICON_PNG" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$BUILD/AppIcon.icns"

hdiutil detach "/Volumes/Auris" -force >/dev/null 2>&1 || true
hdiutil create -volname "Auris" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW" >/dev/null
hdiutil attach "$RW" -noverify -noautoopen -mountpoint /Volumes/Auris >/dev/null

layout() {
osascript <<OSA
tell application "Finder"
  tell disk "Auris"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 1120, 580}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to (POSIX file "/Volumes/Auris/.background/background.tiff" as alias)
    set position of item "Auris.app" of container window to {230, 205}
    set position of item "Applications" of container window to {690, 205}
    close
    open
    update without registering applications
    delay 3
    close
  end tell
end tell
OSA
}

# Finder occasionally drops the background setting; retry until the layout file references it.
for attempt in 1 2 3 4 5; do
  layout
  sync; sleep 2
  if strings /Volumes/Auris/.DS_Store | grep -qi "tiff"; then break; fi
  echo "Finder layout attempt $attempt did not persist the background; retrying"
done
strings /Volumes/Auris/.DS_Store | grep -qi "tiff" || { echo "Background not applied"; exit 1; }

# Volume icon last: Finder rewrites volume metadata while laying out the window.
cp "$BUILD/AppIcon.icns" /Volumes/Auris/.VolumeIcon.icns
SetFile -a C /Volumes/Auris
sync; sleep 2
hdiutil detach /Volumes/Auris >/dev/null
OUT="$DIST/Auris-$VERSION.dmg"
rm -f "$OUT"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$OUT" >/dev/null
# Give the .dmg file itself the app icon too.
osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSWorkspace.sharedWorkspace.setIconForFileOptions($.NSImage.alloc.initWithContentsOfFile("'"$PWD/$BUILD/AppIcon.icns"'"), "'"$PWD/$OUT"'", 0)' >/dev/null
shasum -a 256 "$OUT"
echo "Built $OUT"
