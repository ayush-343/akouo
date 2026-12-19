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
cat > "$STAGE/First Launch - Read Me.txt" <<'TXT'
Akouo — Quick Install Guide
===========================

1. Drag "Akouo" into the "Applications" folder.
2. Open Akouo from Applications.

If macOS says:
  "Apple could not verify 'Akouo' is free of malware"

Because Akouo is free, open-source, and not notarized with a paid Apple
Developer account, macOS Gatekeeper blocks the first launch. To open it:

  Option 1 — System Settings (no terminal):
    1. Click "Done" on the popup.
    2. Open System Settings -> Privacy & Security.
    3. Scroll down to the Security section and click "Open Anyway"
       next to "Akouo was blocked".
    4. Confirm with Touch ID or your password.

  Option 2 — Terminal (one command):
    xattr -cr /Applications/Akouo.app

After the first launch, Akouo will open normally and update itself
automatically via "Check for Updates..." in the menu bar.
TXT
rm -f "$DMG"
hdiutil create -volname "Akouo $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null

IDENTITY="Akouo Self-Signed"
if security find-identity -v -p codesigning | grep -q "$IDENTITY"; then
  codesign --force --sign "$IDENTITY" "$DMG"
else
  echo "WARNING: identity '$IDENTITY' not found; DMG left unsigned." >&2
fi
echo "$DMG"
