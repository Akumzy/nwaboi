#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BRAND_DIR="$ROOT_DIR/Brand"
BUILD_DIR="$ROOT_DIR/.build/brand"
ICONSET_DIR="$BUILD_DIR/Nwaboi.iconset"
RSVG_CONVERT="${RSVG_CONVERT:-$(command -v rsvg-convert || true)}"

if [[ -z "$RSVG_CONVERT" ]]; then
  echo "error: rsvg-convert is required to export brand assets." >&2
  echo "Install librsvg or set RSVG_CONVERT to the converter path." >&2
  exit 1
fi

mkdir -p "$BUILD_DIR"

"$RSVG_CONVERT" -w 1200 -h 320 "$BRAND_DIR/nwaboi-logo.svg" -o "$BRAND_DIR/nwaboi-logo.png"
"$RSVG_CONVERT" -w 512 -h 512 "$BRAND_DIR/nwaboi-mark.svg" -o "$BRAND_DIR/nwaboi-mark.png"
"$RSVG_CONVERT" -w 1024 -h 1024 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$BRAND_DIR/nwaboi-app-icon.png"

rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

"$RSVG_CONVERT" -w 16 -h 16 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_16x16.png"
"$RSVG_CONVERT" -w 32 -h 32 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_16x16@2x.png"
"$RSVG_CONVERT" -w 32 -h 32 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_32x32.png"
"$RSVG_CONVERT" -w 64 -h 64 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_32x32@2x.png"
"$RSVG_CONVERT" -w 128 -h 128 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_128x128.png"
"$RSVG_CONVERT" -w 256 -h 256 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_128x128@2x.png"
"$RSVG_CONVERT" -w 256 -h 256 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_256x256.png"
"$RSVG_CONVERT" -w 512 -h 512 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_256x256@2x.png"
"$RSVG_CONVERT" -w 512 -h 512 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_512x512.png"
"$RSVG_CONVERT" -w 1024 -h 1024 "$BRAND_DIR/nwaboi-app-icon.svg" -o "$ICONSET_DIR/icon_512x512@2x.png"

iconutil -c icns "$ICONSET_DIR" -o "$ROOT_DIR/AppBundle/Nwaboi.icns"

echo "Generated brand PNGs and AppBundle/Nwaboi.icns"
