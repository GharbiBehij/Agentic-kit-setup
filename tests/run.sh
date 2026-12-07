#!/usr/bin/env bash
# Minimal test runner: bash tests/run.sh [file-or-dir ...]
# Sources each *.test.sh and runs every function named test_* in its own subshell.
# A test fails on the first failing assertion (set -e inside the subshell).
set -uo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$TESTS_DIR")"
export TESTS_DIR REPO_DIR

targets=("$@"); [ "${#targets[@]}" -eq 0 ] && targets=("$TESTS_DIR")
files=()
for t in "${targets[@]}"; do
  if [ -d "$t" ]; then
    while IFS= read -r f; do files+=("$f"); done < <(find "$t" -name '*.test.sh' -not -path '*/lib/*' | sort)
  else
    files+=("$t")
  fi
done

pass=0; fail=0; failed=()
for f in "${files[@]}"; do
  names="$(bash -c "source '$TESTS_DIR/lib/assert.sh'; source '$TESTS_DIR/lib/sandbox.sh'; source '$f'; declare -F" \
            | awk '{print $3}' | grep '^test_' || true)"
  for name in $names; do
    out="$(
      set -eE
      trap 'echo "aborted: [$BASH_COMMAND] exited $?"' ERR
      source "$TESTS_DIR/lib/assert.sh"
      source "$TESTS_DIR/lib/sandbox.sh"
      trap sandbox_cleanup EXIT
      source "$f"
      "$name"
    )" 2>&1
    code=$?
    if [ "$code" -eq 0 ]; then
      pass=$((pass + 1)); echo "PASS ${f#"$REPO_DIR"/}::$name"
    else
      fail=$((fail + 1)); failed+=("${f#"$REPO_DIR"/}::$name")
      echo "FAIL ${f#"$REPO_DIR"/}::$name"
      [ -n "$out" ] && printf '%s\n' "$out" | sed 's/^/    /'
    fi
  done
done

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
