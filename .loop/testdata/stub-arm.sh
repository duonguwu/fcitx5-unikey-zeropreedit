#!/usr/bin/env bash
# Emulates `opencode run ...`: reads round N from HEAD, "fails" on round 1 and
# "passes" from round 2, writes report.json, commits a result.
set -u
N="$(git log -1 --format='%(trailers:key=Loop-Iter,valueonly)' | tr -d '[:space:]')"
[ -z "$N" ] && N=1
if [ "$N" -ge 2 ]; then passed=true; else passed=false; fi
mkdir -p .loop
cat > .loop/report.json <<JSON
{"iter": $N, "all_passed": $passed, "tests": [{"name": "demo", "passed": $passed, "output": "stub"}], "test_command": "true"}
JSON
git add -A
bash .loop/handoff.sh result "$N" "stub result round $N" >/dev/null
