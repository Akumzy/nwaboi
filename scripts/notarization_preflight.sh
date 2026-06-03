#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_PATH="${NWABOI_APP_PATH:-$ROOT_DIR/.build/Nwaboi.app}"
ZIP_PATH="${NWABOI_ZIP_PATH:-$ROOT_DIR/.build/dist/Nwaboi.zip}"
PROFILE="${NWABOI_NOTARY_PROFILE:-}"
KEY="${NWABOI_NOTARY_KEY:-}"
KEY_ID="${NWABOI_NOTARY_KEY_ID:-}"
ISSUER="${NWABOI_NOTARY_ISSUER:-}"

echo "==> Build release package"
ZIP_PATH="$("$ROOT_DIR/scripts/package_release.sh")"
APP_PATH="$ROOT_DIR/.build/Nwaboi.app"

echo "==> Verify release artifact exists"
test -d "$APP_PATH"
test -f "$ZIP_PATH"

echo "==> Verify Developer ID signing"
SIGNATURE_DETAILS="$(codesign -dv --verbose=4 "$APP_PATH" 2>&1)"
printf '%s\n' "$SIGNATURE_DETAILS" | grep -q "flags=.*runtime" || {
  echo "Hardened Runtime flag is missing." >&2
  printf '%s\n' "$SIGNATURE_DETAILS" >&2
  exit 1
}

if ! printf '%s\n' "$SIGNATURE_DETAILS" | grep -q "Authority=Developer ID Application:"; then
  echo "Release is not signed with a Developer ID Application certificate." >&2
  echo "Install a Developer ID Application certificate or set CODE_SIGN_IDENTITY to one before public distribution." >&2
  printf '%s\n' "$SIGNATURE_DETAILS" >&2
  exit 1
fi

echo "==> Verify notarytool"
xcrun notarytool --version >/dev/null

echo "==> Verify notarization credentials"
if [[ -n "$PROFILE" ]]; then
  xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null
elif [[ -n "$KEY" && -n "$KEY_ID" && -n "$ISSUER" ]]; then
  test -f "$KEY"
  xcrun notarytool history --key "$KEY" --key-id "$KEY_ID" --issuer "$ISSUER" >/dev/null
else
  echo "No notarization credentials configured." >&2
  echo "Set NWABOI_NOTARY_PROFILE, or set NWABOI_NOTARY_KEY, NWABOI_NOTARY_KEY_ID, and NWABOI_NOTARY_ISSUER." >&2
  exit 1
fi

echo "Notarization preflight passed for $ZIP_PATH"
