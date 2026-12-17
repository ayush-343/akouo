#!/bin/bash
# Packages build/.../Akouo.app into build/Akouo-<version>.dmg (app + /Applications link), signed.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="build/Build/Products/Release/Akouo.app"
[ -d "$APP" ] || { echo "Missing $APP: run scripts/build-app.sh first" >&2; exit 1; }
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="build/Akouo-$VERSION.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Akouo $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null

IDENTITY="Akouo Self-Signed"
if security find-identity -v -p codesigning | grep -q "$IDENTITY"; then
  codesign --force --sign "$IDENTITY" "$DMG"
else
  echo "WARNING: identity '$IDENTITY' not found; DMG left unsigned." >&2
fi
echo "$DMG"
