#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_ID="com.nwaboi.desktop"
APP_PATH="${NWABOI_INSTALL_DIR:-$HOME/Applications}/Nwaboi.app"

"$ROOT_DIR/scripts/quit_app.sh" >/dev/null 2>&1 || true

tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1 || true
tccutil reset ScreenCapture "$BUNDLE_ID" >/dev/null 2>&1 || true

open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility" >/dev/null 2>&1 || true

if [[ ! -d "$APP_PATH" ]]; then
  APP_PATH="$("$ROOT_DIR/scripts/install_app.sh" release)"
fi

echo "Reset stale macOS privacy grants for $BUNDLE_ID."
echo "Turn Nwaboi back on in Accessibility and Screen Recording, then relaunch:"
echo "open -n \"$APP_PATH\""
