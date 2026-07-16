# fcitx5-unikey-zeropreedit

A fork of [fcitx5-unikey](https://github.com/fcitx/fcitx5-unikey) that adds a
**zero-preedit "SendKey" commit mode** for Vietnamese input.

## The problem this fixes

Fcitx5 (and IBus) normally show composing text ("preedit") underlined until a
word boundary — space, Enter, punctuation — commits it. On GNOME **Wayland**,
many apps (most notably **terminals**: GNOME Console, VTE-based terminals,
etc.) don't support in-place preedit at all, so Fcitx5 falls back to drawing a
floating preedit window. The composed text is invisible or awkward until you
hit space, which makes typing Vietnamese in a terminal painful.

## The fix: SendKey mode

Instead of buffering composing text as preedit, `CommitMode=SendKey` commits
each real character to the application immediately. When a tone/diacritic
mark changes an already-committed syllable (the classic Unikey/VNI mechanism
— e.g. typing `s` after `a` turns `a` into `á`), it sends `BackSpace` keys to
erase the stale characters and re-commits the corrected text. No preedit
window ever appears — what you see in the terminal is what's really there.

This mirrors the diff-and-patch approach VMK/Unikey engines already use
internally (`computeEdit` in `fcitx5-unikey/src/editcompute.{h,cpp}`), just
routed through `forwardKey(BackSpace)` + `commitString` instead of an
in-place preedit update.

## What's new vs upstream

- `fcitx5-unikey/src/unikey-config.h` — new options:
  - `CommitMode`: `Preedit` (default, upstream behavior) or `SendKey`
    (zero-preedit).
  - `CommitDelay`: milliseconds to wait between the backspaces and the
    re-commit in SendKey mode (default `0`). Only needed if you see characters
    arrive out of order — a possible Wayland async `forwardKey` race. Try
    5–10ms if that happens.
- `fcitx5-unikey/src/editcompute.{h,cpp}` — pure, dependency-free function
  `computeEdit(committed, next) -> {nBackspace, commitTail}` that diffs two
  UTF-8 strings by NFC codepoint prefix. Covered by a standalone test,
  `editcompute_test.cpp`.
- `fcitx5-unikey/src/unikey-im.cpp` — `UnikeyState::committed_` tracks what's
  actually on screen; `flushSendKey()` does the backspace+commit dance;
  `commit()`/`updatePreedit()` branch on `commitMode`.

Vendored at upstream tag **5.1.5** (not master — master requires
Fcitx5Core ≥5.1.13; Ubuntu's `libfcitx5core-dev` ships 5.0.16/5.1.7, and 5.1.5
only needs 5.0.16).

## Build

### Dependencies (Ubuntu/Debian)

```bash
sudo apt update
sudo apt install -y build-essential cmake extra-cmake-modules gettext \
  fcitx5 libfcitx5core-dev libfcitx5config-dev libfcitx5utils-dev \
  fcitx5-modules-dev libfmt-dev pkg-config
```

### Compile

Qt is disabled (`-DENABLE_QT=Off`) since the macro/keymap Qt editor isn't
needed to use SendKey mode and pulls in `Fcitx5Qt6WidgetsAddons`, which isn't
required otherwise.

```bash
cd fcitx5-unikey
cmake -B build -DCMAKE_INSTALL_PREFIX=/usr -DENABLE_QT=Off
cmake --build build -j"$(nproc)"
```

This produces `build/src/libunikey.so`.

### Install

Installing to `/usr` needs root, and `sudo` needs a real TTY (won't work
through a piped/non-interactive shell):

```bash
sudo cmake --build build --target install
```

This installs:
- `/usr/lib/*/fcitx5/libunikey.so`
- `/usr/share/fcitx5/addon/unikey.conf`
- `/usr/share/fcitx5/inputmethod/unikey.conf`

### Run the tests

```bash
cd fcitx5-unikey
g++ -std=c++17 src/editcompute.cpp src/editcompute_test.cpp -o /tmp/ectest && /tmp/ectest
ctest --test-dir build   # upstream's own regression test (testunikey)
```

## Enable Fcitx5 as your input method (once, per machine)

If Fcitx5 isn't already your active input method framework:

```bash
mkdir -p ~/.config/environment.d ~/.config/autostart
cat > ~/.config/environment.d/fcitx5.conf <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
EOF
cp /usr/share/applications/org.fcitx.Fcitx5.desktop ~/.config/autostart/
```

`environment.d` only applies at login, so **log out and back in (or
reboot)** after creating it. Verify it took effect:

```bash
env | grep -iE "GTK_IM_MODULE|QT_IM_MODULE|XMODIFIERS"   # expect fcitx everywhere
pgrep -a fcitx5                                          # expect it running
```

## Configure Unikey for zero-preedit

1. Open `fcitx5-configtool`.
2. **Input Method** tab → add **Unikey** to "Current Input Method" if it's
   not already there.
3. Click **Unikey** in that list → the gear/wrench "Configure" button.
4. Set **"Commit mode (SendKey shows text with no preedit, for terminals)"**
   to **"SendKey (zero-preedit)"** → Apply.

This writes `~/.config/fcitx5/conf/unikey.conf` with `CommitMode="SendKey
(zero-preedit)"`. Until you do this step, Unikey silently keeps the upstream
default (`Preedit`) — if you still see a floating preedit box that only
commits on space, this config was never saved; check for that file.

## Verify

Open a terminal, switch input method to Unikey (commonly `Ctrl+Space`), and
type `Tieengs Vieejt` — `Tiếng Việt` should appear live, character by
character, with no invisible/underlined preedit and no leftover artifacts.

Preedit mode (`CommitMode=Preedit`) is unchanged from upstream and still
works normally in GUI apps that support in-place preedit.

## Design docs

Full design rationale and the step-by-step implementation plan are in
`docs/superpowers/specs/2026-07-16-vietnamese-zero-preedit-design.md` and
`docs/superpowers/plans/2026-07-16-vietnamese-zero-preedit.md`.
