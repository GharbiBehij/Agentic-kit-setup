#!/usr/bin/env bash
# Reacause audit report. Human-owned. Read-only: never writes the log or any record.
# Usage: audit-report.sh [task-id]     (all tasks when no id is given)
# Prints exactly five lines and exits 0:
#   gate_coverage: <passed>/<acted> (<pct>% | n/a) no_action=<n>
#   gate_bypass: <n>
#   snapshot_use: <ref>=<count> ...      (or "none")
#   evidence: observed=<n> assumed=<n>
#   unverified: <ref> ...                (or "none")
# Exits 1 with nothing on stdout when the task-id argument is invalid, jq is missing, or the audit log or
# the strict-tasks list exists but cannot be read.
#
# Definitions
#   strict step    a step 2..999999999 (the range kit.sh step accepts) with a step_start event (logged by
#                  kit.sh step) of a task that is on the strict-tasks list now.
#   passed         a strict step with a gate_pass event.
#   bypass         a strict step with a gate_block event and no gate_pass: an edit was attempted and never
#                  cleared the gate in that step (a step still blocked counts until it passes).
#   no_action      a strict step with no gate event: nothing outside docs/reacause/ was edited through the
#                  tools (e.g. an investigation step that only writes its snapshot). Neither passed nor bypass.
#   gate_coverage  passed / (passed + bypass); "n/a" when there is no such step.
#   snapshot_use   counts of "- <task>/<NN> — why" bullets under "## Uses" across the records.
#   evidence       "- " bullets under "## Observed" and under "## Assumed" across the records.
#   unverified     a snapshot with Assumed bullets that no Observed bullet of ANOTHER record of the same
#                  task marks with "(verifies: <task>/<NN>)".
#
# Honest limits: steps are agent-declared. A strict task left with `kit.sh task <other>`, or never stepped,
# shows no steps (n/a); edits made by shell commands leave no gate event (they look like no_action); the
# strict list is read as it is now, not as it was when the steps ran. This measures CLAIMED use (the Uses
# field) and claimed verification, not proof of either. Anything it cannot parse (bad log lines, non-numeric
# or huge steps, odd task ids, records missing sections) is skipped, never guessed at.
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"   # ROOT, STATE_DIR
LOG="$STATE_DIR/reacause-audit.jsonl"
export LC_ALL=C

task="${1:-}"
if [ -n "$task" ]; then
  if ! [[ "$task" =~ ^[A-Za-z0-9._-]+$ ]] || [ "$task" = . ] || [ "$task" = .. ]; then
    echo "usage: audit-report.sh [task-id]   (task id must match ^[A-Za-z0-9._-]+\$)" >&2
    exit 1
  fi
fi

# --- Gate coverage from the audit log. ---
# jq -R 'fromjson?' drops lines that are not JSON. \A..\z, not ^..$: jq's regex treats ^ and $ as line anchors.
# Fail closed: a broken environment (no jq, unreadable log, jq error) must never look like a clean audit.
# A missing log is simply "no events". Corrupt lines inside a readable log are skipped silently.
fail() { echo "audit-report: $1" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || fail "jq is required but was not found; refusing to report."
STRICT_LIST="$STATE_DIR/strict-tasks"
strict=""
if [ -e "$STRICT_LIST" ] || [ -L "$STRICT_LIST" ]; then
  { [ -f "$STRICT_LIST" ] && [ -r "$STRICT_LIST" ]; } || fail "strict-tasks list $STRICT_LIST exists but cannot be read; refusing to report."
  strict="$(cat "$STRICT_LIST")" || fail "could not read the strict-tasks list $STRICT_LIST; refusing to report."
fi
cov=""
if [ -e "$LOG" ] || [ -L "$LOG" ]; then
  { [ -f "$LOG" ] && [ -r "$LOG" ]; } || fail "audit log $LOG exists but cannot be read; refusing to report."
  cov="$(jq -R -r --arg t "$task" '
      fromjson? | select(type == "object")
      | select((.task | type) == "string" and (.task | test("\\A[A-Za-z0-9._-]+\\z")) and .task != "." and .task != ".." and ($t == "" or .task == $t))
      | select(.event == "step_start" or .event == "gate_pass" or .event == "gate_block")
      | select((.step | type) == "number" and .step >= 2 and .step <= 999999999 and .step == (.step | floor))
      | "\(.event)\t\(.task)\t\(.step | tostring)"' "$LOG")" \
    || fail "jq failed while reading $LOG; refusing to report."
fi
# First input: the strict list (one task id per line); second: the events.
read -r acted passed noact < <(awk -F'\t' '
  NR == FNR { if ($0 != "") strict[$0] = 1; next }
  !($2 in strict) { next }
  $1 == "step_start" { s[$2 "\t" $3] = 1 }
  $1 == "gate_pass"  { p[$2 "\t" $3] = 1 }
  $1 == "gate_block" { b[$2 "\t" $3] = 1 }
  END { a = 0; c = 0; n = 0
        for (k in s) { if (k in p) { a++; c++ } else if (k in b) a++; else n++ }
        print a, c, n }' <(printf '%s\n' "$strict") <(printf '%s\n' "$cov"))
acted="${acted:-0}"; passed="${passed:-0}"; noact="${noact:-0}"
if [ "$acted" -eq 0 ]; then pct="n/a"; else pct="$((passed * 100 / acted))%"; fi
echo "gate_coverage: $passed/$acted ($pct) no_action=$noact"
echo "gate_bypass: $((acted - passed))"

# --- Records: docs/reacause/<task>/<NN>-snapshot-<agent>.md ---
declare -A USE=() ASM=() VERBY=()
obs_total=0; asm_total=0
tasks=()
if [ -n "$task" ]; then
  tasks=("$task")
else
  for d in "$ROOT"/docs/reacause/*/; do
    n="${d%/}"; n="${n##*/}"
    [[ "$n" =~ ^[A-Za-z0-9._-]+$ ]] && [ "$n" != . ] && [ "$n" != .. ] && tasks+=("$n")
  done
fi

for t in ${tasks[@]+"${tasks[@]}"}; do
  dir="$ROOT/docs/reacause/$t"
  [ -d "$dir" ] && [ ! -L "$dir" ] || continue
  for f in "$dir"/*; do
    [ -f "$f" ] && [ ! -L "$f" ] && [ -r "$f" ] || continue
    name="${f##*/}"
    [[ "$name" =~ ^([0-9]+)-snapshot-[A-Za-z0-9._-]+\.md$ ]] || continue
    nn="${BASH_REMATCH[1]}"; ref="$t/$nn"
    while IFS=$'\t' read -r kind val; do
      case "$kind" in
        obs) obs_total=$((obs_total + val)) ;;
        asm) asm_total=$((asm_total + val)); [ "$val" -gt 0 ] && ASM[$ref]=1 ;;
        use) [[ "$val" =~ ^([A-Za-z0-9._-]+)/[0-9]+$ ]] && [ "${BASH_REMATCH[1]}" != . ] && [ "${BASH_REMATCH[1]}" != .. ] \
               && USE[$val]=$(( ${USE[$val]:-0} + 1 )) ;;
        # A verifies mark counts only for this task, and never from the record it points at.
        ver) [[ "$val" =~ ^([A-Za-z0-9._-]+)/([0-9]+)$ ]] && [ "${BASH_REMATCH[1]}" = "$t" ] && [ "${BASH_REMATCH[2]}" != "$nn" ] \
               && VERBY[$val]=1 ;;
      esac
    done < <(awk '
      { sub(/\r$/, "") }
      /^## / { sec = substr($0, 4); sub(/[ \t]+$/, "", sec); next }
      sec == "Observed" && /^- / {
        o++; line = $0
        while (match(line, /\(verifies: [^)]*\)/)) {
          inner = substr(line, RSTART + 11, RLENGTH - 12)
          n = split(inner, a, /[ ,]+/)
          for (i = 1; i <= n; i++) if (a[i] ~ /^[A-Za-z0-9._-]+\/[0-9]+$/) print "ver\t" a[i]
          line = substr(line, RSTART + RLENGTH)
        }
        next
      }
      sec == "Assumed" && /^- / { s++; next }
      sec == "Uses" && /^- [A-Za-z0-9._-]+\/[0-9]+ / { r = substr($0, 3); sub(/ .*/, "", r); print "use\t" r }
      END { print "obs\t" o + 0; print "asm\t" s + 0 }
    ' "$f" 2>/dev/null)
  done
done

use_line=""
for k in $(printf '%s\n' ${USE[@]+"${!USE[@]}"} | sort); do use_line="$use_line $k=${USE[$k]}"; done
echo "snapshot_use:${use_line:- none}"
echo "evidence: observed=$obs_total assumed=$asm_total"
unv=""
for k in $(printf '%s\n' ${ASM[@]+"${!ASM[@]}"} | sort); do
  [ -n "${VERBY[$k]:-}" ] || unv="$unv $k"
done
echo "unverified:${unv:- none}"
exit 0
