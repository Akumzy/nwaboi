#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "${NWABOI_BUILD_LOCKED:-false}" != "true" ]]; then
  export NWABOI_BUILD_LOCKED=true
  exec "$ROOT_DIR/scripts/with_build_lock.sh" "$ROOT_DIR" "$0" "$@"
fi

BUILD_CONFIGURATION="${1:-release}"
INSTALL_DIR="${NWABOI_INSTALL_DIR:-$HOME/Applications}"

APP_PATH="$("$ROOT_DIR/scripts/build_app.sh" "$BUILD_CONFIGURATION")"
DEST_PATH="$INSTALL_DIR/Nwaboi.app"

mkdir -p "$INSTALL_DIR"
rm -rf "$DEST_PATH"
ditto "$APP_PATH" "$DEST_PATH"

codesign --verify --deep --strict "$DEST_PATH"

echo "$DEST_PATH"
