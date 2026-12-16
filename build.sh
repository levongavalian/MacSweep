#!/bin/zsh
# Builds MacSweep.app and a drag-to-install MacSweep.dmg into ./dist
set -euo pipefail
cd "$(dirname "$0")"

APP=MacSweep
VERSION=1.0
BUNDLE_ID=com.macsweep.app
# Keep build intermediates out of Dropbox
SCRATCH="${TMPDIR:-/tmp}/macsweep-build"
DIST="$PWD/dist"
APPDIR="$DIST/$APP.app"

echo "▸ Compiling (release)…"
FLAGS=(-c release --scratch-path "$SCRATCH")
UNIVERSAL=(--arch arm64 --arch x86_64)
# Universal builds need full Xcode; fall back to this Mac's architecture without it
if swift build $FLAGS $UNIVERSAL; then
  BIN="$(swift build $FLAGS $UNIVERSAL --show-bin-path)/$APP"
else
  swift build $FLAGS
  BIN="$(swift build $FLAGS --show-bin-path)/$APP"
fi

echo "▸ Assembling app bundle…"
rm -rf "$DIST"; mkdir -p "$APPDIR/Contents/MacOS" "$APPDIR/Contents/Resources"
cp "$BIN" "$APPDIR/Contents/MacOS/$APP"

echo "▸ Rendering icon…"
ICONSET="$SCRATCH/$APP.iconset"; rm -rf "$ICONSET"
swift scripts/make_icon.swift art/icon-artwork.png "$ICONSET" >/dev/null
iconutil -c icns "$ICONSET" -o "$APPDIR/Contents/Resources/AppIcon.icns"

cat > "$APPDIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$APP</string>
  <key>CFBundleDisplayName</key><string>$APP</string>
  <key>CFBundleExecutable</key><string>$APP</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST

echo "▸ Signing (ad-hoc)…"
codesign --force --deep --sign - "$APPDIR"

echo "▸ Creating DMG…"
STAGE="$SCRATCH/dmg"; rm -rf "$STAGE"; mkdir -p "$STAGE"
cp -R "$APPDIR" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "$APP" -srcfolder "$STAGE" -ov -format UDZO "$DIST/$APP.dmg" >/dev/null

echo "✓ Done:"
echo "   $APPDIR"
echo "   $DIST/$APP.dmg"
