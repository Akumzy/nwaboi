#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_DIR="${NWABOI_INSTALL_DIR:-$HOME/Applications}"
APP_PATH="$INSTALL_DIR/Nwaboi.app"
BUILD_CONFIGURATION="debug"
REBUILD="false"

if [[ "${1:-}" == "--rebuild" ]]; then
  REBUILD="true"
  shift
fi

if [[ $# -gt 0 ]]; then
  BUILD_CONFIGURATION="$1"
fi

if [[ "$REBUILD" == "true" || ! -d "$APP_PATH" ]]; then
  APP_PATH="$("$ROOT_DIR/scripts/install_app.sh" "$BUILD_CONFIGURATION")"
fi

launch_with_open() {
  /usr/bin/open "$APP_PATH"
}

register_app() {
  local lsregister="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
  if [[ -x "$lsregister" ]]; then
    "$lsregister" -f "$APP_PATH" >/dev/null 2>&1 || true
  fi
}

for attempt in 1 2 3; do
  if launch_with_open; then
    exit 0
  fi

  if [[ "$attempt" -lt 3 ]]; then
    register_app
    sleep 0.5
  fi
done

echo "open could not launch $APP_PATH. Reinstalling and retrying once..." >&2
APP_PATH="$("$ROOT_DIR/scripts/install_app.sh" "$BUILD_CONFIGURATION")"
register_app
sleep 0.5
launch_with_open
