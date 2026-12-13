#pragma once

#ifdef __cplusplus
extern "C" {
#endif
// Five base-3 tiles, leftmost tile least significant. Invalid words return -1.
int WordleFeedback(const char *guess, const char *answer);
#ifdef __cplusplus
}

#include <atomic>
#include <cstdint>
#include <functional>
#include <iosfwd>
#include <string>

namespace wordle {
// A preview has solved == -1. A final result has worst == 0 if a win is unguaranteed.
using Update = std::function<void(const std::string& guess, int solved, int64_t total, int worst)>;
// A null guesses_path restricts each guess to the answers still possible at that node.
void search(const char* guesses_path, std::istream& candidates, int turns,
            const Update& update, const std::atomic_bool& cancelled);
}
#endif
