#!/usr/bin/env bash
# validate-snapshot.sh: structure and reference checks for Reacause snapshot records.

_validate() { bash "$SB/.claude/tdd/reacause/validate-snapshot.sh" "$1" 2>&1 || true; }
# _add_use <file> <bullet text>: append a bullet under "## Uses".
_add_use() {
  awk -v b="$2" '{print} $0=="## Uses"{print b}' "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}
# _sed <file> <sed-args...>: portable in-place sed (GNU and BSD).
_sed() { local f="$1"; shift; sed "$@" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; }
_snap() { echo "$SB/docs/reacause/$1/$2-snapshot-${3:-backend}.md"; }

test_valid_snapshot_passes() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  assert_exit 0 bash "$SB/.claude/tdd/reacause/validate-snapshot.sh" "$SB/docs/reacause/t1/01-snapshot-backend.md"
}

test_missing_section_is_reported() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _sed "$f" '/^## Observed$/d'
  local out; out="$(_validate "$f")"
  assert_contains "$out" "INVALID: missing section ## Observed"
  assert_exit 1 bash "$SB/.claude/tdd/reacause/validate-snapshot.sh" "$f"
}

test_observed_without_source_fails() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _sed "$f" 's/^- \[source: [^]]*\] /- x happened /'
  grep -q '^- x happened' "$f"
  assert_contains "$(_validate "$f")" "INVALID: Observed line without [source: ...]"
}

test_assumed_without_verify_fails() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _sed "$f" 's/ (verify: [^)]*)$//'
  assert_contains "$(_validate "$f")" "INVALID: Assumed line without (verify: ...)"
}

test_unknown_header_type_fails() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _sed "$f" 's/^Type: snapshot$/Type: note/'
  assert_contains "$(_validate "$f")" "INVALID: Type must be snapshot"
}

test_uses_unknown_snapshot_fails() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _add_use "$f" '- t1/09 — x'
  assert_contains "$(_validate "$f")" "INVALID: Uses entry not found: t1/09"
}

test_uses_existing_snapshot_passes() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1; make_snapshot t1 02 2
  local f; f="$(_snap t1 02)"
  _add_use "$f" '- t1/01 — x'
  assert_exit 0 bash "$SB/.claude/tdd/reacause/validate-snapshot.sh" "$f"
}

test_uses_source_of_truth_must_exist() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _add_use "$f" '- source-of-truth: docs/missing.md — x'
  assert_contains "$(_validate "$f")" "INVALID: Uses source-of-truth not found: docs/missing.md"
  mkdir -p "$SB/docs"; echo ok > "$SB/docs/business-rules.md"
  _sed "$f" '/docs\/missing.md/d'; _add_use "$f" '- source-of-truth: docs/business-rules.md — x'
  assert_exit 0 bash "$SB/.claude/tdd/reacause/validate-snapshot.sh" "$f"
}

test_each_problem_gets_its_own_line() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _sed "$f" 's/^Type: snapshot$/Type: note/; /^## Decision$/,/^Keep the early return\.$/d'
  local out; out="$(_validate "$f")"
  assert_contains "$out" "INVALID: Type must be snapshot"
  assert_contains "$out" "INVALID: missing section ## Decision"
  assert_eq 2 "$(printf '%s\n' "$out" | grep -c '^INVALID:')"
}

test_bad_strict_task_and_missing_file_fail() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _sed "$f" 's/^Strict: .*/Strict: maybe/'
  assert_contains "$(_validate "$f")" "INVALID: Strict must be yes or no"
  assert_contains "$(_validate "$SB/nope.md")" "INVALID: file not found"
  assert_exit 1 bash "$SB/.claude/tdd/reacause/validate-snapshot.sh" "$SB/nope.md"
}

test_section_order_is_enforced() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  # swap Cause and Reason headings
  _sed "$f" 's/^## Cause$/## TMP/; s/^## Reason$/## Cause/; s/^## TMP$/## Reason/'
  assert_contains "$(_validate "$f")" "INVALID: section out of order"
}

test_template_installed_and_has_all_sections() {
  local t="$KIT_SKILL_DIR/assets/templates/docs/reacause/snapshot.template.md"
  assert_file "$t"
  local s
  for s in "Cause" "Reason" "Way of thinking" "Observed" "Assumed" "Decision" "Next step needs" "Uses" "Conflicts"; do
    grep -q "^## $s\$" "$t" || { echo "template missing ## $s"; return 1; }
  done
}

test_dot_task_ids_are_rejected() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _sed "$f" 's/^Task: t1$/Task: ../'
  assert_contains "$(_validate "$f")" "INVALID: Task must match"
  _sed "$f" 's/^Task: \.\.$/Task: ./'
  assert_contains "$(_validate "$f")" "INVALID: Task must match"
}

test_uses_dotdot_task_is_rejected() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  # a file that a ../01 ref would resolve to if the guard were missing
  make_snapshot t1 02 2
  : > "$SB/docs/01-snapshot-escape.md"
  local f; f="$(_snap t1 02)"
  _add_use "$f" '- ../01 — x'
  assert_contains "$(_validate "$f")" "INVALID: Uses entry not found: ../01"
  assert_exit 1 bash "$SB/.claude/tdd/reacause/validate-snapshot.sh" "$f"
}

test_uses_source_of_truth_dotdot_is_rejected() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  echo outside > "$SB/../kit-outside-$$.md"
  _add_use "$f" "- source-of-truth: ../kit-outside-$$.md — x"
  local out; out="$(_validate "$f")"
  rm -f "$SB/../kit-outside-$$.md"
  assert_contains "$out" "INVALID: Uses source-of-truth not found: ../kit-outside-$$.md"
}

test_uses_malformed_line_is_reported() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  local f; f="$(_snap t1 01)"
  _add_use "$f" 'just some prose'
  assert_contains "$(_validate "$f")" "INVALID: Uses line malformed"
  assert_exit 1 bash "$SB/.claude/tdd/reacause/validate-snapshot.sh" "$f"
}
