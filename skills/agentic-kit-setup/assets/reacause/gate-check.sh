#!/usr/bin/env bash
# Strict-task gate. Human-owned.
# Usage: gate-check.sh <task-id> <step>
# Exit 0: allowed (logs gate_pass for a strict task at step >= 2).
# Exit 2: blocked via `block` (logs gate_block). Any doubt about a strict task blocks: never fail open.
#
# For a strict task at step N >= 2:
#   1. the current snapshot of step N-1 exists (highest NN in docs/reacause/<task>/ with "Step: N-1") and
#      passes validate-snapshot.sh (an invalid current record blocks; there is no fallback to an older one);
#   2. it is not stale: its Code-ref is a known commit, its Files list is not empty, every listed file exists
#      at Code-ref, and none changed between Code-ref and state step_head (the commit recorded by
#      kit.sh task/step when step N started; commits made during step N do not make it stale);
#   3. the audit log has a "read" event for its path with ts >= state step_started.
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/audit.sh"

task="${1:-}"; step="${2:-}"
STRICT_LIST="$STATE_DIR/strict-tasks"

deny() { audit_event gate_block "${task:--}" "${step:-0}" "${2:-}"; block "Strict task '$task': $1"; }

# --- Is this task strict? Only a missing list means "no strict tasks". ---
# Every task value, including "-" (no task) and "", goes through the membership check: exit 0 for a
# non-strict task happens only after that check itself succeeded.
[ -e "$STRICT_LIST" ] || exit 0
[ -f "$STRICT_LIST" ] && [ -r "$STRICT_LIST" ] \
  || { audit_event gate_block "$task" "${step:-0}" ""; block "the strict-tasks list ($STRICT_LIST) exists but cannot be read; refusing to guess. Ask the human to fix it."; }
grep -qxF -- "$task" "$STRICT_LIST"; rc=$?
case "$rc" in
  0) ;;                # strict
  1) exit 0 ;;         # not strict
  *) audit_event gate_block "$task" "${step:-0}" ""
     block "could not read the strict-tasks list ($STRICT_LIST); refusing to guess. Ask the human to fix it." ;;
esac

# --- Strict from here on: validate inputs before building any path from them. ---
if ! [[ "$task" =~ ^[A-Za-z0-9._-]+$ ]] || [ "$task" = . ] || [ "$task" = .. ]; then
  deny "invalid task id; refusing to build record paths from it."
fi
# Bounded to 9 digits (as kit.sh step) so arithmetic and comparisons cannot overflow or error.
# The regex forbids leading zeros, so step 1 is exactly "1"; no integer test can error into exit 0.
[[ "$step" =~ ^[1-9][0-9]{0,8}$ ]] || deny "invalid step '$step' in state. Set it with .claude/tdd/kit.sh step <n>."
[ "$step" = 1 ] && exit 0
prev=$((step - 1))

# Header value of a record: first "Key: value" before the first "## " line, trimmed.
header() {
  awk -v k="$1" '
    /^## / { exit }
    { sub(/\r$/, "") }
    index($0, k ":") == 1 { v = substr($0, length(k) + 2); sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v); print v; exit }
  ' "$2" 2>/dev/null
}

# --- 1. Current snapshot of step N-1. ---
dir="$ROOT/docs/reacause/$task"
best=""; best_nn=-1
if [ -d "$dir" ]; then
  for f in "$dir"/*; do
    [ -f "$f" ] || continue
    name="${f##*/}"
    [[ "$name" =~ ^([0-9]+)-snapshot-[A-Za-z0-9._-]+\.md$ ]] || continue
    nn_raw="${BASH_REMATCH[1]}"
    [ "$(header Step "$f")" = "$prev" ] || continue
    # A record number too long to compare safely could hide the current snapshot: block, do not skip.
    [ "${#nn_raw}" -le 9 ] || deny "record ${f##*/} has a record number longer than 9 digits; cannot tell which snapshot is current." "$(relpath "$f")"
    nn=$((10#$nn_raw))
    if ! [ "$nn" -le "$best_nn" ] 2>/dev/null; then best="$f"; best_nn="$nn"; fi
  done
fi
[ -n "$best" ] || deny "no snapshot for step $prev. Write docs/reacause/$task/<NN>-snapshot-<agent>.md (Step: $prev) before acting on step $step."
rel="$(relpath "$best")"
# The gate reads only a few headers; the record must still be one the validator accepts.
if ! verr="$(bash "$(dirname "${BASH_SOURCE[0]}")/validate-snapshot.sh" "$best" 2>&1)"; then
  deny "$rel is not a valid snapshot ($(printf '%s' "$verr" | head -n 1)). Write a new valid snapshot for step $prev that supersedes it." "$rel"
fi

# --- 2. Staleness: live code at the start of this step beats the snapshot. ---
head="$(get step_head)"
if ! [[ "$head" =~ ^[0-9a-f]{7,64}$ ]] || ! git -C "$ROOT" cat-file -e "$head^{commit}" 2>/dev/null; then
  deny "no valid start commit recorded for step $step (state step_head '${head:-<none>}'). Run .claude/tdd/kit.sh step $step." "$rel"
fi
ref="$(header Code-ref "$best")"
if ! [[ "$ref" =~ ^[0-9a-f]{7,64}$ ]] || ! git -C "$ROOT" cat-file -e "$ref^{commit}" 2>/dev/null; then
  deny "$rel is stale: its Code-ref '${ref:-<none>}' is not a known commit. Re-read the code and write a new snapshot for step $prev." "$rel"
fi
files=()
IFS=',' read -r -a raw <<<"$(header Files "$best")"
for f in ${raw[@]+"${raw[@]}"}; do
  f="${f#"${f%%[![:space:]]*}"}"; f="${f%"${f##*[![:space:]]}"}"
  [ -n "$f" ] && files+=("$f")
done
[ "${#files[@]}" -gt 0 ] || deny "$rel is stale: it lists no Files, so it cannot be checked for staleness. Write a new snapshot for step $prev." "$rel"
# A listed file must exist at Code-ref, or the diff below is vacuously clean (deletions since are caught by the diff).
for f in "${files[@]}"; do
  if [[ "$f" == *[[:cntrl:]]* ]] || ! git -C "$ROOT" cat-file -e "$ref:$f" 2>/dev/null; then
    deny "$rel is stale: listed file '$f' does not exist at Code-ref $ref. Re-read the code and write a new snapshot for step $prev." "$rel"
  fi
done
git -C "$ROOT" --literal-pathspecs diff --quiet "$ref" "$head" -- "${files[@]}" 2>/dev/null; rc=$?
if [ "$rc" -ne 0 ]; then
  if [ "$rc" -eq 1 ]; then why="its Files changed between Code-ref $ref and the start of step $step ($head)"; else why="git could not compare Code-ref $ref with the start of step $step ($head)"; fi
  deny "$rel is stale: $why. Re-read the code and write a new snapshot for step $prev (if its Code-ref is a commit made after step $step started, run .claude/tdd/kit.sh step $step again, then re-read it)." "$rel"
fi

# --- 3. Read receipt since this step started. ---
started="$(get step_started)"
[[ "$started" =~ ^[0-9]{1,12}$ ]] || deny "no valid step start time recorded. Run .claude/tdd/kit.sh step $step." "$rel"
found=""
if [ -f "$AUDIT_LOG" ]; then
  found="$(jq -R -r --arg p "$rel" --argjson s "$started" \
    'fromjson? | select(type == "object" and .event == "read" and .path == $p and ((.ts | numbers) >= $s)) | "y"' \
    "$AUDIT_LOG" 2>/dev/null | head -n 1)"
fi
[ "$found" = y ] || deny "Read $rel before acting on step $step (the audit log has no matching read event for it since step $step started; if you did read it, the read receipt was not recorded)." "$rel"

audit_event gate_pass "$task" "$step" "$rel"
exit 0
