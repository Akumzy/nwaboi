#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE="${NWABOI_NOTARY_PROFILE:-}"
KEY="${NWABOI_NOTARY_KEY:-}"
KEY_ID="${NWABOI_NOTARY_KEY_ID:-}"
ISSUER="${NWABOI_NOTARY_ISSUER:-}"

echo "==> Run notarization preflight"
"$ROOT_DIR/scripts/notarization_preflight.sh"

APP_PATH="$ROOT_DIR/.build/Nwaboi.app"
ZIP_PATH="$ROOT_DIR/.build/dist/Nwaboi.zip"

echo "==> Submit release zip for notarization"
if [[ -n "$PROFILE" ]]; then
  xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$PROFILE" --wait
elif [[ -n "$KEY" && -n "$KEY_ID" && -n "$ISSUER" ]]; then
  xcrun notarytool submit "$ZIP_PATH" --key "$KEY" --key-id "$KEY_ID" --issuer "$ISSUER" --wait
else
  echo "No notarization credentials configured." >&2
  echo "Set NWABOI_NOTARY_PROFILE, or set NWABOI_NOTARY_KEY, NWABOI_NOTARY_KEY_ID, and NWABOI_NOTARY_ISSUER." >&2
  exit 1
fi

echo "==> Staple notarization ticket"
xcrun stapler staple "$APP_PATH"

echo "==> Assess stapled app with Gatekeeper"
spctl --assess --type execute --verbose "$APP_PATH"

echo "==> Rebuild release zip with stapled app"
mkdir -p "$ROOT_DIR/.build/dist"
rm -f "$ZIP_PATH"
ditto -c -k --norsrc --keepParent "$APP_PATH" "$ZIP_PATH"

echo "Notarized and stapled release ready: $ZIP_PATH"
