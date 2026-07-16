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
