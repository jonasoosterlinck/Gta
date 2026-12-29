#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
"$GODOT" --headless --editor --path . --import --quit
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
timeout 70 "$GODOT" --headless --path . -- --smoke-test 2>&1 | tee "$log"
grep -q 'SMOKE PASS' "$log"
if grep -Eq 'SCRIPT ERROR:|ERROR:' "$log"; then exit 1; fi
