#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$ROOT_DIR"

echo "==> Swift toolchain"
swift --version

echo "==> Tests"
swift test

echo "==> Plugin runner sandbox"
"$ROOT_DIR/scripts/test_plugin_runner_sandboxed.sh" >/dev/null
"$ROOT_DIR/scripts/test_plugin_runner_sandbox_policy.sh" >/dev/null

echo "==> Support intake"
"$ROOT_DIR/scripts/test_support_intake.sh" >/dev/null

echo "==> Build app bundle"
APP_PATH="$("$ROOT_DIR/scripts/build_app.sh" debug)"

echo "==> Verify code signature"
codesign --verify --deep --strict "$APP_PATH"
codesign -d --entitlements :- "$APP_PATH" >/dev/null 2>&1

echo "Verified $APP_PATH"
