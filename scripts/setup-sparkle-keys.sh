#!/bin/bash
# Owner-run, once. Creates the Sparkle EdDSA key pair (private key goes to your login keychain)
# and prints the public key to paste into project.yml as SUPublicEDKey.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate >/dev/null
bin="$(find build ~/Library/Developer/Xcode/DerivedData -path '*Sparkle*' -name generate_keys -type f 2>/dev/null | head -1)"
if [ -z "$bin" ]; then
  bin="$(find .build build -name generate_keys -type f 2>/dev/null | head -1)"
fi
[ -n "$bin" ] || { echo "generate_keys not found. Run scripts/build-app.sh first (it fetches Sparkle)." >&2; exit 1; }
"$bin"
echo
echo "Paste the public key above into project.yml as SUPublicEDKey, then back up the private key:"
echo "  $bin -x akouo-sparkle-private.key   # store it somewhere safe, never commit it"
