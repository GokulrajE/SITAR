#!/usr/bin/env bash
# Runs every tests/test_*.gd headless and prints one PASS/FAIL line per test.
#   tools/run_tests.sh            all tests
#   tools/run_tests.sh peg        only tests whose name contains "peg"
GODOT="${GODOT:-/d/Godot_v4.6.2-stable_win64.exe}"
cd "$(dirname "$0")/.." || exit 1
pass=0; fail=0; failed=()
for t in tests/test_*.gd; do
  name=$(basename "$t" .gd)
  [[ -n "$1" && "$name" != *"$1"* ]] && continue
  out=$(timeout 300 "$GODOT" --headless --path . -s "$t" 2>&1)
  code=$?
  if [[ $code -eq 0 ]] && ! grep -qE "^FAIL|SCRIPT ERROR|Parse Error|Assertion failed" <<<"$out"; then
    pass=$((pass+1)); echo "ok    $name"
  else
    fail=$((fail+1)); failed+=("$name"); echo "FAIL  $name"
    grep -E "^FAIL|SCRIPT ERROR|Parse Error|Assertion failed|ERROR:" <<<"$out" | grep -v "leaked\|resources still in use\|RID allocations" | head -4 | sed 's/^/      /'
  fi
done
echo "---- $pass passed, $fail failed ${failed[*]}"
[[ $fail -eq 0 ]]
