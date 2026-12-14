"""Unigram surprisal of the expt-1 story words from one Pythia model's own
distribution (Hopton et al. 2026), via word_predictors.unigram_surprisal.

The words are the distinct story words without outer punctuation, including
the first word of each sentence (not analyzed, but the previous word for
spillover; capitalized there, as the LM sees it). Writes one
row per word to OUTPUT (a CSV), with
  model, model_revision      as in analysis/predictors/pythia_surprisal.py
  word, unigram_surprisal    bits
  n_samples, max_tokens, seed
  continuations_per_word     "all", or k (priority-sampled; see below)
  seconds                    wall time of the whole estimate (sampling and scoring)
The estimate is from n_samples strings sampled from the model, each up to
max_tokens tokens; run with several seeds to see its sampling variability.
--continuations-per-word all scores every word at every prefix of every
string. An integer k scores the rest of each word (after its first token) at
only k prefixes, chosen by priority sampling (Hopton et al. 2026, App. I):
unbiased for the same quantity, and much cheaper for large n_samples.

Needs a GPU in practice (analysis/cluster/pythia_unigram_surprisal.slurm):
  python analysis/predictors/pythia_unigram_surprisal.py --model 70m --n-samples 100 \\
      --max-tokens 256 --seed 1 --continuations-per-word all --device cuda --output PATH
--device has no default, so a missing GPU fails instead of running on the CPU.
"""

import argparse
import csv
import time
from pathlib import Path

import torch
from word_predictors.punctuation import strip_punctuation
from word_predictors.unigram_surprisal import unigram_surprisal

from pythia_surprisal import PASSAGES_PATH, PYTHIA_SIZES, load_pythia, read_word_rows


def continuations_per_word(value):
    """--continuations-per-word: "all" (None to the library) or a positive integer."""
    if value == "all":
        return None
    if not value.isdigit() or int(value) < 1:
        raise argparse.ArgumentTypeError(f"expected 'all' or a positive integer, got {value!r}")
    return int(value)


def story_words(word_rows):
    return sorted({strip_punctuation(row["word"]) for row in word_rows})


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--model", choices=PYTHIA_SIZES, required=True)
    parser.add_argument("--n-samples", type=int, required=True)
    parser.add_argument("--max-tokens", type=int, required=True)
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--continuations-per-word", type=continuations_per_word, required=True)
    parser.add_argument("--device", choices=["cuda", "cpu"], required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.device == "cuda" and not torch.cuda.is_available():
        raise RuntimeError("--device cuda, but torch sees no GPU")

    words = story_words(read_word_rows(PASSAGES_PATH))
    model_name, revision, tokenizer, model = load_pythia(args.model)
    model.to(args.device)
    print(f"{model_name} (revision {revision}) on {args.device}: {len(words)} words, "
          f"{args.n_samples} samples of up to {args.max_tokens} tokens, seed {args.seed}, "
          f"continuations per word: {args.continuations_per_word or 'all'}", flush=True)

    start = time.monotonic()
    rows = unigram_surprisal(words, tokenizer, model, n_samples=args.n_samples,
                             max_tokens=args.max_tokens, seed=args.seed,
                             continuations_per_word=args.continuations_per_word)
    seconds = time.monotonic() - start
    assert [row["word"] for row in rows] == words

    args.output.parent.mkdir(parents=True, exist_ok=True)
    with open(args.output, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=["model", "model_revision", *rows[0], "seconds"])
        writer.writeheader()
        for row in rows:
            writer.writerow({"model": args.model, "model_revision": revision, **row,
                             "continuations_per_word": row["continuations_per_word"] or "all",
                             "seconds": round(seconds, 1)})
    print(f"Wrote {len(rows)} rows to {args.output} ({seconds:.0f} s)")


if __name__ == "__main__":
    main()
