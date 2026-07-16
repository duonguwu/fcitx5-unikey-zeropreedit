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
