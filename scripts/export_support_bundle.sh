#!/usr/bin/env bash
set -euo pipefail

APP_SUPPORT="$HOME/Library/Application Support/Nwaboi"
CRASH_DIR="$HOME/Library/Logs/DiagnosticReports"
OUTPUT_BASE="${NWABOI_SUPPORT_OUTPUT_DIR:-$HOME/Desktop}"
STAMP="$(date -u '+%Y-%m-%d %H-%M-%S')"
BUNDLE_DIR="$OUTPUT_BASE/Nwaboi Support $STAMP"
HOME_PATTERN="$(printf '%s\n' "$HOME" | sed 's/[.[\*^$()+?{}|\\]/\\&/g')"

mkdir -p "$BUNDLE_DIR"

redact_file() {
  local source="$1"
  local destination="$2"
  mkdir -p "$(dirname "$destination")"
  perl \
    -pe "s#$HOME_PATTERN#~#g; s/sk-[A-Za-z0-9_\\-]{12,}/[redacted-api-key]/g; s/[A-Z0-9._%+\\-]+@[A-Z0-9.\\-]+\\.[A-Z]{2,}/[redacted-email]/gi; s/(Bearer)\\s+[A-Za-z0-9._\\-]{12,}/\\1 [redacted]/gi" \
    "$source" > "$destination"
}

copied=()
skipped=()
safe_files=(
  "diagnostics-log.jsonl"
  "session-health.json"
  "state.json"
  "plugin-approvals.json"
  "trusted-plugin-publishers.json"
  "audit-log.jsonl"
)

for file_name in "${safe_files[@]}"; do
  if [[ -f "$APP_SUPPORT/$file_name" ]]; then
    redact_file "$APP_SUPPORT/$file_name" "$BUNDLE_DIR/$file_name"
    copied+=("$file_name")
  else
    skipped+=("$file_name")
  fi
done

if [[ -d "$CRASH_DIR" ]]; then
  while IFS= read -r crash_file; do
    [[ -z "$crash_file" ]] && continue
    file_name="$(basename "$crash_file")"
    redact_file "$crash_file" "$BUNDLE_DIR/crash-reports/$file_name"
    copied+=("crash-reports/$file_name")
  done < <(find "$CRASH_DIR" -maxdepth 1 -type f \( -name 'Nwaboi*.crash' -o -name 'Nwaboi*.ips' -o -name 'Nwaboi*.diag' \) -print0 2>/dev/null | xargs -0 ls -t 2>/dev/null | head -n 5)
fi

{
  printf '{\n'
  printf '  "createdAt": "%s",\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  printf '  "note": "Profile fields, API keys, screenshots, prompts, responses, and Keychain items are not included.",\n'
  printf '  "includedFiles": ['
  for index in "${!copied[@]}"; do
    [[ "$index" -gt 0 ]] && printf ', '
    printf '"%s"' "${copied[$index]}"
  done
  printf '],\n'
  printf '  "skippedFiles": ['
  for index in "${!skipped[@]}"; do
    [[ "$index" -gt 0 ]] && printf ', '
    printf '"%s"' "${skipped[$index]}"
  done
  printf ']\n'
  printf '}\n'
} > "$BUNDLE_DIR/manifest.json"

echo "$BUNDLE_DIR"
