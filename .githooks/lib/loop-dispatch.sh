#!/usr/bin/env bash
# Pure dispatch decision for the CC<->opencode commit loop.
# Sourced by both the post-commit hook and its test — no side effects.
loop_decide() {
  local role="$1" iter="$2" cap="$3" paused="$4"
  if [ "$paused" = "1" ]; then
    echo none; return
  fi
  case "$role" in
    plan|result)
      if [ "$iter" -gt "$cap" ]; then
        echo stop
      elif [ "$role" = plan ]; then
        echo arm
      else
        echo brain
      fi
      ;;
    *)
      echo none
      ;;
  esac
}
