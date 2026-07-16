# computeEdit (zero-preedit core) — Loop Plan

> **For the loop ARM:** implement the single task below EXACTLY. Do not vendor upstream, do not run apt, do not build Fcitx5, do not add features. Create the three files, then run the ONE test command below exactly once.

**Goal:** Implement the pure, framework-independent diff `computeEdit(committed, next)` that powers zero-preedit commit, verified by a standalone test that needs only `g++` (no Fcitx5).

**The one test command (run exactly once):**

```bash
g++ -std=c++17 fcitx5-unikey/src/editcompute.cpp fcitx5-unikey/src/editcompute_test.cpp -o /tmp/ectest && /tmp/ectest
```
Expected on success: every `ok - …` line prints, then `all editcompute tests passed`, exit 0.

## Global Constraints

- C++17. Files live under `fcitx5-unikey/src/`. Counts are in UTF-8 (NFC) codepoints, never bytes.
- Commit via the loop helper only (the loop prompt handles this) — do not hand-write trailers.

---

### Task 1: Pure `editcompute` module + standalone test

**Files:**
- Create: `fcitx5-unikey/src/editcompute.h`
- Create: `fcitx5-unikey/src/editcompute.cpp`
- Create: `fcitx5-unikey/src/editcompute_test.cpp`

**Interfaces produced:**
- `struct EditOp { int nBackspace; std::string commitTail; };`
- `std::vector<std::string> utf8Codepoints(const std::string &s);`
- `EditOp computeEdit(const std::string &committed, const std::string &next);`

- [ ] **Step 1: Create the test file** `fcitx5-unikey/src/editcompute_test.cpp`:

```cpp
// Standalone test for the pure edit-diff logic. No Fcitx5 dependency.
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
    check("empty->Vie", computeEdit("", "Vie"), 0, "Vie");
    check("Vie->Viê", computeEdit("Vie", "Vi\xC3\xAA"), 1, "\xC3\xAA");       // ê U+00EA
    check("Viê->Việ", computeEdit("Vi\xC3\xAA", "Vi\xE1\xBB\x87"), 1, "\xE1\xBB\x87"); // ệ U+1EC7
    check("Việ->Việt", computeEdit("Vi\xE1\xBB\x87", "Vi\xE1\xBB\x87t"), 0, "t");
    check("noop", computeEdit("Ti\xE1\xBA\xBFng", "Ti\xE1\xBA\xBFng"), 0, ""); // ế U+1EBF
    check("việt->viêt", computeEdit("vi\xE1\xBB\x87t", "vi\xC3\xAAt"), 2, "\xC3\xAAt");
    check("abc->ab", computeEdit("abc", "ab"), 1, "");
    check("append-space", computeEdit("\xC3\xA1", "\xC3\xA1 "), 0, " ");

    if (failures) {
        std::printf("\n%d test(s) failed\n", failures);
        return EXIT_FAILURE;
    }
    std::printf("\nall editcompute tests passed\n");
    return EXIT_SUCCESS;
}
```

- [ ] **Step 2: Create the header** `fcitx5-unikey/src/editcompute.h`:

```cpp
#ifndef _FCITX5_UNIKEY_EDITCOMPUTE_H_
#define _FCITX5_UNIKEY_EDITCOMPUTE_H_

#include <string>
#include <vector>

struct EditOp {
    int nBackspace;
    std::string commitTail;
};

std::vector<std::string> utf8Codepoints(const std::string &s);
EditOp computeEdit(const std::string &committed, const std::string &next);

#endif // _FCITX5_UNIKEY_EDITCOMPUTE_H_
```

- [ ] **Step 3: Create the implementation** `fcitx5-unikey/src/editcompute.cpp`:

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
            len = s.size() - i;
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

- [ ] **Step 4: Run the one test command exactly once**

```bash
g++ -std=c++17 fcitx5-unikey/src/editcompute.cpp fcitx5-unikey/src/editcompute_test.cpp -o /tmp/ectest && /tmp/ectest
```
Expected: PASS — `all editcompute tests passed`, exit 0.
