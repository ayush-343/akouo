#!/bin/bash
# Prints the Hugging Face upload commands for the chosen cleanup GGUF, its manifest,
# and Qwen3-0.6B's Apache-2.0 licence. Does not run the upload itself.
#
# Usage: scripts/publish-cleanup-model.sh <run-folder> <quant> [hf-repo]
# Example: scripts/publish-cleanup-model.sh models/v1 Q8_0 ayush-343/akouo-cleanup
set -euo pipefail

RUN_DIR="${1:?usage: scripts/publish-cleanup-model.sh <run-folder> <quant> [hf-repo]}"
QUANT="${2:?usage: scripts/publish-cleanup-model.sh <run-folder> <quant> [hf-repo]}"
REPO="${3:-ayush-343/akouo-cleanup}"

QUANT_DIR="$RUN_DIR/$QUANT"
MANIFEST="$QUANT_DIR/manifest.json"
[ -f "$MANIFEST" ] || { echo "Manifest not found: $MANIFEST" >&2; exit 1; }

VERSION="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$MANIFEST")"
PROMPT_VER="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["prompt_version"])' "$MANIFEST")"
EXPECTED_SHA="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["sha256"])' "$MANIFEST")"
GGUF="$QUANT_DIR/akouo-cleanup-${VERSION}-${QUANT}.gguf"
[ -f "$GGUF" ] || { echo "GGUF not found: $GGUF" >&2; exit 1; }

[ "$PROMPT_VER" = "p1" ] || { echo "Refusing to publish: prompt_version is '$PROMPT_VER', expected 'p1'" >&2; exit 1; }

ACTUAL_SHA="$(shasum -a 256 "$GGUF" | cut -d' ' -f1)"
[ "$ACTUAL_SHA" = "$EXPECTED_SHA" ] || {
  echo "Checksum mismatch for $GGUF:" >&2
  echo "  manifest: $EXPECTED_SHA" >&2
  echo "  actual:   $ACTUAL_SHA" >&2
  exit 1
}

LICENSE_FILE="$QUANT_DIR/LICENSE.Qwen3"
echo "Verified $GGUF (version=$VERSION, quant=$QUANT, prompt_version=$PROMPT_VER, sha256=$ACTUAL_SHA)"
echo
echo "Run these commands to publish to Hugging Face:"
echo "  curl -fsSL https://huggingface.co/Qwen/Qwen3-0.6B/raw/main/LICENSE -o \"$LICENSE_FILE\""
echo "  huggingface-cli repo create \"$REPO\" --type model --exist-ok"
echo "  huggingface-cli upload \"$REPO\" \"$GGUF\" \"$(basename "$GGUF")\""
echo "  huggingface-cli upload \"$REPO\" \"$MANIFEST\" \"manifest.json\""
echo "  huggingface-cli upload \"$REPO\" \"$LICENSE_FILE\" \"LICENSE\""
echo
echo "If the repo differs from ayush-343/akouo-cleanup, update CleanupModelStore.defaultRemoteBase in"
echo "Sources/AkouoCore/Cleanup/CleanupModelStore.swift."
