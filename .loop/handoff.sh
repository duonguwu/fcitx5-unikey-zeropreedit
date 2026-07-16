#!/usr/bin/env bash
# Commit with GUARANTEED-correct loop trailers.
#
# Why: the loop's signal bus reads the Loop-Role / Loop-Iter git trailers of the
# newest commit. If an agent mis-formats them (e.g. an indented trailer, or a
# blank-line break inside the trailer block), git silently fails to parse them,
# the hook sees an empty role, and the loop STALLS with no error. This script
# moves trailer formatting off the LLM: agents pass role + iter as plain args,
# the script emits a correct contiguous trailer block AND verifies it round-trips
# before returning success.
#
# Usage: handoff.sh <role> <iter> <subject> [body]
#   role    : plan | result | done
#   iter    : non-negative integer (ignored for 'done'; pass 0 if n/a)
#   subject : commit subject line
#   body    : optional extra paragraph shown above the trailers
#
# The caller is responsible for staging (`git add -A`) beforehand. This always
# commits with --allow-empty so brain checkpoints (done) work with no changes.
set -euo pipefail

role="${1:?handoff: role required (plan|result|done)}"
iter="${2:?handoff: iter required (integer; 0 if n/a)}"
subject="${3:?handoff: commit subject required}"
body="${4:-}"

case "$role" in
  plan|result|done) ;;
  *) echo "handoff: invalid role '$role' (want plan|result|done)" >&2; exit 2 ;;
esac
case "$iter" in
  ''|*[!0-9]*) echo "handoff: iter must be a non-negative integer, got '$iter'" >&2; exit 2 ;;
esac

msg="$subject"
[ -n "$body" ] && msg="$msg

$body"

# Trailers as a single contiguous final paragraph (one blank line before the
# block, no blank line inside it). 'done' terminates the loop and needs no iter.
if [ "$role" = "done" ]; then
  msg="$msg

Loop-Role: done"
else
  msg="$msg

Loop-Role: $role
Loop-Iter: $iter"
fi

git commit --allow-empty -m "$msg"

# Verify the trailers round-trip through git's own parser. If they don't, fail
# loudly NOW (the commit still exists but the caller learns the loop would stall).
got_role="$(git log -1 --format='%(trailers:key=Loop-Role,valueonly)' | tr -d '[:space:]')"
got_iter="$(git log -1 --format='%(trailers:key=Loop-Iter,valueonly)' | tr -d '[:space:]')"
if [ "$got_role" != "$role" ]; then
  echo "handoff: FATAL — Loop-Role did not round-trip (wanted '$role', git parsed '[$got_role]')" >&2
  exit 3
fi
if [ "$role" != "done" ] && [ "$got_iter" != "$iter" ]; then
  echo "handoff: FATAL — Loop-Iter did not round-trip (wanted '$iter', git parsed '[$got_iter]')" >&2
  exit 3
fi

echo "handoff: committed $(git rev-parse --short HEAD) role=$role iter=$iter"
