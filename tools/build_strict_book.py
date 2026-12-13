"""Build the classic candidates-only strategy with python3 -m tools.build_strict_book."""

from collections import defaultdict
import subprocess

from session import DATA, ROOT, TURN_LIMIT, feedback


def search(answers, turns):
    output = subprocess.check_output(
        [ROOT / "wordle-engine", "--candidates-only", str(turns)],
        input=" ".join(answers), text=True,
    )
    *previews, result = output.splitlines()
    for preview in previews:
        kind, word = preview.split()
        if kind != "preview" or word not in answers:
            raise ValueError(f"Illegal preview: {preview}")
    kind, guess, total, worst = result.split()
    if kind != "optimal" or guess not in answers or not 1 <= int(worst) <= turns:
        raise ValueError(f"No legal guaranteed solution in {turns} turns: {result}")
    return guess, int(total), int(worst)


def build(answers, turns):
    if len(answers) == 1:
        return {answers[0]: [answers[0]]}

    guess, total, worst = search(answers, turns)
    groups = defaultdict(list)
    for answer in answers:
        if answer != guess:
            groups[feedback(guess, answer)].append(answer)

    paths = {guess: [guess]}
    for group in groups.values():
        # Preserve the parent's guarantee when two optimal plays tie on cost.
        for answer, path in build(group, worst - 1).items():
            paths[answer] = [guess, *path]

    costs = [len(path) for path in paths.values()]
    if (len(costs), sum(costs), max(costs)) != (len(answers), total, worst):
        raise ValueError(f"Replayed paths disagree with solver after {guess}")
    return paths


if __name__ == "__main__":
    answers = (DATA / "answers.txt").read_text().split()
    paths = build(answers, TURN_LIMIT)
    (DATA / "strict-book.txt").write_text("".join(" ".join(paths[a]) + "\n" for a in sorted(paths)))
    print(f"{len(paths)} answers, {sum(map(len, paths.values()))} guesses, {max(map(len, paths.values()))} max")
