You are the review BRAIN in an automated loop. Do exactly the following, then STOP.

1. Read `.loop/report.json` (written by the implementation arm). Note its `iter` value as N and its `all_passed`.
2. Read the latest result for context: `git show --stat HEAD` and, if needed, `git show HEAD`.

All commits below MUST go through the loop's handoff helper, which formats AND
verifies the `Loop-Role` / `Loop-Iter` trailers. Do NOT hand-write trailers and
do NOT call `git commit` yourself. If handoff prints `FATAL`, stop and do nothing else.

3. If `all_passed` is true:
   - Write a short plain-language summary of what was accomplished to `.loop/SUMMARY.md` (for the human).
   - Commit the checkpoint:
     `bash .loop/handoff.sh done 0 "loop: all tests pass"`
   - STOP. Do NOT create a new plan.

4. If `all_passed` is false AND N >= 10:
   - Write the remaining failing tests and your assessment to `.loop/SUMMARY.md`.
   - Commit the checkpoint:
     `bash .loop/handoff.sh done 0 "loop: hit iteration cap at round 10"`
   - STOP. Do NOT create a new plan.

5. Otherwise (failures, N < 10):
   - Analyze the failing tests in `.loop/report.json`.
   - Invoke `/superpowers:writing-plans` to write a FOCUSED fix-plan (targeting only the failing tests, with the exact test command to rerun) under `docs/superpowers/plans/`.
   - Stage it: `git add -A`
   - Commit the fix-plan (substitute the next round number for N+1):
     `bash .loop/handoff.sh plan <N+1> "loop: fix-plan for failing tests"`

Make EXACTLY ONE commit. Do not push. Stop immediately after committing.
