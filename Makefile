CXXFLAGS ?= -O3 -Wall -Wextra -Wpedantic
PYTHON ?= python3

wordle-engine: engine.cpp cli.cpp engine.h
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 engine.cpp cli.cpp $(LDFLAGS) -o $@

.PHONY: play test
play: wordle-engine
	@$(PYTHON) -B ui.py

test: wordle-engine
	$(PYTHON) -B -m unittest discover -s tests -v
