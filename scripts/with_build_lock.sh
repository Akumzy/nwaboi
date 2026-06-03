#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "usage: with_build_lock.sh ROOT_DIR COMMAND [ARGS...]" >&2
  exit 64
fi

ROOT_DIR="$1"
shift

LOCK_DIR="$ROOT_DIR/.build/nwaboi-build.lock"

while ! mkdir "$LOCK_DIR" 2>/dev/null; do
  sleep 0.2
done

cleanup() {
  rmdir "$LOCK_DIR" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

"$@"
