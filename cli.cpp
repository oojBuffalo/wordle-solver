#include "engine.h"
#include <iostream>
#include <stdexcept>

int main(int argc, char** argv) {
    try {
        if (argc != 3 || std::string(argv[2]).size() != 1 || argv[2][0] < '1' || argv[2][0] > '6')
            throw std::runtime_error("usage: wordle-engine GUESSES_FILE|--candidates-only TURNS (1..6), remaining answers on stdin");
        const char* path = std::string(argv[1]) == "--candidates-only" ? nullptr : argv[1];
        wordle::search(path, std::cin, argv[2][0] - '0',
            [](const std::string& guess, int solved, int64_t total, int worst) {
                if (solved < 0) std::cout << "preview\t" << guess << std::endl;
                else if (worst) std::cout << "optimal\t" << guess << '\t' << total << '\t' << worst << '\n';
                else std::cout << "no-guarantee\t" << guess << '\t' << solved << '\t' << total << '\n';
            }, false);
        return 0;
    } catch (const std::exception& e) {
        std::cerr << e.what() << '\n';
        return 1;
    }
}
