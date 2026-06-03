#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "${NWABOI_BUILD_LOCKED:-false}" != "true" ]]; then
  export NWABOI_BUILD_LOCKED=true
  exec "$ROOT_DIR/scripts/with_build_lock.sh" "$ROOT_DIR" "$0" "$@"
fi

APP_PATH="$("$ROOT_DIR/scripts/build_app.sh" release)"
DIST_DIR="$ROOT_DIR/.build/dist"
ZIP_PATH="$DIST_DIR/Nwaboi.zip"

mkdir -p "$DIST_DIR"
rm -f "$ZIP_PATH"

ditto -c -k --norsrc --keepParent "$APP_PATH" "$ZIP_PATH"
codesign --verify --deep --strict "$APP_PATH"

echo "$ZIP_PATH"
