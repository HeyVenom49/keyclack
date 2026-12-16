#!/usr/bin/env bash
# Checks the privacy promises of KeyClack. Usage: scripts/verify-privacy.sh build/KeyClack.app
# Prints PASS/FAIL per check and exits 1 if anything fails.
set -uo pipefail
APP="${1:?usage: verify-privacy.sh path/to/KeyClack.app}"
# Resolve the app path before changing folder, so relative paths work from anywhere.
if [[ -d "$APP" ]]; then APP="$(cd "$APP" && pwd)"; fi
cd "$(dirname "$0")/.."
fails=0
pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; fails=$((fails + 1)); }

# (a) Sandboxed, with no network entitlement of any kind.
ents="$(codesign -d --entitlements :- "$APP" 2>/dev/null || true)"
if [[ "$ents" == *"com.apple.security.app-sandbox"* ]]; then pass "app is sandboxed"; else fail "app is not sandboxed (or not signed / not found)"; fi
if [[ -n "$ents" && "$ents" != *"network"* ]]; then pass "no network entitlement"; else fail "network entitlement present (or entitlements unreadable)"; fi

# (b) No third-party packages.
if grep -q '\.package(' Package.swift; then fail "Package.swift has third-party dependencies"; else pass "no third-party dependencies"; fi

# (c) Only Apple frameworks (and our own Core module) are imported.
allowed=" Foundation SwiftUI AppKit AVFoundation CoreGraphics ServiceManagement KeyClackCore "
bad="$(grep -rhoE '^[[:space:]]*import[[:space:]]+[A-Za-z_]+' Sources | awk '{print $2}' | sort -u | while read -r m; do [[ "$allowed" == *" $m "* ]] || echo "$m"; done)"
if [[ -z "$bad" ]]; then pass "only allowed imports"; else fail "unexpected imports: $(echo $bad)"; fi

# (d) No logging/printing in the app or its logic (the check runner may print).
# Printing, logging, and writing files are all ways key data could leak or be kept.
logs="$(grep -rnE 'print\(|debugPrint\(|dump\(|NSLog|os_log|Logger\(|fputs|FileHandle|\.write\(to:|createFile\(' Sources/KeyClack Sources/KeyClackCore || true)"
if [[ -z "$logs" ]]; then pass "no logging or file writing in app code"; else fail "logging or file writing found:"; echo "$logs"; fi

[[ $fails -eq 0 ]] && echo "All privacy checks passed." || echo "$fails privacy check(s) FAILED."
exit $((fails > 0))
