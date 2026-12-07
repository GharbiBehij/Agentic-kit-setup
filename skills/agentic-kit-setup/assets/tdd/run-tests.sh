#!/usr/bin/env bash
# Run tests through the kit so red/green, attempts and no-progress are recorded.
#   .claude/tdd/run-tests.sh                -> full suite
#   .claude/tdd/run-tests.sh path/to.spec.ts -> partial run (never clears the "dirty" flag)
source "$(dirname "$0")/lib.sh"

scope=full; [ "$#" -gt 0 ] && scope=partial
out="$(mktemp)"
# shellcheck disable=SC2086
( cd "$ROOT" && $TEST_CMD "$@" ) >"$out" 2>&1
code=$?
cat "$out"
echo

if [ "$code" -eq 0 ]; then
  put state green
  put attempts 0
  clr last_sig; clr src_edited; clr cycle_impl
  [ "$scope" = full ] && clr dirty
  echo "[agentic-kit] GREEN ($scope run)."
  [ "$scope" = partial ] && echo "[agentic-kit] Run the full suite before calling the task done."
  rm -f "$out"; exit 0
fi

# Red: classify error vs assertion failure.
if grep -Eq "$ERROR_REGEX" "$out"; then kind=red-error; else kind=red; fi
put state "$kind"

# Failure signature, normalised so timings and counts do not change it.
sig="$(grep -E '✕|✗|×|FAIL|Error|Expected|Received|Assertion|failed' "$out" \
        | sed -E 's/[0-9]+(\.[0-9]+)? ?m?s\b//g; s/[0-9]+/N/g' | sort -u | sha1sum | cut -c1-12)"

attempts="$(get attempts 0)"
if flag src_edited; then
  attempts=$((attempts + 1)); put attempts "$attempts"
  if [ "$sig" = "$(get last_sig)" ]; then
    escalate NO_PROGRESS "The same failure appeared again after a code change (attempt $attempts)."
    clr src_edited; put last_sig "$sig"; rm -f "$out"; exit "$code"
  fi
  if [ "$attempts" -ge "$MAX_ATTEMPTS" ]; then
    escalate BUDGET_EXHAUSTED "Still red after $attempts correction attempts (max $MAX_ATTEMPTS)."
    clr src_edited; put last_sig "$sig"; rm -f "$out"; exit "$code"
  fi
fi
clr src_edited
put last_sig "$sig"

if [ "$kind" = red-error ]; then
  echo "[agentic-kit] RED but it looks like an ERROR (crash, import, typo, type error), not an assertion failure."
  echo "[agentic-kit] If you are in the RED step: fix the test setup (e.g. add a stub) until it fails on an assertion. Production edits stay locked."
else
  echo "[agentic-kit] RED (assertion failure). Correction attempts used: $attempts/$MAX_ATTEMPTS."
fi
rm -f "$out"; exit "$code"
