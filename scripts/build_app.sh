#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_CONFIGURATION="${1:-debug}"
CODE_SIGN_IDENTITY="${CODE_SIGN_IDENTITY:-}"
ENTITLEMENTS_PATH="$ROOT_DIR/AppBundle/Nwaboi.entitlements"

cd "$ROOT_DIR"

swift build -c "$BUILD_CONFIGURATION" >&2

BINARY_PATH="$(swift build -c "$BUILD_CONFIGURATION" --show-bin-path)/Nwaboi"
RUNNER_BINARY_PATH="$(swift build -c "$BUILD_CONFIGURATION" --show-bin-path)/NwaboiPluginRunner"
APP_DIR="$ROOT_DIR/.build/Nwaboi.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BINARY_PATH" "$MACOS_DIR/Nwaboi"
if [[ -f "$RUNNER_BINARY_PATH" ]]; then
  cp "$RUNNER_BINARY_PATH" "$MACOS_DIR/NwaboiPluginRunner"
fi
cp "$ROOT_DIR/AppBundle/Info.plist" "$CONTENTS_DIR/Info.plist"
if [[ -f "$ROOT_DIR/AppBundle/Nwaboi.icns" ]]; then
  cp "$ROOT_DIR/AppBundle/Nwaboi.icns" "$RESOURCES_DIR/Nwaboi.icns"
fi
cp "$ROOT_DIR/AppBundle/plugin-runner.sb" "$RESOURCES_DIR/plugin-runner.sb"
if [[ -d "$ROOT_DIR/Plugins" ]]; then
  cp -R "$ROOT_DIR/Plugins" "$RESOURCES_DIR/Plugins"
fi
printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

if [[ -z "$CODE_SIGN_IDENTITY" ]]; then
  if [[ "$BUILD_CONFIGURATION" == "release" ]]; then
    CODE_SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F '"' '/Developer ID Application/ { print $2; exit }')"
  fi

  if [[ -z "$CODE_SIGN_IDENTITY" ]]; then
    CODE_SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F '"' '/Apple Development/ { print $2; exit }')"
  fi
fi

if [[ -n "$CODE_SIGN_IDENTITY" ]]; then
  SIGN_ARGS=(--force --deep --sign "$CODE_SIGN_IDENTITY" --entitlements "$ENTITLEMENTS_PATH")
  if [[ "$BUILD_CONFIGURATION" == "release" ]]; then
    SIGN_ARGS+=(--options runtime)
  fi
  codesign "${SIGN_ARGS[@]}" "$APP_DIR" >&2
else
  echo "warning: no Apple Development signing identity found; using ad-hoc signing. Accessibility grants may reset after rebuilds." >&2
  codesign --force --deep --sign - --entitlements "$ENTITLEMENTS_PATH" "$APP_DIR" >&2
fi

echo "$APP_DIR"
