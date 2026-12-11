#!/usr/bin/env bash
# Reacause audit log, read receipts (log-reads.sh) and snapshot-written events (check-snapshot.sh).

_log() { echo "$SB/.claude/tdd/state/reacause-audit.jsonl"; }
_last() { tail -n 1 "$(_log)"; }
_snap() { echo "docs/reacause/$1/$2-snapshot-${3:-backend}.md"; }
_sed() { local f="$1"; shift; sed "$@" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; }

test_read_of_record_is_logged() {
  sandbox_new; kit task t1 >/dev/null; hook_read docs/reacause/t1/01-snapshot-backend.md >/dev/null
  assert_eq read "$(jq -r .event "$SB/.claude/tdd/state/reacause-audit.jsonl")"
  assert_eq t1 "$(jq -r .task "$SB/.claude/tdd/state/reacause-audit.jsonl")"
}

test_read_log_line_has_step_path_and_epoch_ts() {
  sandbox_new; kit task t1 >/dev/null; hook_read docs/reacause/t1/01-snapshot-backend.md >/dev/null
  assert_eq 1 "$(_last | jq -r .step)" "step defaults to 1"
  assert_eq docs/reacause/t1/01-snapshot-backend.md "$(_last | jq -r .path)"
  assert_eq number "$(_last | jq -r '.ts | type')"
}

test_read_hook_exits_zero() {
  sandbox_new; kit task t1 >/dev/null
  assert_eq 0 "$(hook_read docs/reacause/t1/01-snapshot-backend.md)"
  assert_eq 0 "$(hook_read src/a.ts)"
}

test_read_of_source_file_not_logged() {
  sandbox_new; hook_read src/a.ts >/dev/null
  assert_no_file "$SB/.claude/tdd/state/reacause-audit.jsonl"
}

test_valid_snapshot_write_is_logged() {
  sandbox_new; sandbox_commit; kit task t1 >/dev/null; make_snapshot t1 01 1
  assert_eq 0 "$(hook_post_write "$(_snap t1 01)")"
  assert_eq snapshot_written "$(_last | jq -r .event)"
  assert_eq 1 "$(_last | jq -r .step)"
  assert_eq t1 "$(_last | jq -r .task)"
  assert_eq "$(_snap t1 01)" "$(_last | jq -r .path)"
}

test_snapshot_event_takes_step_from_header() {
  sandbox_new; sandbox_commit; kit task t1 >/dev/null; make_snapshot t1 03 3
  assert_eq 0 "$(hook_post_write "$(_snap t1 03)")"
  assert_eq 3 "$(_last | jq -r .step)" "step comes from the file header, not state"
}

test_invalid_snapshot_write_blocks() {
  sandbox_new; sandbox_commit; make_snapshot t1 01 1
  _sed "$SB/$(_snap t1 01)" '/^## Observed$/d'
  assert_eq 2 "$(hook_post_write "$(_snap t1 01)")"
  assert_contains "$(last_err)" "INVALID"
  assert_contains "$(last_err)" "missing section ## Observed"
  assert_eq snapshot_invalid "$(_last | jq -r .event)"
  assert_eq t1 "$(_last | jq -r .task)"
}

test_non_record_write_is_ignored() {
  sandbox_new
  assert_eq 0 "$(hook_post_write src/a.ts)"
  assert_no_file "$SB/.claude/tdd/state/reacause-audit.jsonl"
}

test_non_snapshot_file_under_reacause_is_ignored() {
  sandbox_new
  assert_eq 0 "$(hook_post_write docs/reacause/t1/notes.md)"
  assert_eq 0 "$(hook_post_write docs/reacause/t1/01-other-backend.md)"
  assert_no_file "$SB/.claude/tdd/state/reacause-audit.jsonl"
}

test_dot_task_directory_is_ignored() {
  sandbox_new; mkdir -p "$SB/docs/reacause/.."
  assert_eq 0 "$(hook_post_write docs/reacause/../01-snapshot-backend.md)"
  assert_no_file "$SB/.claude/tdd/state/reacause-audit.jsonl"
}

test_audit_event_escapes_values_and_appends() {
  sandbox_new
  ( source "$SB/.claude/tdd/lib.sh"; source "$SB/.claude/tdd/reacause/audit.sh"
    audit_event gate_pass 't"1' 2 'a "b" path'
    audit_event gate_block t1 2 )
  assert_eq 2 "$(wc -l < "$(_log)" | tr -d ' ')"
  assert_eq 't"1' "$(head -n 1 "$(_log)" | jq -r .task)"
  assert_eq 'a "b" path' "$(head -n 1 "$(_log)" | jq -r .path)"
  assert_eq gate_block "$(_last | jq -r .event)"
  assert_eq "" "$(_last | jq -r .path)" "path is optional"
}
