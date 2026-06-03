#!/usr/bin/env bash
set -euo pipefail

if /usr/bin/osascript -e 'tell application id "com.nwaboi.desktop" to quit' >/dev/null 2>&1; then
  exit 0
fi

if pgrep -x Nwaboi >/dev/null 2>&1; then
  echo "Nwaboi did not respond to a normal quit request. Use pkill -x Nwaboi only when force quit is intended." >&2
  exit 1
fi
