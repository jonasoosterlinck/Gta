#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
"$GODOT" --headless --editor --path . --import --quit
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
timeout 150 "$GODOT" --headless --path . -- --smoke-test 2>&1 | tee "$log"
grep -q 'SMOKE PASS' "$log"
if grep -E 'SCRIPT ERROR:|ERROR:' "$log" | grep -vF 'ERROR: Parameter "material" is null.'; then exit 1; fi
