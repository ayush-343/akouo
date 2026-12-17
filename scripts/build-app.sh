#!/bin/bash
# Generates the Xcode project and builds Akouo.app (Release) into build/.
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="Akouo Self-Signed"
if security find-identity -v -p codesigning | grep -q "$IDENTITY"; then
  SIGN="$IDENTITY"
else
  SIGN="-"
  echo "WARNING: identity '$IDENTITY' not found; signing ad-hoc. Run scripts/make-signing-identity.sh" >&2
  echo "WARNING: ad-hoc builds lose Microphone/Accessibility grants on every rebuild." >&2
fi

xcodegen generate
xcodebuild -scheme Akouo -configuration Release -derivedDataPath build \
  CODE_SIGN_IDENTITY="$SIGN" build
