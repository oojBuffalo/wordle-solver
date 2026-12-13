# Wordle data

## Classic solver dictionary

These files use the original Wordle dictionary. Each of the 2,315 answers is equally likely. Both strategies aim to solve every answer within six turns while minimizing the mean number of guesses, including the guess that solves the puzzle.

The source is [Alex Selby's solver at revision 8fd3f1b](https://github.com/alex1770/wordle/tree/8fd3f1bdf884ff6757c24ad1227dc561fab7787d). Its [MIT license](LICENSE) accompanies the data.

| File | Upstream file | Transformation |
| --- | --- | --- |
| `answers.txt` | `wordlist_orig_hidden` | Sort the 2,315 lowercase words alphabetically, one per line. |
| `guesses.txt` | `wordlist_orig_all` | Sort all 12,972 legal guesses alphabetically, including answers. |
| `book.txt` | `salet.easy.origwords.tree` | Expand the indented tree into a space-separated sequence of guesses for each answer. Sort by the last word in each sequence, which is the answer. |

## Normal-mode strategy

In `book.txt`, every word in the guess list is legal on every turn. To reconstruct the book, read the upstream tree from top to bottom. Each line overwrites the previous line starting at its first nonblank column. Truncate at the line's final feedback token. The lowercase words on the resulting line form the guess path.

Following the book from SALET solves the full dictionary in 7,920 guesses. It takes two guesses for 78 answers, three for 1,225, four for 971 and five for 41. The published lower bound of 7,920 establishes optimality for this dictionary and objective. [Cunanan and Thielscher, IJCAI 2023, section 5](https://www.ijcai.org/proceedings/2023/0615.pdf)

## Candidates-only strategy

In `strict-book.txt`, every guess must be a remaining answer consistent with every previous tile, including repeated letters. Each line is a space-separated path ending in its answer, sorted by answer. Starting with PLATE solves all 2,315 answers in 8,227 guesses. The counts for turns one through six are 1, 130, 992, 996, 170 and 26.

To rebuild and verify this book, run these commands at the repository root.

```sh
make wordle-engine
python3 -B -m tools.build_strict_book
make test
```

The generator starts with `answers.txt` and six turns. At each branch it calls `wordle-engine --candidates-only` with the remaining answers on standard input. It groups answers by feedback and gives each child one fewer turn than the parent’s proven maximum. This preserves the guarantee when equally good choices have different worst cases. Before writing the file, it checks every recommendation against the branch’s remaining answers and compares the replayed total and maximum with the solver’s result at each branch.

## Daily answer history

[Download the daily answers (CSV)](history.csv). The snapshot has one row for each of the 1,982 consecutive dates from June 19, 2021 (#0) through November 21, 2026 (#1981). `date` is the ISO puzzle date, `puzzle` is its public number, and `answer` is its English solution as recorded by NYT. Reused words have a row for each appearance.

The dates, numbers and solutions come from a collector that reads the NYT daily puzzle records. Both comparison archives agree on the canonical answers for all 1,981 overlapping dates. The first and last puzzles, the split dates, puzzle #1000, November 20, 2026, and every January 1 in the snapshot were also checked against NYT directly. [Pinned JSON](https://github.com/jeffhandley/wordlestats/blob/a8c74f567da373fa4648ec9ccc7badf76f10fde9/src/PuzzleCollector/puzzles.json) · [Collector](https://github.com/jeffhandley/wordlestats/blob/a8c74f567da373fa4648ec9ccc7badf76f10fde9/src/PuzzleCollector/Program.cs) · [Source license](LICENSE-history.txt) · [Comparison dataset](https://github.com/johnfoland/nyt-wordle-played/blob/0f1ed77fec392575fe98fba462b7a5e21cff79d6/played_5.json) · [NYT record for the final date](https://www.nytimes.com/svc/wordle/v2/2026-11-21.json)

`archive_alternate` records the second answer listed by WordleList on four dates in 2022 (#241, #284, #324 and #325). A blank means that archive lists a single answer. Some players using cached versions saw other words, including UNITE for #506, whose canonical answer was BEGIN. [Pinned WordleList records](https://github.com/eithan/wordlelist/blob/2a8483a6c11beb01106265e731b853970b959ef0/answers.txt) · [November 7 change](https://capitalizemytitle.com/the-new-york-times-changes-daily-wordle-word-ahead-of-election/)

## Five-letter word frequency

[Five-letter dictionary with frequency and title coverage (CSV)](word_frequencies.csv). The file scores every one of the 12,972 entries in `guesses.txt`, including all 1,951 distinct canonical answers in the daily archive through November 21, 2026. Rows are sorted by decreasing lowercase title coverage, then alphabetically.

The source is **SUBTLEX-US** (Marc Brysbaert and Boris New, 2009), a corpus of about 51 million words in 8,388 film and TV subtitle files. It measures English as used in scripted dialogue. [Study](https://doi.org/10.3758/BRM.41.4.977) · [Authors’ data and definitions](https://www.ugent.be/pp/experimentele-psychologie/en/research/documents/subtlexus) · [OpenLexicon attribution and CC BY-SA notice](https://openlexicon.fr/datasets-info/SUBTLEX-US/README-SUBTLEXus.html)

| Column | Meaning |
| --- | --- |
| `word` | A five-letter, lowercase ASCII entry from the classic Wordle guess dictionary. |
| `occurrences_per_million` | Sum of raw token counts over all ASCII capitalization variants, divided by 51, following the authors’ per-million convention. |
| `lowercase_title_pct` | Percentage of the 8,388 subtitle files containing the exact lowercase form at least once. Each file counts once regardless of repetition. This reduces the influence of names such as *Crane* and also omits sentence-initial capitals. |

Both metrics are rounded to two decimal places. Zero means the spelling was unobserved under that column’s counting rule. For example, EMOJI has zero recorded occurrences and still became a daily answer. The transformation uses the authors’ full raw string table (`SUBTLEXusrawdata.dat`, SHA-256 `23789b32069fb9083b5d35e210b0f3695b8127ac72aa9437f7b9383308b3291d`). The all-case counts and lowercase title counts match the authors’ `FREQcount` and `Cdlow` for all 5,893 game words in their edited table. The derived frequency data are shared under CC BY-SA. [Raw counts](https://www.ugent.be/pp/experimentele-psychologie/en/research/documents/subtlexus/subtlexus5.zip) · [Edited table](https://www.ugent.be/pp/experimentele-psychologie/en/research/documents/subtlexus/subtlexus2.zip)

### Historical check

Of 1,951 distinct archived answers, 1,919 appeared lowercase in at least one subtitle file (98.4%). Among the other 11,021 legal guesses, 3,644 did (33.1%). Across words outside the classic answer list alone, coverage was 75 of 81 archived answers and 3,221 of 10,576 other guesses.

In a retrospective prediction check on January 1 through November 21, 2026 (325 puzzles), the three groups were previously played answers, unplayed classic answers, and all other unplayed guesses. Each day used the preceding 90 days’ group counts with one pseudocount per group. Within each group, equal weights gave **11.006 bits per answer** of average log loss. Weighting each word by `1 + ln(1 + lowercase title count)` and normalizing within its group gave **10.813** (lower is better). That check scores predicted answer probabilities. The interactive solver continues to use its classic equal-probability objective.

