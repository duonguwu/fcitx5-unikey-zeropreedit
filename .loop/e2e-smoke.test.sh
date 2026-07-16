#!/usr/bin/env bash
set -u
SRC="$(git rev-parse --show-toplevel)"
TMP="$(mktemp -d)"
cd "$TMP" || exit 1

git init -q
git config user.email t@t.co
git config user.name t
mkdir -p .githooks/lib .loop/prompts docs/superpowers/plans
cp "$SRC/.githooks/post-commit" .githooks/post-commit
cp "$SRC/.githooks/lib/loop-dispatch.sh" .githooks/lib/loop-dispatch.sh
cp "$SRC/.loop/prompts/arm.md" .loop/prompts/arm.md
cp "$SRC/.loop/prompts/brain.md" .loop/prompts/brain.md
cp "$SRC/.loop/handoff.sh" .loop/handoff.sh
cp "$SRC/.loop/testdata/stub-arm.sh" stub-arm.sh
cp "$SRC/.loop/testdata/stub-brain.sh" stub-brain.sh
chmod +x .githooks/post-commit .loop/handoff.sh stub-arm.sh stub-brain.sh
git config core.hooksPath .githooks

export OPENCODE_BIN="$TMP/stub-arm.sh"
export CLAUDE_BIN="$TMP/stub-brain.sh"

# Kickoff: first plan (round 1) — triggers the chain.
echo "initial plan" > docs/superpowers/plans/plan-1.md
git add -A
git commit -q -m "kickoff plan" -m "" -m "$(printf 'Loop-Role: plan\nLoop-Iter: %s' 1)"

# Wait (up to ~30s) for the detached chain to reach a `done` commit.
done=0
for _ in $(seq 1 60); do
  if git log --format='%(trailers:key=Loop-Role,valueonly)' | grep -qx done; then done=1; break; fi
  sleep 0.5
done

fail=0
if [ "$done" = 1 ]; then echo "ok: loop reached done"; else echo "FAIL: loop did not reach done"; fail=1; fi

# The role sequence (oldest->newest) should be: plan result plan result done
seq_got="$(git log --reverse --format='%(trailers:key=Loop-Role,valueonly)' | grep -E '^(plan|result|done)$' | tr '\n' ' ' | sed 's/ $//')"
if [ "$seq_got" = "plan result plan result done" ]; then
  echo "ok: role sequence correct ($seq_got)"
else
  echo "FAIL: role sequence was [$seq_got]"; fail=1
fi

rm -rf "$TMP"
exit $fail
