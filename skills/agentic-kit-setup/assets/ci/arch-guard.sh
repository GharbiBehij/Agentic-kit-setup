#!/usr/bin/env bash
# CI: architecture source-of-truth files may change only together with a new, Accepted ADR.
# Usage: bash ci/arch-guard.sh origin/main
set -euo pipefail
base="${1:-origin/main}"
# shellcheck source=/dev/null
source .claude/tdd/config.sh   # same PROTECTED_REGEX as the local hooks

changed="$(git diff --name-only "$base"...HEAD)"
protected="$(grep -E "$PROTECTED_REGEX" <<<"$changed" || true)"
[ -z "$protected" ] && { echo "arch-guard: no architecture files changed."; exit 0; }

new_adrs="$(git diff --name-only --diff-filter=A "$base"...HEAD | grep -E '^docs/adr/[0-9]{3,}-.+\.md$' || true)"
if [ -z "$new_adrs" ]; then
  echo "arch-guard: architecture files changed without a new ADR:"; echo "$protected"; exit 1
fi
for adr in $new_adrs; do
  grep -Eq '^Status:[[:space:]]*Accepted' "$adr" && { echo "arch-guard: covered by $adr"; exit 0; }
done
echo "arch-guard: new ADR(s) found but none is 'Status: Accepted':"; echo "$new_adrs"; exit 1
