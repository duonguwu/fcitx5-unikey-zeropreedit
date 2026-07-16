#!/usr/bin/env bash
# Emulates `claude -p ...`: reads report.json, commits `done` when all passed or
# cap hit, otherwise writes a trivial fix-plan and commits it with iter N+1.
set -u
passed="$(grep -o '"all_passed": [a-z]*' .loop/report.json | awk '{print $2}')"
N="$(grep -o '"iter": [0-9]*' .loop/report.json | awk '{print $2}')"
if [ "$passed" = "true" ] || [ "$N" -ge 10 ]; then
  echo "done at round $N (passed=$passed)" > .loop/SUMMARY.md
  git add -A
  bash .loop/handoff.sh done 0 "stub done" >/dev/null
else
  next=$((N + 1))
  mkdir -p docs/superpowers/plans
  echo "fix plan round $next" > "docs/superpowers/plans/fix-$next.md"
  git add -A
  bash .loop/handoff.sh plan "$next" "stub fix plan round $next" >/dev/null
fi
