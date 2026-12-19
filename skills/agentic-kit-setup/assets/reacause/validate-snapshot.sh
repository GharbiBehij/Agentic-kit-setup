#!/usr/bin/env bash
# Validate one Reacause snapshot record.
# Usage: validate-snapshot.sh <file>
# Exit 0 if valid; exit 1 printing one "INVALID: <reason>" line per problem.
#
# Records live at docs/reacause/<task-id>/<NN>-snapshot-<agent>.md (append-only, one per step).
set -uo pipefail

# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"   # ROOT

FILE="${1:-}"
ERRS=()
bad() { ERRS+=("INVALID: $1"); }
finish() {
  if [ "${#ERRS[@]}" -eq 0 ]; then exit 0; fi
  printf '%s\n' "${ERRS[@]}"
  exit 1
}

[ -n "$FILE" ] && [ -f "$FILE" ] || { bad "file not found: ${FILE:-<none>}"; finish; }

HEADERS=(Type Task Step Agent Date Strict Code-ref Files Supersedes)
SECTIONS=("Cause" "Reason" "Way of thinking" "Observed" "Assumed" "Decision" "Next step needs" "Uses" "Conflicts")

declare -A HDR=() SEEN=()
cur=""; lineno=0; last_pos=-1; out_of_order=0
ID_RE='^[A-Za-z0-9._-]+$'
OBS_RE='^- \[source: [^]]+\] .+'
ASM_RE='^- .+ \(verify: .+\)$'
SOT_RE='^- source-of-truth: ([^ ]+) — .+'
USE_RE='^- ([A-Za-z0-9._-]+)/([0-9]+) — .+'

# Task ids "." and ".." match ID_RE but would escape docs/reacause/<task>/.
is_dot() { [ "$1" = "." ] || [ "$1" = ".." ]; }

section_pos() {
  local i
  for i in "${!SECTIONS[@]}"; do [ "${SECTIONS[$i]}" = "$1" ] && { echo "$i"; return; }; done
  echo -1
}

while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"; line="${line%"${line##*[![:space:]]}"}"
  lineno=$((lineno + 1))

  if [[ "$line" == "## "* ]]; then
    cur="${line#\#\# }"
    pos="$(section_pos "$cur")"
    if [ "$pos" -ge 0 ]; then
      [ -n "${SEEN[$cur]:-}" ] && bad "duplicate section ## $cur"
      SEEN[$cur]=1
      if [ "$pos" -lt "$last_pos" ] && [ "$out_of_order" -eq 0 ]; then
        bad "section out of order: ## $cur"; out_of_order=1
      fi
      [ "$pos" -gt "$last_pos" ] && last_pos="$pos"
    fi
    continue
  fi

  [ -z "$line" ] && continue

  if [ -z "$cur" ]; then
    if [[ "$line" =~ ^([A-Za-z-]+):[[:space:]]*(.*)$ ]]; then
      HDR[${BASH_REMATCH[1]}]="${BASH_REMATCH[2]}"
    fi
    continue
  fi

  case "$cur" in
    Observed)
      [[ "$line" =~ $OBS_RE ]] || bad "Observed line without [source: ...]: $line" ;;
    Assumed)
      [[ "$line" =~ $ASM_RE ]] || bad "Assumed line without (verify: ...): $line" ;;
    Uses)
      if [[ "$line" =~ $SOT_RE ]]; then
        p="${BASH_REMATCH[1]}"
        case "/$p/" in */../*) bad "Uses source-of-truth not found: $p"; continue ;; esac
        [ -e "$ROOT/$p" ] || bad "Uses source-of-truth not found: $p"
      elif [[ "$line" =~ $USE_RE ]]; then
        t="${BASH_REMATCH[1]}"; n="${BASH_REMATCH[2]}"
        found=0
        is_dot "$t" && { bad "Uses entry not found: $t/$n"; continue; }
        for g in "$ROOT/docs/reacause/$t/$n"-snapshot-*.md; do [ -f "$g" ] && found=1; done
        [ "$found" -eq 1 ] || bad "Uses entry not found: $t/$n"
      else
        bad "Uses line malformed: $line"
      fi ;;
  esac
done < "$FILE"

# Header checks
for h in "${HEADERS[@]}"; do
  [ -n "${HDR[$h]:-}" ] || bad "missing header $h"
done
[ -z "${HDR[Type]:-}" ] || [ "${HDR[Type]}" = "snapshot" ] || bad "Type must be snapshot"
[ -z "${HDR[Task]:-}" ] || { [[ "${HDR[Task]}" =~ $ID_RE ]] && ! is_dot "${HDR[Task]}"; } || bad "Task must match ^[A-Za-z0-9._-]+\$ and not be . or .."
case "${HDR[Strict]:-yes}" in yes|no) ;; *) bad "Strict must be yes or no" ;; esac
[ -z "${HDR[Code-ref]:-}" ] || [[ "${HDR[Code-ref]}" =~ ^[0-9a-f]{7,40}$ ]] || bad "Code-ref must be a git sha"
[ -z "${HDR[Supersedes]:-}" ] || [ "${HDR[Supersedes]}" = "none" ] || [[ "${HDR[Supersedes]}" =~ ^[0-9]+$ ]] || bad "Supersedes must be NN or none"

# Required sections
for s in "${SECTIONS[@]}"; do
  [ -n "${SEEN[$s]:-}" ] || bad "missing section ## $s"
done

finish
