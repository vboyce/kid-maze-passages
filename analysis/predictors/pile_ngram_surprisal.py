"""N-gram surprisal of the expt-1 story words from the Pile, the training
corpus of the Pythia models in analysis/predictors/pythia_surprisal.py.

Reads data/expt1/passages.csv and writes analysis/predictors/output/pile_ngram_surprisal.csv:
one row per word and n-gram order (1 to MAX_ORDER), from
word_predictors.ngram_surprisal (Stupid Backoff), with the n-gram used, its
counts, and ngram_surprisal (bits; empty for a word the Pile never has).
Counts are whole-word counts from the infini-gram API's Pile-train index
(word_predictors.infini_gram); n-grams don't cross sentence boundaries.

Settings, as Michaelov & Levy (2026): alpha = 0.4, orders 1-5. Unlike them,
the unigram level divides by an estimate of the Pile's total words, not
tokens (see PILE_TOTAL_WORDS_ESTIMATE).

Queries are paced (one per QUERY_INTERVAL seconds) and cached in
analysis/predictors/output/infini_gram/ (gitignored), so a rerun after an error resumes.
The first run takes about two hours.

Run from the project root, in the word-predictors environment:
  python analysis/predictors/pile_ngram_surprisal.py
"""

import csv
from pathlib import Path

from word_predictors.infini_gram import (
    PILE_TRAIN_INDEX,
    cached_post,
    infini_gram_counts,
    paced_post,
    post_json,
)
from word_predictors.ngram_surprisal import needed_ngrams, ngram_surprisal

PROJECT_ROOT = Path(__file__).resolve().parents[2]
PASSAGES_PATH = PROJECT_ROOT / "data" / "expt1" / "passages.csv"
OUTPUT_PATH = PROJECT_ROOT / "analysis" / "predictors" / "output" / "pile_ngram_surprisal.csv"
CACHE_PATH = PROJECT_ROOT / "analysis" / "predictors" / "output" / "infini_gram" / "pile_train_ntd.jsonl"
N_STORIES = 2
MAX_ORDER = 5
ALPHA = 0.4
# At 1 s, the API answered HTTP 403 after 514 queries (2026-11-04).
QUERY_INTERVAL = 3.0
# Estimate (word-predictors docs/design.md, 2026-11-03): word-start tokens are
# 45.6% of a 1000-token sample of the index's 383.3B tokens (95% CI ~163-187B
# words). Only relative frequency matters here, so an estimate is enough.
PILE_TOTAL_WORDS_ESTIMATE = 175_000_000_000


def read_word_rows(path):
    with open(path, newline="") as f:
        rows = [
            {key: row[key] for key in ("topic", "sentence", "word_position", "word")}
            for row in csv.DictReader(f)
        ]
    topics = {row["topic"] for row in rows}
    assert len(topics) == N_STORIES, f"expected {N_STORIES} stories, got {sorted(topics)}"
    return rows


def write_rows(rows, path):
    with open(path, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    print(f"Wrote {len(rows)} rows to {path}")


def main():
    word_rows = read_word_rows(PASSAGES_PATH)
    ngrams = needed_ngrams(word_rows, MAX_ORDER)
    print(f"{len(ngrams)} n-grams to count (cache: {CACHE_PATH})")
    CACHE_PATH.parent.mkdir(parents=True, exist_ok=True)
    post = cached_post(paced_post(post_json, QUERY_INTERVAL), CACHE_PATH)
    counts, details = infini_gram_counts(ngrams, PILE_TRAIN_INDEX, post=post)

    rows = ngram_surprisal(word_rows, counts, PILE_TOTAL_WORDS_ESTIMATE, MAX_ORDER, ALPHA)
    for row in rows:
        ngram = tuple(row["ngram"].split(" "))
        row["approx"] = details[ngram]["approx"]
        row["token_sequence_count"] = details[ngram]["token_sequence_count"]
    assert len(rows) == len(word_rows) * MAX_ORDER, f"{len(rows)} rows for {len(word_rows)} words"
    write_rows(rows, OUTPUT_PATH)

    unseen = sorted({row["word"] for row in rows if row["ngram_surprisal"] is None})
    print(f"{len(unseen)} word(s) never in the Pile as whole words: {unseen}")


if __name__ == "__main__":
    main()
