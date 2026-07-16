# Zero-preedit Vietnamese typing (fcitx5-unikey fork) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a zero-preedit "SendKey" commit mode to fcitx5-unikey so Vietnamese text appears immediately (character-by-character) in apps that don't render preedit — terminals especially — by committing real characters and using backspaces to fix tones.

**Architecture:** Fork fcitx5-unikey (vendored into this repo). The engine already keeps the current word's full Vietnamese string in `preeditStr_`. We add a pure, framework-independent diff function `computeEdit(committed, next)` that returns how many backspaces to send and what tail to commit, then wire it into `UnikeyState` so that in SendKey mode `updatePreedit()`/`commit()` forward backspaces + `commitString` instead of setting preedit.

**Tech Stack:** C++17, CMake, Fcitx5 addon API (`InputContext::forwardKey`, `commitString`), bundled libunikey engine.

## Global Constraints

- Platform: Linux/Ubuntu, GNOME + **Wayland**. Framework: **Fcitx5**.
- All changes live under `fcitx5-unikey/` (vendored fork). **Do not modify `fcitx5-unikey/unikey/`** (libunikey transformation engine) — all input methods (Telex/VNI/VIQR/…) must keep working unchanged.
- Text encoding is **UTF-8**; each Vietnamese letter is one **NFC codepoint**. Backspace/commit counts are in codepoints, never bytes.
- Keep the existing `Preedit` mode fully intact; SendKey is additive and selected by config. Config default stays `Preedit` (non-regressing); the user switches to `SendKey`.
- TDD for the pure logic; frequent commits; commit messages are **plain** (no `Loop-Role:` trailer) so the repo's post-commit loop hook does not fire.

---

## File Structure

- `fcitx5-unikey/` — vendored upstream fork (Task 1).
- `fcitx5-unikey/src/editcompute.h` — declares `EditOp`, `utf8Codepoints`, `computeEdit` (Task 2).
- `fcitx5-unikey/src/editcompute.cpp` — implementation (Task 2).
- `fcitx5-unikey/src/editcompute_test.cpp` — standalone unit tests, no Fcitx5 deps (Task 2).
- `fcitx5-unikey/src/unikey-config.h` — add `UkCommitMode` enum + `commitMode`/`commitDelay` options (Task 3).
- `fcitx5-unikey/src/unikey-im.cpp` — add `committed_` state, `flushSendKey()`, branch `updatePreedit()`/`commit()`/`reset()` (Task 4).
- `fcitx5-unikey/src/CMakeLists.txt` — add `editcompute.cpp` to the addon sources (Task 4).

---

## Task 1: Vendor fcitx5-unikey, install build deps, baseline build

**Files:**
- Create: `fcitx5-unikey/` (whole upstream tree, no `.git`)

**Interfaces:**
- Produces: a buildable upstream fcitx5-unikey at `fcitx5-unikey/`, confirmed to compile before any change.

- [ ] **Step 1: Vendor the upstream source into the repo**

```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey
git clone --depth 1 https://github.com/fcitx/fcitx5-unikey /tmp/fcitx5-unikey-src
rm -rf /tmp/fcitx5-unikey-src/.git
cp -r /tmp/fcitx5-unikey-src ./fcitx5-unikey
ls fcitx5-unikey/src   # expect: unikey-im.cpp unikey-im.h unikey-config.h CMakeLists.txt ...
```

- [ ] **Step 2: Install Fcitx5 build dependencies**

```bash
sudo apt update
sudo apt install -y build-essential cmake extra-cmake-modules gettext \
  fcitx5 libfcitx5core-dev libfcitx5config-dev libfcitx5utils-dev \
  fcitx5-modules-dev libfmt-dev pkg-config
```
Expected: installs without error. If a package name differs on this Ubuntu release, resolve with `apt-cache search fcitx5 | grep dev` and install the `-dev` packages for fcitx5 core/config/utils.

- [ ] **Step 3: Baseline build (upstream, unmodified)**

```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey/fcitx5-unikey
cmake -B build -DCMAKE_INSTALL_PREFIX=/usr
cmake --build build -j"$(nproc)"
```
Expected: builds to completion, producing `build/src/unikey.so`. This proves the toolchain works before we change anything.

- [ ] **Step 4: Ignore build output and commit the vendored source**

```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey
printf 'build/\n' >> fcitx5-unikey/.gitignore
git add fcitx5-unikey
git commit -m "chore: vendor fcitx5-unikey upstream source for zero-preedit fork"
```

---

## Task 2: Pure `editcompute` module + standalone tests (TDD)

**Files:**
- Create: `fcitx5-unikey/src/editcompute.h`
- Create: `fcitx5-unikey/src/editcompute.cpp`
- Test: `fcitx5-unikey/src/editcompute_test.cpp`

**Interfaces:**
- Produces:
  - `struct EditOp { int nBackspace; std::string commitTail; };`
  - `std::vector<std::string> utf8Codepoints(const std::string &s);`
  - `EditOp computeEdit(const std::string &committed, const std::string &next);`
  — Task 4 consumes `computeEdit`.

- [ ] **Step 1: Write the failing test**

Create `fcitx5-unikey/src/editcompute_test.cpp`:

```cpp
// Standalone test for the pure edit-diff logic. No Fcitx5 dependency.
// Build & run:
//   g++ -std=c++17 src/editcompute.cpp src/editcompute_test.cpp -o /tmp/ectest && /tmp/ectest
#include "editcompute.h"
#include <cstdio>
#include <cstdlib>
#include <string>

static int failures = 0;

static void check(const std::string &name, const EditOp &got, int wantBs,
                  const std::string &wantTail) {
    if (got.nBackspace == wantBs && got.commitTail == wantTail) {
        std::printf("ok   - %s\n", name.c_str());
    } else {
        std::printf("FAIL - %s: got {bs=%d, tail=\"%s\"}, want {bs=%d, tail=\"%s\"}\n",
                    name.c_str(), got.nBackspace, got.commitTail.c_str(), wantBs,
                    wantTail.c_str());
        failures++;
    }
}

int main() {
    // Fresh word: nothing committed yet.
    check("empty->Vie", computeEdit("", "Vie"), 0, "Vie");
    // Typing "Vieejt" -> "Việt", one keystroke at a time.
    check("Vie->Vie(ê)", computeEdit("Vie", "Viê"), 1, "\xC3\xAA");       // ê U+00EA
    check("Viê->Việ", computeEdit("Vi\xC3\xAA", "Vi\xE1\xBB\x87"), 1, "\xE1\xBB\x87"); // ệ U+1EC7
    check("Việ->Việt", computeEdit("Vi\xE1\xBB\x87", "Vi\xE1\xBB\x87t"), 0, "t");
    // No change -> no-op.
    check("noop", computeEdit("Ti\xE1\xBA\xBFng", "Ti\xE1\xBA\xBFng"), 0, ""); // ế U+1EBF
    // Tone changes an interior letter: "việt" -> "viêt".
    check("việt->viêt", computeEdit("vi\xE1\xBB\x87t", "vi\xC3\xAAt"), 2, "\xC3\xAAt");
    // Pure deletion (backspace shrinks the word).
    check("abc->ab", computeEdit("abc", "ab"), 1, "");
    // Append a word-break space.
    check("á->'á '", computeEdit("\xC3\xA1", "\xC3\xA1 "), 0, " ");

    if (failures) {
        std::printf("\n%d test(s) failed\n", failures);
        return EXIT_FAILURE;
    }
    std::printf("\nall editcompute tests passed\n");
    return EXIT_SUCCESS;
}
```

- [ ] **Step 2: Run the test to verify it fails (no implementation yet)**

Run:
```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey/fcitx5-unikey
g++ -std=c++17 src/editcompute.cpp src/editcompute_test.cpp -o /tmp/ectest && /tmp/ectest
```
Expected: FAIL — compile error `editcompute.h: No such file` / `editcompute.cpp: No such file`.

- [ ] **Step 3: Write the header**

Create `fcitx5-unikey/src/editcompute.h`:

```cpp
/*
 * Pure, framework-independent diff logic for zero-preedit (SendKey) commit.
 * Given the string already sent to the application (`committed`) and the new
 * desired word (`next`), compute how many backspaces to send and what tail to
 * commit. Counts are in UTF-8 (NFC) codepoints, not bytes.
 */
#ifndef _FCITX5_UNIKEY_EDITCOMPUTE_H_
#define _FCITX5_UNIKEY_EDITCOMPUTE_H_

#include <string>
#include <vector>

struct EditOp {
    int nBackspace;
    std::string commitTail;
};

// Split a UTF-8 string into a vector of one-codepoint substrings.
std::vector<std::string> utf8Codepoints(const std::string &s);

// Diff `committed` -> `next` by common codepoint prefix.
EditOp computeEdit(const std::string &committed, const std::string &next);

#endif // _FCITX5_UNIKEY_EDITCOMPUTE_H_
```

- [ ] **Step 4: Write the implementation**

Create `fcitx5-unikey/src/editcompute.cpp`:

```cpp
#include "editcompute.h"

std::vector<std::string> utf8Codepoints(const std::string &s) {
    std::vector<std::string> out;
    size_t i = 0;
    while (i < s.size()) {
        unsigned char c = static_cast<unsigned char>(s[i]);
        size_t len = 1;
        if (c < 0x80) {
            len = 1;
        } else if ((c >> 5) == 0x6) {
            len = 2;
        } else if ((c >> 4) == 0xE) {
            len = 3;
        } else if ((c >> 3) == 0x1E) {
            len = 4;
        }
        if (i + len > s.size()) {
            len = s.size() - i; // tolerate truncated trailing bytes
        }
        out.push_back(s.substr(i, len));
        i += len;
    }
    return out;
}

EditOp computeEdit(const std::string &committed, const std::string &next) {
    const auto a = utf8Codepoints(committed);
    const auto b = utf8Codepoints(next);
    size_t p = 0;
    while (p < a.size() && p < b.size() && a[p] == b[p]) {
        p++;
    }
    EditOp op;
    op.nBackspace = static_cast<int>(a.size() - p);
    std::string tail;
    for (size_t i = p; i < b.size(); i++) {
        tail += b[i];
    }
    op.commitTail = tail;
    return op;
}
```

- [ ] **Step 5: Run the test to verify it passes**

Run:
```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey/fcitx5-unikey
g++ -std=c++17 src/editcompute.cpp src/editcompute_test.cpp -o /tmp/ectest && /tmp/ectest
```
Expected: PASS — every `ok - …` line and `all editcompute tests passed`, exit 0.

- [ ] **Step 6: Commit**

```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey
git add fcitx5-unikey/src/editcompute.h fcitx5-unikey/src/editcompute.cpp fcitx5-unikey/src/editcompute_test.cpp
git commit -m "feat: pure computeEdit diff for zero-preedit commit + tests"
```

---

## Task 3: Add `CommitMode` and `CommitDelay` config options

**Files:**
- Modify: `fcitx5-unikey/src/unikey-config.h`

**Interfaces:**
- Produces: config fields readable as `*engine_->config().commitMode` (`UkCommitMode::Preedit | UkCommitMode::SendKey`) and `*engine_->config().commitDelay` (int ms). Task 4 consumes both.

- [ ] **Step 1: Add the enum and its i18n names**

In `fcitx5-unikey/src/unikey-config.h`, after the `UkConv` enum block (after the closing `);` of `FCITX_CONFIG_ENUM_NAME_WITH_I18N(UkConv, …)` on line ~32), add:

```cpp
enum class UkCommitMode { Preedit, SendKey };

FCITX_CONFIG_ENUM_NAME_WITH_I18N(UkCommitMode, N_("Preedit (underline)"),
                                 N_("SendKey (zero-preedit)"));
```

- [ ] **Step 2: Add the two options to the configuration**

In the `FCITX_CONFIGURATION(UnikeyConfig, …)` block, immediately after the `displayUnderline` option (line ~63), add:

```cpp
    OptionWithAnnotation<UkCommitMode, UkCommitModeI18NAnnotation> commitMode{
        this, "CommitMode",
        _("Commit mode (SendKey shows text with no preedit, for terminals)"),
        UkCommitMode::Preedit};
    Option<int> commitDelay{
        this, "CommitDelay",
        _("Delay in ms between backspaces and commit in SendKey mode"), 0};
```

- [ ] **Step 3: Build to verify the config compiles**

Run:
```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey/fcitx5-unikey
cmake --build build -j"$(nproc)"
```
Expected: builds cleanly (no new source files yet; this only re-checks the header change compiles via unikey-im.cpp's include).

- [ ] **Step 4: Commit**

```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey
git add fcitx5-unikey/src/unikey-config.h
git commit -m "feat: add CommitMode (Preedit/SendKey) and CommitDelay config options"
```

---

## Task 4: Wire SendKey commit into UnikeyState

**Files:**
- Modify: `fcitx5-unikey/src/unikey-im.cpp`
- Modify: `fcitx5-unikey/src/CMakeLists.txt`

**Interfaces:**
- Consumes: `computeEdit` / `EditOp` from `editcompute.h` (Task 2); `config().commitMode`, `config().commitDelay` (Task 3).
- Produces: SendKey behavior — no user-facing interface.

- [ ] **Step 1: Add editcompute.cpp to the addon build**

In `fcitx5-unikey/src/CMakeLists.txt`, change the sources list:

```cmake
set( fcitx_unikey_sources
    unikey-im.cpp
    editcompute.cpp
    )
```

- [ ] **Step 2: Include the header and add SendKey state**

In `fcitx5-unikey/src/unikey-im.cpp`, add near the top with the other includes:

```cpp
#include "editcompute.h"
#include <unistd.h> // usleep for CommitDelay
```

In class `UnikeyState`, add a private member next to `preeditStr_` (around line 353):

```cpp
    std::string committed_; // text already sent to the app in SendKey mode
```

- [ ] **Step 3: Add the `flushSendKey()` helper**

Declare it with the other method declarations (near `void updatePreedit();`, line ~169):

```cpp
    void flushSendKey();
```

Implement it just above `UnikeyState::updatePreedit()` (line ~772):

```cpp
void UnikeyState::flushSendKey() {
    // Reconcile what the app currently shows (committed_) with the new word
    // (preeditStr_) by sending backspaces then committing the changed tail.
    EditOp op = computeEdit(committed_, preeditStr_);
    for (int i = 0; i < op.nBackspace; i++) {
        ic_->forwardKey(Key(FcitxKey_BackSpace), false);
        ic_->forwardKey(Key(FcitxKey_BackSpace), true);
    }
    if (*engine_->config().commitDelay > 0 && op.nBackspace > 0) {
        usleep(*engine_->config().commitDelay * 1000);
    }
    if (!op.commitTail.empty()) {
        ic_->commitString(op.commitTail);
    }
    committed_ = preeditStr_;
}
```

- [ ] **Step 4: Branch `updatePreedit()` for SendKey**

Replace the body of `UnikeyState::updatePreedit()` (lines ~772-793) so SendKey never shows preedit:

```cpp
void UnikeyState::updatePreedit() {
    if (*engine_->config().commitMode == UkCommitMode::SendKey) {
        flushSendKey();
        auto &inputPanel = ic_->inputPanel();
        inputPanel.reset();
        ic_->updatePreedit();
        ic_->updateUserInterface(UserInterfaceComponent::InputPanel);
        return;
    }

    auto &inputPanel = ic_->inputPanel();

    inputPanel.reset();

    if (!preeditStr_.empty()) {
        const auto useClientPreedit =
            ic_->capabilityFlags().test(CapabilityFlag::Preedit);
        Text preedit(preeditStr_,
                     useClientPreedit && *engine_->config().displayUnderline
                         ? TextFormatFlag::Underline
                         : TextFormatFlag::NoFlag);
        preedit.setCursor(preeditStr_.size());
        if (useClientPreedit) {
            inputPanel.setClientPreedit(preedit);
        } else {
            inputPanel.setPreedit(preedit);
        }
    }
    ic_->updatePreedit();
    ic_->updateUserInterface(UserInterfaceComponent::InputPanel);
}
```

- [ ] **Step 5: Branch `commit()` so SendKey does not double-commit**

Replace `UnikeyState::commit()` (lines ~736-741):

```cpp
void UnikeyState::commit() {
    if (*engine_->config().commitMode == UkCommitMode::SendKey) {
        // Text is already in the app; just flush any pending tail (e.g. a
        // word-break space appended to preeditStr_) then reset.
        flushSendKey();
        reset();
        return;
    }
    if (!preeditStr_.empty()) {
        ic_->commitString(preeditStr_);
    }
    reset();
}
```

- [ ] **Step 6: Clear `committed_` on reset**

In `UnikeyState::reset()` (lines ~189-194), add the `committed_.clear();` line:

```cpp
    void reset() {
        uic_.resetBuf();
        preeditStr_.clear();
        committed_.clear();
        updatePreedit();
        lastShiftPressed_ = FcitxKey_None;
    }
```

Note: `reset()` calls `updatePreedit()`, which in SendKey mode calls `flushSendKey()`. Because `preeditStr_` and `committed_` are both cleared first, `computeEdit("", "")` yields `{0, ""}` — a safe no-op. Order matters: clear both **before** `updatePreedit()`.

- [ ] **Step 7: Build**

Run:
```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey/fcitx5-unikey
cmake -B build -DCMAKE_INSTALL_PREFIX=/usr   # re-run so CMake picks up the new source file
cmake --build build -j"$(nproc)"
```
Expected: builds cleanly, produces `build/src/unikey.so`.

- [ ] **Step 8: Re-run the pure unit tests (regression guard)**

Run:
```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey/fcitx5-unikey
g++ -std=c++17 src/editcompute.cpp src/editcompute_test.cpp -o /tmp/ectest && /tmp/ectest
```
Expected: PASS (unchanged).

- [ ] **Step 9: Commit**

```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey
git add fcitx5-unikey/src/unikey-im.cpp fcitx5-unikey/src/CMakeLists.txt
git commit -m "feat: SendKey zero-preedit commit path in UnikeyState"
```

---

## Task 5: Install and verify in a terminal (manual integration)

**Files:** none (install + manual verification).

**Interfaces:**
- Consumes: the built `unikey.so` from Task 4.

- [ ] **Step 1: Install the addon and Vietnamese input method**

```bash
cd /home/ground-station-1/Downloads/Thang/myVietKey/fcitx5-unikey
sudo cmake --build build --target install
```
Then set Fcitx5 as the input method framework on GNOME Wayland (once):
```bash
# ~/.config/environment.d/fcitx5.conf  (create if missing)
#   GTK_IM_MODULE=fcitx
#   QT_IM_MODULE=fcitx
#   XMODIFIERS=@im=fcitx
```
Log out/in (or reboot) so the environment applies, then run `fcitx5 &` and add **Unikey** in `fcitx5-configtool`.

- [ ] **Step 2: Enable SendKey mode**

In `fcitx5-configtool` → Unikey settings, set **Commit mode** to **SendKey (zero-preedit)**. (Or edit `~/.config/fcitx5/conf/unikey.conf`: `CommitMode=SendKey`, then `fcitx5 -r`.)

- [ ] **Step 3: Verify in a terminal**

Open GNOME Terminal (and, if available, Alacritty/Kitty). Switch to Unikey (Ctrl+Space), type: `Tieengs Vieejt`.
Expected: `Tiếng Việt` appears **live, character-by-character**, with no invisible/underlined preedit and no leftover artifacts. Tone marks update the correct letter as you type `s`/`j`.

- [ ] **Step 4: Verify no regression in Preedit mode**

Switch **Commit mode** back to **Preedit**, type the same phrase in a GTK app (e.g. gedit/Text Editor). Expected: original underlined-preedit behavior, unchanged.

- [ ] **Step 5: Record results**

Note in the PR/commit description which terminals rendered correctly and whether any needed a non-zero `CommitDelay` (start at 0; if characters arrive out of order, try 5–10 ms).

---

## Notes on the known risk (Wayland ordering)

`forwardKey` (backspace) and `commitString` are delivered asynchronously; some apps may process them out of order, producing wrong output. `CommitDelay` is the v1 mitigation (a short `usleep` between backspaces and commit). If a real app needs more than a few ms, a follow-up should replace the blocking sleep with a Fcitx5 event-loop timer (as VMK does) rather than blocking the input thread — out of scope for v1.
