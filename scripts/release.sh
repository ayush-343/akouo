#!/bin/bash
# Usage: scripts/release.sh <version>. Builds, packages, signs for Sparkle and writes appcast.xml.
# Never publishes: it prints the `gh release create` command for you to run.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:?usage: scripts/release.sh <version>}"

if grep -q "REPLACE_WITH_SPARKLE_PUBLIC_KEY" project.yml; then
  echo "project.yml still has the SUPublicEDKey placeholder. Run scripts/setup-sparkle-keys.sh and paste the key in." >&2
  exit 1
fi

BUILD="$(git rev-list --count HEAD)"
sed -i '' -E "s/(CFBundleShortVersionString: )\"[^\"]*\"/\1\"$VERSION\"/; s/(CFBundleVersion: )\"[^\"]*\"/\1\"$BUILD\"/" project.yml
scripts/build-app.sh >/dev/null
DMG="$(scripts/make-dmg.sh | tail -1)"

SIGN="$(find build ~/Library/Developer/Xcode/DerivedData -name sign_update -type f 2>/dev/null | head -1)"
[ -n "$SIGN" ] || { echo "sign_update not found" >&2; exit 1; }
SIG="$("$SIGN" "$DMG")"   # prints: sparkle:edSignature="..." length="..."

cat > appcast.xml <<XML
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Akouo</title>
    <item>
      <title>Version $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/ayush-343/akouo/releases/download/v$VERSION/$(basename "$DMG")" type="application/octet-stream" $SIG/>
    </item>
  </channel>
</rss>
XML

echo "Built $DMG and appcast.xml. To publish, run:"
echo "  gh release create v$VERSION $DMG appcast.xml --title \"Akouo $VERSION\" --generate-notes"
