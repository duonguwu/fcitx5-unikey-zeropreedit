#!/usr/bin/env bash
set -u
REPO="$(git rev-parse --show-toplevel)"
rc=0
check() { # $1=label $2=test-expression
  if eval "$2" >/dev/null 2>&1; then echo "OK   - $1"; else echo "FAIL - $1"; rc=1; fi
}

check "claude CLI present"          "command -v \"${CLAUDE_BIN:-claude}\""
check "opencode binary executable"  "[ -x \"${OPENCODE_BIN:-$HOME/AppData/Roaming/npm/node_modules/opencode-ai/bin/opencode.exe}\" ]"
check "core.hooksPath = .githooks"  "[ \"\$(git config core.hooksPath)\" = '.githooks' ]"
check "post-commit executable"      "[ -x \"$REPO/.githooks/post-commit\" ]"
check "handoff helper executable"   "[ -x \"$REPO/.loop/handoff.sh\" ]"
check "dispatch lib present"        "[ -f \"$REPO/.githooks/lib/loop-dispatch.sh\" ]"
check "arm prompt present"          "[ -f \"$REPO/.loop/prompts/arm.md\" ]"
check "brain prompt present"        "[ -f \"$REPO/.loop/prompts/brain.md\" ]"
check "superpowers in opencode cfg" "grep -q superpowers \"$HOME/.config/opencode/opencode.json\""

exit $rc
