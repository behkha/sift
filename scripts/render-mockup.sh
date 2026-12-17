#!/bin/bash
# Renders a docs/design/**/*.dc.html mockup to PNG at its own size (2x). Usage: scripts/render-mockup.sh purpose/Main
set -euo pipefail
cd "$(dirname "$0")/.."
NAME="$1"; FILE="docs/design/$NAME.dc.html"; OUT="$(echo "$NAME" | tr / -)"
SIZE=$(grep -o '"width": *[0-9]*, *"height": *[0-9]*' "$FILE" | head -1 | tr -d ' ' | sed 's/"width"://; s/,"height":/,/')
mkdir -p .verify
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=2 --window-size="$SIZE" --allow-file-access-from-files \
  --screenshot="$PWD/.verify/mockup-$OUT.png" "file://$PWD/$FILE" 2>/dev/null
echo ".verify/mockup-$OUT.png ($SIZE)"
