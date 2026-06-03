#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PORT="${NWABOI_SUPPORT_INTAKE_TEST_PORT:-8765}"
TMP_DIR="$(mktemp -d)"
SERVER_LOG="$TMP_DIR/server.log"
STORAGE_DIR="$TMP_DIR/uploads"
ARCHIVE_SOURCE="$TMP_DIR/Nwaboi Support Test"
ARCHIVE_PATH="$TMP_DIR/Nwaboi Support Test.zip"

cleanup() {
  if [[ -n "${SERVER_PID:-}" ]]; then
    kill "$SERVER_PID" >/dev/null 2>&1 || true
    wait "$SERVER_PID" >/dev/null 2>&1 || true
  fi
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

mkdir -p "$ARCHIVE_SOURCE"
printf '{"includedFiles":["diagnostics-log.jsonl"]}\n' > "$ARCHIVE_SOURCE/manifest.json"
printf '{"event":"test"}\n' > "$ARCHIVE_SOURCE/diagnostics-log.jsonl"
ditto -c -k --norsrc --keepParent "$ARCHIVE_SOURCE" "$ARCHIVE_PATH"

python3 "$ROOT_DIR/support/intake_server.py" \
  --host 127.0.0.1 \
  --port "$PORT" \
  --storage-dir "$STORAGE_DIR" \
  --quiet > "$SERVER_LOG" 2>&1 &
SERVER_PID="$!"

for _ in {1..50}; do
  if curl -sS -o /dev/null "http://127.0.0.1:$PORT/not-found" >/dev/null 2>&1; then
    break
  fi
  if ! kill -0 "$SERVER_PID" >/dev/null 2>&1; then
    echo "Support intake server exited early." >&2
    cat "$SERVER_LOG" >&2
    exit 1
  fi
  sleep 0.1
done

response="$(
  curl -fsS \
    -X POST \
    -H "Content-Type: application/zip" \
    -H "X-Nwaboi-Support-Archive: Nwaboi Support Test.zip" \
    --data-binary "@$ARCHIVE_PATH" \
    "http://127.0.0.1:$PORT/nwaboi/support"
)"

ticket="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["ticket"])' <<< "$response")"
test -n "$ticket"
test -f "$STORAGE_DIR/$ticket/Nwaboi Support Test.zip"
test -f "$STORAGE_DIR/$ticket/metadata.json"

python3 - "$STORAGE_DIR/$ticket/metadata.json" <<'PY'
import json
import sys

with open(sys.argv[1], "r", encoding="utf-8") as handle:
    metadata = json.load(handle)

assert metadata["archiveName"] == "Nwaboi Support Test.zip"
assert metadata["contentType"] == "application/zip"
assert metadata["sizeBytes"] > 0
assert len(metadata["sha256"]) == 64
PY

echo "Support intake accepted and stored ticket $ticket."
