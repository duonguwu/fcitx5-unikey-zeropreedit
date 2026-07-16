#!/usr/bin/env bash
# Tests for .loop/handoff.sh — verifies trailers round-trip through git's parser
# (the exact read the post-commit hook does) and that bad input is rejected.
set -u
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"   # repo root of this checkout
TMP="$(mktemp -d)"
cd "$TMP" || exit 1

git init -q
git config user.email t@t.co
git config user.name t
mkdir -p .loop
cp "$SRC/.loop/handoff.sh" .loop/handoff.sh
chmod +x .loop/handoff.sh

fail=0
ok()   { echo "ok: $1"; }
bad()  { echo "FAIL: $1"; fail=1; }

# Read trailers exactly like the hook does.
trailer_role() { git log -1 --format='%(trailers:key=Loop-Role,valueonly)' | tr -d '[:space:]'; }
trailer_iter() { git log -1 --format='%(trailers:key=Loop-Iter,valueonly)' | tr -d '[:space:]'; }

# --- result commit round-trips role + iter ---
echo a > a.txt; git add -A
if bash .loop/handoff.sh result 1 "arm: did the thing" >/dev/null 2>&1; then
  [ "$(trailer_role)" = result ] && [ "$(trailer_iter)" = 1 ] \
    && ok "result role+iter round-trip" || bad "result role+iter round-trip (got role=[$(trailer_role)] iter=[$(trailer_iter)])"
else bad "result commit exited non-zero"; fi

# --- staged change is included in the commit ---
git show --stat HEAD | grep -q 'a.txt' && ok "staged change included" || bad "staged change included"

# --- plan commit with body, higher iter ---
if bash .loop/handoff.sh plan 2 "brain: fix-plan" "targets failing test X" >/dev/null 2>&1; then
  [ "$(trailer_role)" = plan ] && [ "$(trailer_iter)" = 2 ] \
    && ok "plan role+iter round-trip" || bad "plan role+iter round-trip (got role=[$(trailer_role)] iter=[$(trailer_iter)])"
  git log -1 --format='%b' | grep -q 'targets failing test X' && ok "body preserved" || bad "body preserved"
else bad "plan commit exited non-zero"; fi

# --- done commit: role=done, no iter needed, works with nothing staged ---
if bash .loop/handoff.sh done 0 "loop: all tests pass" >/dev/null 2>&1; then
  [ "$(trailer_role)" = done ] && ok "done role round-trip (empty commit)" || bad "done role round-trip (got [$(trailer_role)])"
else bad "done commit exited non-zero"; fi

# --- invalid role rejected (no commit made) ---
before="$(git rev-parse HEAD)"
if bash .loop/handoff.sh bogus 1 "should not happen" >/dev/null 2>&1; then
  bad "invalid role should exit non-zero"
else ok "invalid role rejected"; fi
[ "$(git rev-parse HEAD)" = "$before" ] && ok "invalid role made no commit" || bad "invalid role made no commit"

# --- non-integer iter rejected ---
if bash .loop/handoff.sh result abc "bad iter" >/dev/null 2>&1; then
  bad "non-integer iter should exit non-zero"
else ok "non-integer iter rejected"; fi

# --- missing subject rejected ---
if bash .loop/handoff.sh result 1 >/dev/null 2>&1; then
  bad "missing subject should exit non-zero"
else ok "missing subject rejected"; fi

rm -rf "$TMP"
exit $fail
