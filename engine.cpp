#include "engine.h"
#include <algorithm>
#include <array>
#include <cstdint>
#include <fstream>
#include <limits>
#include <map>
#include <tuple>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>

namespace {
constexpr int patterns = 243;
constexpr int green = patterns - 1;
using Cost = int64_t;
using Set = std::vector<int>;
constexpr Cost infinity = std::numeric_limits<Cost>::max() / 4;

struct Word {
    std::string text;
    uint32_t mask = 0;
    bool unique = true;

    explicit Word(const std::string& input) : text(input) {
        if (input.size() != 5 || input.find_first_not_of("abcdefghijklmnopqrstuvwxyz") != std::string::npos)
            throw std::runtime_error("expected a lowercase five-letter word: " + input);
        for (char c : input) {
            uint32_t bit = 1u << (c - 'a');
            if (mask & bit) unique = false;
            mask |= bit;
        }
    }
};

uint8_t feedback(const Word& guess, const Word& answer) {
    constexpr int weight[] = {1, 3, 9, 27, 81};
    int code = 0;
    if (guess.unique) {
        for (int i = 0; i < 5; ++i) {
            if (guess.text[i] == answer.text[i]) code += 2 * weight[i];
            else if (answer.mask & (1u << (guess.text[i] - 'a'))) code += weight[i];
        }
        return static_cast<uint8_t>(code);
    }
    int left[26] = {};
    for (int i = 0; i < 5; ++i) {
        if (guess.text[i] == answer.text[i]) code += 2 * weight[i];
        else ++left[answer.text[i] - 'a'];
    }
    for (int i = 0; i < 5; ++i) {
        if (guess.text[i] != answer.text[i] && left[guess.text[i] - 'a'] > 0) {
            --left[guess.text[i] - 'a'];
            code += weight[i];
        }
    }
    return static_cast<uint8_t>(code);
}

struct Result {
    Cost cost = infinity;
    int guess = -1;
    int worst = 0;
};

struct Choice {
    Cost lower;
    Cost squares;
    int guess;
};

struct Entry {
    Result exact;
    Cost lower = 0;
};

struct Cancelled {};

class Solver {
    const std::vector<Word>& words;
    const Set& answers; // maps the local answer index to the allowed guess index
    const bool allow_probes;
    const int stride;
    const Cost miss;
    const wordle::Update& update;
    const std::atomic_bool& cancelled;
    std::vector<uint8_t> table;
    std::map<Set, Entry> memo[7];

    // bounds[d][n] counts compulsory guesses at each level, plus unavoidable misses.
    std::array<std::vector<Cost>, 7> bounds;
    std::array<std::vector<Cost>, 7> collision_cost;

    void check_cancelled() const {
        if (cancelled.load(std::memory_order_relaxed)) throw Cancelled{};
    }

    void preview(int guess) const {
        update(words[guess].text, -1, 0, 0);
    }

    Choice measure(int guess, const Set& set, int turns, bool possible, Cost limit) const {
        const int n = static_cast<int>(set.size());
        Cost bound = 2LL * n - int(possible), squares = n;
        int sizes[patterns] = {};
        const auto* row = &table[static_cast<size_t>(guess) * stride];
        const auto& extra = collision_cost[turns - 1];
        for (int a : set) {
            int previous = sizes[row[a]]++;
            bound += extra[previous];
            squares += 2 * previous;
            if (bound >= limit) return {infinity, infinity, guess};
        }
        if (!possible && squares == static_cast<Cost>(n) * n) return {infinity, infinity, guess};
        return {bound, squares, guess};
    }

    Result evaluate(const Choice& c, const Set& set, int turns, Cost limit) {
        std::array<Set, patterns> groups;
        Set pending;
        const auto* row = &table[static_cast<size_t>(c.guess) * stride];
        for (int a : set) {
            int p = row[a];
            if (p == green) continue;
            if (groups[p].size() == 2) pending.push_back(p);
            groups[p].push_back(a);
        }
        Result result{c.lower, c.guess, 2};
        for (const auto& group : groups)
            if (group.size() == 2) result.worst = 3;
        // Singleton and pair costs already equal their bounds. Solve the cheap groups first.
        std::sort(pending.begin(), pending.end(), [&](int a, int b) {
            return groups[a].size() < groups[b].size();
        });
        for (int p : pending) {
            auto& group = groups[p];
            Cost base = result.cost - bounds[turns - 1][group.size()];
            auto child = solve(group, turns - 1, limit - base);
            if (child.cost == infinity) return {};
            result.cost = base + child.cost;
            result.worst = std::max(result.worst, 1 + child.worst);
        }
        return result;
    }

public:
    Solver(const std::vector<Word>& words, const Set& answers, int turns, bool allow_probes,
           const wordle::Update& update, const std::atomic_bool& cancelled)
        : words(words), answers(answers), allow_probes(allow_probes), stride(static_cast<int>(answers.size())),
          miss(static_cast<Cost>(stride) * turns + 1),
          update(update), cancelled(cancelled),
          table(words.size() * answers.size()) {
        int max_branches = 0;
        for (size_t g = 0; g < words.size(); ++g) {
            check_cancelled();
            bool present[patterns] = {};
            int branches = 0;
            for (int a = 0; a < stride; ++a) {
                uint8_t p = feedback(words[g], words[answers[a]]);
                table[g * stride + a] = p;
                if (p != green && !present[p]) {
                    present[p] = true;
                    ++branches;
                }
            }
            max_branches = std::max(max_branches, branches);
        }
        for (int d = 1; d <= turns; ++d) {
            bounds[d].resize(stride + 1);
            collision_cost[d].resize(stride);
            for (int n = 1; n <= stride; ++n) {
                Cost capacity = 0, cost = 0;
                for (int level = 0; level < d && capacity < n; ++level) {
                    cost += n - capacity;
                    capacity = 1 + max_branches * capacity;
                }
                bounds[d][n] = cost + std::max<Cost>(0, n - capacity) * miss;
                // Each answer already contributes one future turn to the initial estimate.
                collision_cost[d][n - 1] = bounds[d][n] - bounds[d][n - 1] - 1;
            }
        }
    }

    Result solve(const Set& set, int turns, Cost limit, bool root = false) {
        check_cancelled();
        int n = static_cast<int>(set.size());
        Cost floor = bounds[turns][n];
        if (floor >= limit) return {};
        if (turns == 1 || n <= 2) {
            if (root) preview(answers[set.front()]);
            return {floor, answers[set.front()], std::min(n, turns)};
        }
        // Bound memory during a long off-book proof. Eviction only repeats work.
        if (memo[turns].size() >= 65536) memo[turns].clear();
        auto& entry = memo[turns][set];
        if (entry.exact.cost != infinity)
            return entry.exact.cost < limit ? entry.exact : Result{};
        if (entry.lower >= limit) return {};

        std::vector<Choice> choices;
        choices.reserve(allow_probes ? words.size() : set.size());
        // Only a possible answer can attain 2n - 1. Small branches often finish here.
        auto solved = [&](Result r) {
            if (root) preview(r.guess);
            entry.exact = r;
            return r;
        };
        for (int a : set) {
            Choice c = measure(answers[a], set, turns, true, limit);
            if (c.lower == 2LL * n - 1 && c.squares == n)
                return solved({c.lower, c.guess, 2});
            if (c.lower < limit) choices.push_back(c);
        }
        floor = std::max<Cost>(floor, 2LL * n);
        if (floor >= limit) {
            entry.lower = floor;
            return {};
        }
        if (turns >= 3) {
            for (auto c : choices)
                if (c.squares == n + 2) return solved({c.lower, c.guess, 3});
        }
        // A word that was possible at the root may already be ruled out in this branch.
        std::vector<bool> candidate;
        if (allow_probes) {
            candidate.resize(words.size());
            for (int a : set) candidate[answers[a]] = true;
            for (size_t g = 0; g < words.size(); ++g) {
                check_cancelled();
                if (candidate[g]) continue;
                Choice c = measure(static_cast<int>(g), set, turns, false, limit);
                if (c.squares == n) return solved({c.lower, c.guess, 2});
                if (c.lower < limit) choices.push_back(c);
            }
        }
        int shown = -1;
        if (root) {
            auto initial = std::min_element(choices.begin(), choices.end(), [&](auto a, auto b) {
                if (a.squares != b.squares) return a.squares < b.squares;
                if (allow_probes && candidate[a.guess] != candidate[b.guess]) return bool(candidate[a.guess]);
                return a.guess < b.guess;
            });
            shown = initial->guess;
            preview(shown);
        }
        std::sort(choices.begin(), choices.end(), [](const Choice& a, const Choice& b) {
            return std::tie(a.lower, a.squares, a.guess) < std::tie(b.lower, b.squares, b.guess);
        });
        Result best;
        for (auto c : choices) {
            if (c.lower >= limit) break;
            Result r = turns == 2 ? Result{c.lower, c.guess, 2} : evaluate(c, set, turns, limit);
            if (r.cost < limit) {
                best = r;
                limit = r.cost;
                if (r.cost == choices.front().lower) break;
                if (root && shown != r.guess) {
                    shown = r.guess;
                    preview(shown);
                }
            }
        }
        if (best.cost == infinity) entry.lower = std::max(entry.lower, limit);
        else entry.exact = best;
        return best;
    }

    void run(int turns) {
        Set set;
        for (int a = 0; a < stride; ++a) set.push_back(a);
        Result r = solve(set, turns, infinity, true);
        check_cancelled();
        int missed = static_cast<int>(r.cost / miss);
        update(words[r.guess].text, stride - missed, r.cost % miss, missed ? 0 : r.worst);
    }
};
} // namespace

int WordleFeedback(const char* guess, const char* answer) {
    if (!guess || !answer) return -1;
    try {
        return feedback(Word(guess), Word(answer));
    } catch (const std::exception&) {
        return -1;
    }
}

void wordle::search(const char* guesses_path, std::istream& candidates, int turns,
                    const Update& update, const std::atomic_bool& cancelled) {
    if (turns < 1 || turns > 6) throw std::runtime_error("expected 1 to 6 turns");
    if (cancelled.load(std::memory_order_relaxed)) return;
    std::vector<Word> words;
    std::unordered_map<std::string, int> index;
    std::string word;
    if (guesses_path) {
        std::ifstream input(guesses_path);
        if (!input) throw std::runtime_error("could not open allowed guesses");
        while (input >> word) {
            if (!index.emplace(word, static_cast<int>(words.size())).second)
                throw std::runtime_error("duplicate allowed guess: " + word);
            words.emplace_back(word);
        }
        if (input.bad()) throw std::runtime_error("could not read allowed guesses");
    }
    Set answers;
    while (candidates >> word) {
        if (!guesses_path) {
            if (!index.emplace(word, static_cast<int>(words.size())).second)
                throw std::runtime_error("duplicate answer: " + word);
            answers.push_back(static_cast<int>(words.size()));
            words.emplace_back(word);
            continue;
        }
        auto it = index.find(word);
        if (it == index.end()) throw std::runtime_error("answer outside allowed guesses: " + word);
        if (it->second < 0) throw std::runtime_error("duplicate answer: " + word);
        answers.push_back(it->second);
        it->second = -1;
    }
    if (candidates.bad() || answers.empty()) throw std::runtime_error("expected remaining answers");
    try {
        Solver(words, answers, turns, guesses_path != nullptr, update, cancelled).run(turns);
    } catch (const Cancelled&) {
        // Undo and reset discard an in-flight proof.
    }
}
