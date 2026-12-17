#!/bin/bash
# Builds dist/Sift.app (menu bar app + Share extension + sift-mcp) with SwiftPM and Command Line Tools only.
# Usage: scripts/package.sh [debug|release] [--install|--dev]   (--install copies to /Applications and registers)
# --dev builds "dist/Sift Dev.app" (com.behkha.sift.dev) to run beside an installed Sift: no sift:// scheme, no Share
# extension, no Services, its own defaults; drive it with scripts/drive.swift (see .claude/skills/verify).
# Signing: set SIFT_SIGN_IDENTITY to a codesigning identity name; ad-hoc ("-") otherwise.
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-release}"
swift build -c "$CONFIG" --product Sift
swift build -c "$CONFIG" --product SiftShare
swift build -c "$CONFIG" --product SiftMCP
BIN="$(swift build -c "$CONFIG" --show-bin-path)"
APP="dist/Sift.app"
[ "${2:-}" = "--dev" ] && APP="dist/Sift Dev.app"
APPEX="$APP/Contents/PlugIns/SiftShare.appex"
BUILD_NUMBER="$(date +%Y%m%d%H%M)"
IDENTITY="${SIFT_SIGN_IDENTITY:--}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APPEX/Contents/MacOS"
cp "$BIN/Sift" "$APP/Contents/MacOS/Sift"
cp "$BIN/SiftShare" "$APPEX/Contents/MacOS/SiftShare"
# Claude Code's MCP server (ADR 0004), started by the plugin's bin/sift-mcp.
cp "$BIN/SiftMCP" "$APP/Contents/MacOS/sift-mcp"
sed "s/BUILD_NUMBER/$BUILD_NUMBER/" Packaging/Info.plist > "$APP/Contents/Info.plist"
sed "s/BUILD_NUMBER/$BUILD_NUMBER/" Packaging/Share-Info.plist > "$APPEX/Contents/Info.plist"
[ -f Packaging/AppIcon.icns ] && cp Packaging/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [ "${2:-}" = "--dev" ]; then
  PL="$APP/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string com.behkha.sift.dev "$PL"
  plutil -replace CFBundleName -string "Sift Dev" "$PL"
  plutil -replace CFBundleDisplayName -string "Sift Dev" "$PL"
  plutil -remove CFBundleURLTypes "$PL"
  plutil -remove NSServices "$PL"
  rm -rf "$APP/Contents/PlugIns"
  codesign --force --options runtime --sign "$IDENTITY" "$APP/Contents/MacOS/sift-mcp"
  codesign --force --sign "$IDENTITY" "$APP"
  echo "built $APP (dev)"
  exit 0
fi

# Extension first, with its sandbox; then the app, never --deep (it would strip the appex entitlements).
codesign --force --options runtime --entitlements Packaging/Share.entitlements --sign "$IDENTITY" "$APPEX"
codesign --force --options runtime --sign "$IDENTITY" "$APP/Contents/MacOS/sift-mcp"
codesign --force --sign "$IDENTITY" "$APP"
echo "built $APP (signed: $IDENTITY)"

if [ "${2:-}" = "--install" ]; then
  DEST="/Applications/Sift.app"
  pkill -x Sift 2>/dev/null || true
  rm -rf "$DEST" && cp -R "$APP" "$DEST"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST"
  pluginkit -a "$DEST/Contents/PlugIns/SiftShare.appex" || true
  /System/Library/CoreServices/pbs -update 2>/dev/null || true
  # The installed copy is the only one: a second Sift.app in dist/ would also claim sift:// links and show in Spotlight.
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$PWD/$APP" || true
  rm -rf "$APP"
  echo "installed $DEST"
fi
