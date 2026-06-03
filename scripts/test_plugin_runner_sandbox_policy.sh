#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE_PATH="$ROOT_DIR/AppBundle/plugin-runner.sb"

if ! command -v sandbox-exec >/dev/null 2>&1; then
  echo "sandbox-exec is not available on this macOS installation." >&2
  exit 1
fi

tmpfile="$(mktemp -u)"
if sandbox-exec -f "$PROFILE_PATH" /bin/sh -c "echo denied > '$tmpfile'" >/dev/null 2>&1; then
  echo "Sandbox allowed filesystem writes unexpectedly." >&2
  rm -f "$tmpfile"
  exit 1
fi

if [[ -f "$tmpfile" ]]; then
  echo "Sandbox write test created $tmpfile unexpectedly." >&2
  rm -f "$tmpfile"
  exit 1
fi

if sandbox-exec -f "$PROFILE_PATH" /usr/bin/python3 - <<'PY' >/dev/null 2>&1
import socket
sock = socket.socket()
sock.settimeout(0.2)
sock.connect(("127.0.0.1", 9))
PY
then
  echo "Sandbox allowed network access unexpectedly." >&2
  exit 1
fi

echo "Sandbox policy denied filesystem writes and network access."
