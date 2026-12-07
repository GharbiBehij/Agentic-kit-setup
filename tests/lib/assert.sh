#!/usr/bin/env bash
# Assertions: each prints a reason and returns 1 on failure.

assert_eq() {
  if [ "$1" != "$2" ]; then
    echo "assert_eq failed${3:+ ($3)}: expected [$1] got [$2]"; return 1
  fi
}

# assert_exit <expected-code> <cmd...>
assert_exit() {
  local expected="$1"; shift
  local code=0
  "$@" >/dev/null 2>&1 || code=$?
  if [ "$code" != "$expected" ]; then
    echo "assert_exit failed: expected exit $expected, got $code for: $*"; return 1
  fi
}

assert_contains() {
  case "$1" in
    *"$2"*) return 0 ;;
    *) echo "assert_contains failed${3:+ ($3)}: [$2] not found in [$1]"; return 1 ;;
  esac
}

assert_not_contains() {
  case "$1" in
    *"$2"*) echo "assert_not_contains failed${3:+ ($3)}: [$2] found in [$1]"; return 1 ;;
    *) return 0 ;;
  esac
}

assert_file()    { [ -e "$1" ] || { echo "assert_file failed: $1 does not exist"; return 1; }; }
assert_no_file() { [ ! -e "$1" ] || { echo "assert_no_file failed: $1 exists"; return 1; }; }
