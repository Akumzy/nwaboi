#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE_PATH="$ROOT_DIR/AppBundle/plugin-runner.sb"

if ! command -v sandbox-exec >/dev/null 2>&1; then
  echo "sandbox-exec is not available on this macOS installation." >&2
  exit 1
fi

swift build -c debug --product NwaboiPluginRunner >/dev/null
RUNNER_PATH="$(swift build -c debug --show-bin-path)/NwaboiPluginRunner"
RUNNER_DIR="$(dirname "$RUNNER_PATH")"

REQUEST="$(mktemp)"
trap 'rm -f "$REQUEST"' EXIT

python3 - "$ROOT_DIR/Plugins/form-filler/plugin.json" "$REQUEST" <<'PY'
import json
import sys

with open(sys.argv[1], "r", encoding="utf-8") as handle:
    manifest = json.load(handle)

request = {
    "manifest": manifest,
    "toolName": "apply_form_fill",
    "input": {"planId": "manual-test"},
    "pluginApproved": True,
    "confirmationGranted": True,
    "externalExecutionEnabled": False,
}

with open(sys.argv[2], "w", encoding="utf-8") as handle:
    json.dump(request, handle)
PY

sandbox-exec -f "$PROFILE_PATH" -D "RUNNER_DIR=$RUNNER_DIR" "$RUNNER_PATH" < "$REQUEST"
