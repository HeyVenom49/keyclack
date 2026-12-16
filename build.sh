#!/usr/bin/env bash
# Builds build/KeyClack.app: runs the checks, compiles, assembles the bundle,
# signs it (ad-hoc) with the sandbox entitlements, then verifies privacy.
set -euo pipefail
cd "$(dirname "$0")"

echo "==> Running checks"
swift run KeyClackChecks

echo "==> Compiling (release)"
swift build -c release --product KeyClack
BIN="$(swift build -c release --show-bin-path)/KeyClack"

echo "==> Assembling build/KeyClack.app"
APP=build/KeyClack.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/KeyClack"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [[ -d Sounds ]]; then cp -R Sounds "$APP/Contents/Resources/Sounds"; fi

echo "==> Signing (ad-hoc, sandboxed)"
codesign --force --sign - --entitlements Resources/KeyClack.entitlements "$APP"

echo "==> Verifying privacy"
scripts/verify-privacy.sh "$APP"

echo "Done: $APP"
