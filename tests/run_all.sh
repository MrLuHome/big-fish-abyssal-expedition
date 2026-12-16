#!/bin/bash
# Runs the complete automated suite headless. Each test gets an isolated HOME
# so user:// save files do not collide. Usage: bash tests/run_all.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$ROOT" || exit 1
for pair in "core:test_core.tscn" "flow:test_flow.tscn" "content:test_content.tscn"; do
  id="${pair%%:*}"; scene="${pair#*:}"
  home="$ROOT/.runtime_home_$id"
  mkdir -p "$home" tests/artifacts
  echo "=== $id ==="
  HOME="$home" "$GODOT" --headless --path "$ROOT" "res://tests/$scene" > "tests/artifacts/$id.log" 2>&1
  code=$?
  grep -E 'RESULT|^FAIL' "tests/artifacts/$id.log" | tail -20
  echo "exit=$code"
  if [ "$code" -ne 0 ]; then echo "SUITE_FAILED at $id"; exit "$code"; fi
done
echo "SUITE_OK"
