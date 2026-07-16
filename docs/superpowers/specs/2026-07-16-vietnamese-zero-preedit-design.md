# myVietKey — Zero-preedit Vietnamese typing (fork of fcitx5-unikey)

**Date:** 2026-07-16
**Status:** Approved design, ready for implementation planning

## Problem

On Linux/Wayland, Vietnamese input methods hold the word being composed in a
**preedit** (underlined "staging" string). Many Wayland applications — terminals
especially — do not render preedit inline, so the user sees nothing until a word
boundary (space, Enter, punctuation) commits the text. On Windows this is nearly
invisible because UniKey commits real characters immediately; on Linux the
preedit approach exposes the bug.

## Goal

Fork `fcitx5-unikey` and add a **zero-preedit commit mode** that reproduces
UniKey's mechanism: commit real characters immediately and, when a later
keystroke changes an earlier character (adding a tone/diacritic), delete the
affected characters with backspaces and re-commit. No preedit ⇒ text is visible
in every app, including terminals.

## Scope decisions

- **Base:** fork `fcitx5-unikey` (C++, CMake, framework Fcitx5). Fcitx5 has
  better Wayland support than IBus; `ibus-bamboo` is unmaintained and its
  forward-key modes are broken on recent GNOME Wayland.
- **Priority target:** terminals (GNOME Terminal, Konsole, Alacritty, Kitty).
  Terminals support neither preedit nor surrounding-text, so backspace-commit is
  the only mechanism that works — the cleanest, least-ambiguous case.
- **Input methods unchanged:** all changes live in `src/unikey-im.cpp`. The
  `unikey/` engine (libunikey — Telex/VNI/VIQR transformation) is untouched, so
  every existing input method keeps working.
- **Keep the existing Preedit mode.** The new mode is additive, selected by a
  config option.

## Architecture

All changes are in **`src/unikey-im.cpp`**, class `UnikeyState`.

Add a config option **`CommitMode`**:
- `Preedit` — original behavior (kept for apps that render preedit well).
- `SendKey` — new zero-preedit mechanism (default for the terminal use case).

Additional config:
- **`CommitDelay`** (milliseconds, default small, e.g. 0–10 ms) — optional pause
  inserted between the backspaces and the re-commit to avoid ordering races on
  Wayland (this is VMK's "delay logic").

## Core mechanism (SendKey mode)

State: `committed_` = the Vietnamese string already committed for the **current
word**.

On each key:
1. Feed the key to libunikey, obtain the new full word string `next`.
2. Compute the **common prefix length** `p` between `committed_` and `next`,
   counted in **Unicode NFC codepoints** (each Vietnamese letter is one
   codepoint).
3. Send `forwardKey(BackSpace)` × `(len(committed_) − p)`, then
   `commitString(next[p:])`.
4. Set `committed_ = next`.
5. On a word boundary (space, Enter, punctuation, non-Vietnamese char): forward
   that key normally and reset `committed_` to empty.

### Worked example — typing `Vieejt`

| Key | old `committed_` | `next` | Backspaces | Commit tail |
|-----|------------------|--------|-----------|-------------|
| V,i,e | `` → `Vie` |        | 0 | `Vie` |
| e   | `Vie`            | `Viê`  | 1 (`e`)   | `ê` |
| j   | `Viê`            | `Việ`  | 1 (`ê`)   | `ệ` |
| t   | `Việ`            | `Việt` | 0         | `t` |

Result: `Việt`, appearing character-by-character with no invisible preedit.

## Error handling / edge cases

- **Wayland ordering race** (main risk): `forwardKey` is asynchronous and may
  arrive out of order relative to `commitString`. Mitigation: the `CommitDelay`
  config; tune per real-app testing.
- **Buffer desync when the cursor moves**: a mouse click, arrow key, or
  focus-out mid-word makes `committed_` no longer match the real text.
  Mitigation: reset `committed_` to empty in `reset()` / focus-out hooks and on
  cursor-movement keys.
- **Never over-delete**: only ever backspace the number of characters committed
  for the current word, so the user's earlier text is never touched.

## Out of scope (YAGNI for v1)

- Per-application mode override lists (bamboo's 6 modes) and app auto-detection.
- A configuration GUI.

A single global `CommitMode` toggle is sufficient to fix the terminal bug.

## Testing strategy

- **Pure, framework-independent function**:
  `computeEdit(committed, next) -> {nBackspace, commitTail}` extracted so the
  diff logic is testable **without installing Fcitx5**. Table-driven unit tests
  (the worked example above and more) form a single run-once test command —
  suited to the cc-opencode-loop arm/brain workflow.
- **Integration**: build the addon, type in a terminal, verify by eye that
  `Tieengs Vieejt` → `Tiếng Việt` renders live with no artifacts.

## Repository logistics

The fcitx5-unikey source must live inside the myVietKey git repo so the
cc-opencode loop (arm/brain) can operate on it. The implementation plan will
vendor the upstream source into this repo before patching.
