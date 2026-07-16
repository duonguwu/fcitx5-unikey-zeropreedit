#!/usr/bin/env bash
set -u
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/loop-dispatch.sh"

fail=0
assert_eq() { # $1=expected $2=actual $3=label
  if [ "$1" = "$2" ]; then echo "ok: $3"; else echo "FAIL: $3 (expected '$1' got '$2')"; fail=1; fi
}

assert_eq arm   "$(loop_decide plan 1 10 0)"    "plan -> arm"
assert_eq brain "$(loop_decide result 4 10 0)"  "result -> brain"
assert_eq none  "$(loop_decide done 5 10 0)"    "done -> none"
assert_eq none  "$(loop_decide '' 2 10 0)"      "empty role -> none"
assert_eq arm   "$(loop_decide plan 10 10 0)"   "iter==cap still runs"
assert_eq stop  "$(loop_decide plan 11 10 0)"   "plan over cap -> stop"
assert_eq stop  "$(loop_decide result 11 10 0)" "result over cap -> stop"
assert_eq none  "$(loop_decide plan 1 10 1)"    "paused -> none"

exit $fail
