"""Contextual surprisal from Pythia models of several sizes, for the expt-1 stories.

Reads data/expt1/passages.csv and writes analysis/predictors/output/pythia_surprisal.csv: one
row per model and word, with
  model           Pythia size, e.g. "160m"
  model_revision  the Hugging Face commit the weights came from
  topic, sentence, word_position, word
  surprisal       bits, summed over the word's tokens, with the story so far
                  (not the other story) as context, as in word_predictors.csv
  n_tokens        how many Pythia tokens the word is split into (the same
                  tokenizer for every size)
Surprisal comes from word-predictors (word_predictors.contextual_surprisal),
not rounded.

Standard (not deduped) Pythia, final checkpoint (the main branch): the
infini-gram index of the Pile is the standard Pile, so these are the models
whose training data the n-gram counts describe.

Run from the project root, in the word-predictors environment (on Engaging:
analysis/cluster/pythia_surprisal.slurm):
  python analysis/predictors/pythia_surprisal.py [--models 14m 70m] [--output PATH]
"""

import argparse
import csv
import math
from pathlib import Path

from huggingface_hub import snapshot_download
from word_predictors.contextual_surprisal import (
    contextual_surprisal,
    load_causal_lm,
    model_context_window,
)

PROJECT_ROOT = Path(__file__).resolve().parents[2]
PASSAGES_PATH = PROJECT_ROOT / "data" / "expt1" / "passages.csv"
OUTPUT_PATH = PROJECT_ROOT / "analysis" / "predictors" / "output" / "pythia_surprisal.csv"
PYTHIA_SIZES = ["14m", "31m", "70m", "160m", "410m", "1b", "1.4b", "2.8b"]
N_STORIES = 2
# The stories fit in one context window (checked below), so the stride never
# comes into play; it's required by contextual_surprisal.
WINDOW_STRIDE = 1024
# Files to download: config, tokenizer and safetensors weights, not the
# duplicate pytorch_model.bin.
MODEL_FILES = ["*.json", "*.safetensors"]


def read_word_rows(path):
    with open(path, newline="") as f:
        rows = [
            {key: row[key] for key in ("topic", "sentence", "word_position", "word")}
            for row in csv.DictReader(f)
        ]
    topics = {row["topic"] for row in rows}
    assert len(topics) == N_STORIES, f"expected {N_STORIES} stories, got {sorted(topics)}"
    return rows


def story_token_counts(surprisal_rows):
    totals = {}
    for row in surprisal_rows:
        totals[row["topic"]] = totals.get(row["topic"], 0) + row["n_tokens"]
    return totals


def load_pythia(size):
    """(model name, revision, tokenizer, model) for the final checkpoint of a
    standard Pythia model, in float32 on the CPU. Also used by
    analysis/predictors/pythia_unigram_surprisal.py."""
    model_name = f"EleutherAI/pythia-{size}"
    # The snapshot folder is named by the commit, which records exactly which
    # weights were used.
    snapshot = Path(snapshot_download(model_name, revision="main", allow_patterns=MODEL_FILES))
    tokenizer, model = load_causal_lm(str(snapshot))
    return model_name, snapshot.name, tokenizer, model


def score_model(size, word_rows):
    model_name, revision, tokenizer, model = load_pythia(size)
    rows = contextual_surprisal(word_rows, tokenizer, model, window_stride=WINDOW_STRIDE)
    assert len(rows) == len(word_rows), f"{model_name}: {len(rows)} rows for {len(word_rows)} words"
    bad = [row for row in rows if not (math.isfinite(row["surprisal"]) and row["surprisal"] >= 0)]
    assert not bad, f"{model_name}: surprisal not finite and >= 0 for {bad[:5]}"
    # +1 for BOS: the whole story must be context for its last word
    window = model_context_window(model.config)
    too_long = {topic: n for topic, n in story_token_counts(rows).items() if n + 1 > window}
    assert not too_long, f"{model_name}: stories longer than the {window}-token window: {too_long}"
    print(f"{model_name} (revision {revision}): {len(rows)} words")
    return [{"model": size, "model_revision": revision, **row} for row in rows]


def check_same_tokenization(rows_by_model):
    def n_tokens(rows):
        return [(r["topic"], r["sentence"], r["word_position"], r["n_tokens"]) for r in rows]

    first_size, first_rows = next(iter(rows_by_model.items()))
    for size, rows in rows_by_model.items():
        assert n_tokens(rows) == n_tokens(first_rows), (
            f"pythia-{size} tokenizes the words differently from pythia-{first_size}"
        )


def write_rows(rows, path):
    with open(path, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    print(f"Wrote {len(rows)} rows to {path}")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--models", nargs="+", choices=PYTHIA_SIZES, default=PYTHIA_SIZES)
    parser.add_argument("--output", type=Path, default=OUTPUT_PATH)
    args = parser.parse_args()

    word_rows = read_word_rows(PASSAGES_PATH)
    rows_by_model = {size: score_model(size, word_rows) for size in args.models}
    check_same_tokenization(rows_by_model)
    write_rows([row for rows in rows_by_model.values() for row in rows], args.output)


if __name__ == "__main__":
    main()
