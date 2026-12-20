#!/bin/bash
# Packs dist/ACYVO.app into a disk image with an Applications shortcut.
#   ./scripts/build-app.sh && ./scripts/make-dmg.sh   -> dist/ACYVO-<version>.dmg
set -euo pipefail
cd "$(dirname "$0")/.."

APP=dist/ACYVO.app
[ -d "$APP" ] || { echo "dist/ACYVO.app is missing. Run ./scripts/build-app.sh first."; exit 1; }

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="dist/ACYVO-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "ACYVO $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" > /dev/null
echo "Built $DMG"
