#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNNER_PATH="$(swift build -c debug --show-bin-path)/NwaboiPluginRunner"

swift build -c debug --product NwaboiPluginRunner >/dev/null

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

"$RUNNER_PATH" < "$REQUEST"
