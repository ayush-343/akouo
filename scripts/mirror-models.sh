#!/bin/bash
# Owner-run after the model has been downloaded once (launch Akouo or run akouo-bench).
# Writes Resources/models.json (sha256 of every model file) and prints the upload commands.
# Usage: scripts/mirror-models.sh <your-hf-username>/parakeet-tdt-0.6b-v2-coreml
set -euo pipefail
cd "$(dirname "$0")/.."
TARGET="${1:?usage: scripts/mirror-models.sh <hf-user>/parakeet-tdt-0.6b-v2-coreml}"
DIR="$HOME/Library/Application Support/FluidAudio/Models/parakeet-tdt-0.6b-v2"
[ -d "$DIR" ] || { echo "Model not downloaded yet: $DIR" >&2; exit 1; }
mkdir -p Resources
{
  echo '{'
  first=1
  while IFS= read -r f; do
    rel="${f#$DIR/}"
    sum="$(shasum -a 256 "$f" | cut -d' ' -f1)"
    [ $first -eq 1 ] || echo ','
    first=0
    printf '  "%s": "%s"' "$rel" "$sum"
  done < <(find "$DIR" -type f ! -name .DS_Store | LC_ALL=C sort)
  echo
  echo '}'
} > Resources/models.json
echo "Wrote Resources/models.json"
echo
echo "Next, run yourself:"
echo "  huggingface-cli upload $TARGET \"$DIR\" ."
echo "Then in Sources/AkouoCore/ASR/ModelSource.swift set mirrorBaseURL (host) and, because the repo"
echo "owner differs, add to apply():"
echo "  ModelRegistry.repoOverrides = [\"FluidInference/parakeet-tdt-0.6b-v2-coreml\": \"$TARGET\"]"
