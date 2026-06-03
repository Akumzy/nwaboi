#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_DIR="${NWABOI_INSTALL_DIR:-$HOME/Applications}"
APP_PATH="$INSTALL_DIR/Nwaboi.app"
SESSION_FILE="$HOME/Library/Application Support/Nwaboi/session-health.json"

echo "==> Stop existing app"
"$ROOT_DIR/scripts/quit_app.sh" >/dev/null 2>&1 || true
for _ in {1..30}; do
  if ! pgrep -x Nwaboi >/dev/null 2>&1; then
    break
  fi
  sleep 0.2
done
if pgrep -x Nwaboi >/dev/null 2>&1; then
  echo "Nwaboi is still running before smoke test starts" >&2
  exit 1
fi

echo "==> Install release app"
APP_PATH="$("$ROOT_DIR/scripts/install_app.sh" release)"

echo "==> Verify installed bundle"
test -d "$APP_PATH"
test -x "$APP_PATH/Contents/MacOS/Nwaboi"
test -x "$APP_PATH/Contents/MacOS/NwaboiPluginRunner"
test -f "$APP_PATH/Contents/Resources/plugin-runner.sb"
test -f "$APP_PATH/Contents/Resources/Plugins/form-filler/plugin.json"
plutil -extract CFBundleIdentifier raw "$APP_PATH/Contents/Info.plist" | grep -qx "com.nwaboi.desktop"

echo "==> Verify signature and hardened runtime"
codesign --verify --deep --strict "$APP_PATH"
SIGNATURE_DETAILS="$(codesign -dv --verbose=4 "$APP_PATH" 2>&1)"
if ! printf '%s\n' "$SIGNATURE_DETAILS" | grep -q "flags=.*runtime"; then
  echo "Hardened Runtime flag is missing from $APP_PATH" >&2
  printf '%s\n' "$SIGNATURE_DETAILS" >&2
  exit 1
fi

echo "==> Launch installed app"
"$ROOT_DIR/scripts/quit_app.sh" >/dev/null 2>&1 || true
open -n "$APP_PATH"

for _ in {1..30}; do
  if pgrep -x Nwaboi >/dev/null 2>&1; then
    break
  fi
  sleep 0.2
done

if ! pgrep -x Nwaboi >/dev/null 2>&1; then
  echo "Nwaboi did not launch from $APP_PATH" >&2
  exit 1
fi

echo "==> Verify session health"
for _ in {1..30}; do
  if [[ -f "$SESSION_FILE" ]] && plutil -extract state raw "$SESSION_FILE" 2>/dev/null | grep -qx "running"; then
    break
  fi
  sleep 0.2
done

if [[ ! -f "$SESSION_FILE" ]]; then
  echo "Session health file was not created: $SESSION_FILE" >&2
  exit 1
fi

plutil -extract state raw "$SESSION_FILE" | grep -qx "running"
plutil -extract sessionID raw "$SESSION_FILE" >/dev/null
plutil -extract launchedAt raw "$SESSION_FILE" >/dev/null
plutil -extract lastHeartbeatAt raw "$SESSION_FILE" >/dev/null

echo "==> Quit cleanly"
"$ROOT_DIR/scripts/quit_app.sh"

for _ in {1..30}; do
  if ! pgrep -x Nwaboi >/dev/null 2>&1; then
    break
  fi
  sleep 0.2
done

if pgrep -x Nwaboi >/dev/null 2>&1; then
  echo "Nwaboi did not quit cleanly" >&2
  exit 1
fi

plutil -extract state raw "$SESSION_FILE" | grep -qx "cleanExit"
plutil -extract endedAt raw "$SESSION_FILE" >/dev/null

echo "Smoke test passed for $APP_PATH"
