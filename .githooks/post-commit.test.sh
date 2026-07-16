#!/usr/bin/env bash
set -u
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"   # repo root of this checkout
TMP="$(mktemp -d)"
cd "$TMP" || exit 1

git init -q
git config user.email t@t.co
git config user.name t
mkdir -p .githooks/lib .loop/prompts
cp "$SRC/.githooks/post-commit" .githooks/post-commit
cp "$SRC/.githooks/lib/loop-dispatch.sh" .githooks/lib/loop-dispatch.sh
chmod +x .githooks/post-commit
printf 'arm\n'   > .loop/prompts/arm.md
printf 'brain\n' > .loop/prompts/brain.md
git config core.hooksPath .githooks
export LOOP_DRY_RUN=1

fail=0
check_line() { # $1=pattern $2=label
  if grep -q "$1" .loop/logs/dryrun.log 2>/dev/null; then echo "ok: $2"; else echo "FAIL: $2"; fail=1; fi
}

# plan -> arm
git commit -q --allow-empty -m "$(printf 'p\n\nLoop-Role: plan\nLoop-Iter: 1\n')"
check_line "LAUNCH arm" "plan commit launches arm"

# result -> brain
git commit -q --allow-empty -m "$(printf 'r\n\nLoop-Role: result\nLoop-Iter: 2\n')"
check_line "LAUNCH brain" "result commit launches brain"

# paused -> nothing new
lines_before="$(wc -l < .loop/logs/dryrun.log)"
touch .loop/PAUSED
git commit -q --allow-empty -m "$(printf 'p2\n\nLoop-Role: plan\nLoop-Iter: 3\n')"
lines_after="$(wc -l < .loop/logs/dryrun.log)"
if [ "$lines_before" = "$lines_after" ]; then echo "ok: paused suppresses launch"; else echo "FAIL: paused suppresses launch"; fail=1; fi
rm -f .loop/PAUSED

# over cap -> STOPPED, no launch
lines_before="$(wc -l < .loop/logs/dryrun.log)"
git commit -q --allow-empty -m "$(printf 'p3\n\nLoop-Role: plan\nLoop-Iter: 11\n')"
if [ -f .loop/STOPPED ]; then echo "ok: over-cap writes STOPPED"; else echo "FAIL: over-cap writes STOPPED"; fail=1; fi
lines_after="$(wc -l < .loop/logs/dryrun.log)"
if [ "$lines_before" = "$lines_after" ]; then echo "ok: over-cap suppresses launch"; else echo "FAIL: over-cap suppresses launch"; fail=1; fi

# untagged commit -> ignored (no crash, no new launch)
lines_before="$(wc -l < .loop/logs/dryrun.log)"
git commit -q --allow-empty -m "just a normal commit"
lines_after="$(wc -l < .loop/logs/dryrun.log)"
if [ "$lines_before" = "$lines_after" ]; then echo "ok: untagged commit ignored"; else echo "FAIL: untagged commit ignored"; fail=1; fi

rm -rf "$TMP"
exit $fail
