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
