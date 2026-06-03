#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_PATH="${NWABOI_READINESS_REPORT:-$ROOT_DIR/.build/production-readiness.json}"
APP_PATH="$ROOT_DIR/.build/Nwaboi.app"
ZIP_PATH="$ROOT_DIR/.build/dist/Nwaboi.zip"
PROFILE="${NWABOI_NOTARY_PROFILE:-}"
KEY="${NWABOI_NOTARY_KEY:-}"
KEY_ID="${NWABOI_NOTARY_KEY_ID:-}"
ISSUER="${NWABOI_NOTARY_ISSUER:-}"
SUPPORT_ENDPOINT="${NWABOI_SUPPORT_UPLOAD_ENDPOINT:-}"

mkdir -p "$(dirname "$REPORT_PATH")"

json_escape() {
  python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))'
}

gate_names=()
gate_statuses=()
gate_details=()

add_gate() {
  gate_names+=("$1")
  gate_statuses+=("$2")
  gate_details+=("$3")
}

run_gate() {
  local name="$1"
  shift
  local output
  set +e
  output="$("$@" 2>&1)"
  local status=$?
  set -e
  if [[ "$status" -eq 0 ]]; then
    add_gate "$name" "pass" "${output:-ok}"
  else
    add_gate "$name" "fail" "$output"
  fi
}

echo "==> Tests and sandbox checks"
run_gate "verify" "$ROOT_DIR/scripts/verify.sh"

echo "==> Installed app smoke test"
run_gate "smoke" "$ROOT_DIR/scripts/smoke_test_app.sh"

echo "==> Release package"
run_gate "release_package" "$ROOT_DIR/scripts/package_release.sh"

echo "==> Support intake service"
run_gate "support_intake_local" "$ROOT_DIR/scripts/test_support_intake.sh"

if [[ -d "$APP_PATH" && -f "$ZIP_PATH" ]]; then
  SIGNATURE_DETAILS="$(codesign -dv --verbose=4 "$APP_PATH" 2>&1 || true)"
  if printf '%s\n' "$SIGNATURE_DETAILS" | grep -q "flags=.*runtime"; then
    add_gate "hardened_runtime" "pass" "Hardened Runtime flag present."
  else
    add_gate "hardened_runtime" "fail" "Hardened Runtime flag missing."
  fi

  if printf '%s\n' "$SIGNATURE_DETAILS" | grep -q "Authority=Developer ID Application:"; then
    add_gate "developer_id_signature" "pass" "Signed with Developer ID Application."
  else
    add_gate "developer_id_signature" "fail" "Release is not signed with a Developer ID Application certificate."
  fi
else
  add_gate "hardened_runtime" "fail" "Release app or zip is missing."
  add_gate "developer_id_signature" "fail" "Release app or zip is missing."
fi

if xcrun notarytool --version >/dev/null 2>&1; then
  add_gate "notarytool" "pass" "notarytool is available."
else
  add_gate "notarytool" "fail" "xcrun notarytool is not available."
fi

if [[ -x "$ROOT_DIR/scripts/notarize_release.sh" ]]; then
  add_gate "notarize_release_script" "pass" "notarize_release.sh is executable."
else
  add_gate "notarize_release_script" "fail" "notarize_release.sh is missing or not executable."
fi

if [[ -n "$PROFILE" ]]; then
  run_gate "notary_credentials" xcrun notarytool history --keychain-profile "$PROFILE"
elif [[ -n "$KEY" && -n "$KEY_ID" && -n "$ISSUER" ]]; then
  if [[ -f "$KEY" ]]; then
    run_gate "notary_credentials" xcrun notarytool history --key "$KEY" --key-id "$KEY_ID" --issuer "$ISSUER"
  else
    add_gate "notary_credentials" "fail" "NWABOI_NOTARY_KEY does not point to a file."
  fi
else
  add_gate "notary_credentials" "fail" "No notarization credentials configured."
fi

if [[ -z "$SUPPORT_ENDPOINT" ]]; then
  add_gate "support_upload_endpoint" "fail" "NWABOI_SUPPORT_UPLOAD_ENDPOINT is not configured."
elif python3 - "$SUPPORT_ENDPOINT" <<'PY'
import sys
from urllib.parse import urlparse
url = urlparse(sys.argv[1])
if url.scheme != "https" or not url.netloc:
    raise SystemExit(1)
PY
then
  add_gate "support_upload_endpoint" "pass" "Support upload endpoint is configured."
else
  add_gate "support_upload_endpoint" "fail" "Support upload endpoint must be an HTTPS URL for production."
fi

overall="pass"
for status in "${gate_statuses[@]}"; do
  if [[ "$status" != "pass" ]]; then
    overall="fail"
    break
  fi
done

{
  printf '{\n'
  printf '  "generatedAt": '
  printf '%s' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" | json_escape
  printf ',\n'
  printf '  "overall": "%s",\n' "$overall"
  printf '  "gates": [\n'
  for index in "${!gate_names[@]}"; do
    [[ "$index" -gt 0 ]] && printf ',\n'
    printf '    {"name": '
    printf '%s' "${gate_names[$index]}" | json_escape
    printf ', "status": '
    printf '%s' "${gate_statuses[$index]}" | json_escape
    printf ', "details": '
    printf '%s' "${gate_details[$index]}" | json_escape
    printf '}'
  done
  printf '\n  ]\n'
  printf '}\n'
} > "$REPORT_PATH"

echo "Production readiness report: $REPORT_PATH"
cat "$REPORT_PATH"

if [[ "$overall" != "pass" ]]; then
  exit 1
fi
