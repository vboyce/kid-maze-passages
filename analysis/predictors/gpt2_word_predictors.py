"""Word-level predictors for a set of stories: GPT-2 surprisal, word
frequency, and length.

By default, reads the two expt-1 stories from data/expt1/passages.csv
(written by analysis/data_prep/import_data.R) and writes analysis/predictors/output/word_predictors.csv.
Other stories in the same format (columns topic, sentence, word_position,
word) can be given with --passages, --output and --n-stories; e.g. the
Natural Stories texts from analysis/data_prep/import_nsmaze.R. Writes one row per word
(topic, sentence, word_position), with:
  length          characters, excluding punctuation at the start/end of the
                  word ("ever." -> 4, "T-rex" -> 5)
  zipf_frequency  wordfreq's Zipf frequency (log10 per billion words) of the
                  word without its outer punctuation; empty if wordfreq
                  doesn't know the word
  surprisal       GPT-2 surprisal in bits, summed over the word's tokens,
                  given the whole story so far (the story is read in order,
                  so earlier sentences are context). Includes attached
                  punctuation, as the model sees it. A story longer than
                  GPT-2's context (1024 tokens) is scored in overlapping
                  windows, so each token has at least the previous
                  CONTEXT_WINDOW - WINDOW_STRIDE tokens as context, rather
                  than the whole story. The expt-1 stories fit in one window.
  n_tokens        how many GPT-2 tokens the word is split into

With --full-context (expt-1 only: exactly two stories), writes
analysis/predictors/output/word_predictors_full_context.csv instead: GPT-2 surprisal for each
word in each reading order, with everything the child had read in the
session as context. One row per word and order (topic, sentence,
word_position, read_after), with:
  read_after      the story read before this one, or empty if this story was
                  read first
  surprisal       as above; when the story was read second, the context is
                  the other story followed by this story so far. The two
                  stories are joined with a space, as continuous text: there
                  is no title or heading between them in the experiment.
  n_tokens        as above
Rows with read_after empty have the same surprisal as word_predictors.csv.

Run from the project root:
  .venv/bin/python analysis/predictors/gpt2_word_predictors.py
  .venv/bin/python analysis/predictors/gpt2_word_predictors.py --passages data/nsmaze/passages.csv \
      --output analysis/predictors/output/nsmaze_word_predictors.csv --n-stories 10
  .venv/bin/python analysis/predictors/gpt2_word_predictors.py --full-context
"""

import argparse
import csv
import math
from collections import defaultdict
from pathlib import Path

import torch
from transformers import GPT2LMHeadModel, GPT2TokenizerFast
from wordfreq import zipf_frequency

PROJECT_ROOT = Path(__file__).resolve().parents[2]
PASSAGES_PATH = PROJECT_ROOT / "data" / "expt1" / "passages.csv"
OUTPUT_PATH = PROJECT_ROOT / "analysis" / "predictors" / "output" / "word_predictors.csv"
FULL_CONTEXT_OUTPUT_PATH = PROJECT_ROOT / "analysis" / "predictors" / "output" / "word_predictors_full_context.csv"
MODEL_NAME = "gpt2"
PUNCTUATION = ".,;:!?\"'()"
# For stories longer than GPT-2's context: windows of CONTEXT_WINDOW tokens,
# each starting WINDOW_STRIDE tokens after the last.
CONTEXT_WINDOW = 1024
WINDOW_STRIDE = 512


def strip_punctuation(word):
    return word.strip(PUNCTUATION + "‘’“”")


def read_stories(path, n_stories):
    """Return {topic: [word, ...]} with words in reading order."""
    rows = defaultdict(list)
    with open(path, newline="") as f:
        for row in csv.DictReader(f):
            rows[row["topic"]].append(
                (int(row["sentence"]), int(row["word_position"]), row["word"])
            )
    stories = {}
    for topic, words in rows.items():
        words.sort()
        keys = [(s, p) for s, p, _ in words]
        assert len(set(keys)) == len(keys), f"{topic}: duplicate (sentence, word_position)"
        stories[topic] = words
    assert len(stories) == n_stories, f"expected {n_stories} stories, got {sorted(stories)}"
    return stories


def token_log_probs(token_ids, model):
    """Natural-log probability of each token given the tokens before it (None
    for the first token). A sequence that fits in CONTEXT_WINDOW is scored in
    one pass. A longer one is scored in windows starting every WINDOW_STRIDE
    tokens; each window scores only the tokens the previous window didn't."""
    assert CONTEXT_WINDOW <= model.config.n_positions
    n = len(token_ids)
    log_probs = [None] * n
    start = 0
    while True:
        end = min(start + CONTEXT_WINDOW, n)
        with torch.no_grad():
            logits = model(torch.tensor([token_ids[start:end]])).logits[0]
        window_log_probs = torch.log_softmax(logits, dim=-1)
        # the first token not yet scored: 1 in the first window, else the
        # previous window's end
        first_unscored = 1 if start == 0 else start - WINDOW_STRIDE + CONTEXT_WINDOW
        for i in range(first_unscored, end):
            log_probs[i] = window_log_probs[i - start - 1, token_ids[i]].item()
        if end == n:
            break
        start += WINDOW_STRIDE
    assert all(lp is not None for lp in log_probs[1:])
    return log_probs


def story_surprisals(words, tokenizer, model):
    """Surprisal (bits) and token count for each word, with the story so far as context."""
    # Each word is tokenized with its preceding space, as GPT-2 sees running
    # text; the story starts after GPT-2's <|endoftext|> token.
    word_tokens = [
        tokenizer.encode(word if i == 0 else " " + word) for i, word in enumerate(words)
    ]
    assert all(len(t) > 0 for t in word_tokens)
    token_ids = [tokenizer.bos_token_id] + [t for tokens in word_tokens for t in tokens]
    # The concatenated word tokens must be how GPT-2 would tokenize the whole text.
    assert token_ids[1:] == tokenizer.encode(" ".join(words)), "word-by-word tokenization differs"

    log_probs = token_log_probs(token_ids, model)

    results = []
    position = 1  # index in token_ids of the current word's first token
    for tokens in word_tokens:
        surprisal = 0.0
        for token in tokens:
            assert token_ids[position] == token
            surprisal -= log_probs[position] / math.log(2)
            position += 1
        results.append((surprisal, len(tokens)))
    assert position == len(token_ids)
    return results


def full_context_rows(stories, tokenizer, model):
    """Rows for word_predictors_full_context.csv: each story's surprisals when
    read first (story alone) and when read second (after the other story)."""
    assert len(stories) == 2, f"--full-context needs exactly two stories, got {sorted(stories)}"
    rows = []
    for topic, entries in stories.items():
        (other_topic,) = [t for t in stories if t != topic]
        words = [w for _, _, w in entries]
        other_words = [w for _, _, w in stories[other_topic]]
        alone = story_surprisals(words, tokenizer, model)
        after_other = story_surprisals(other_words + words, tokenizer, model)[len(other_words):]
        for read_after, surprisals in [("", alone), (other_topic, after_other)]:
            for (sentence, word_position, word), (surprisal, n_tokens) in zip(entries, surprisals):
                rows.append({
                    "topic": topic,
                    "sentence": sentence,
                    "word_position": word_position,
                    "word": word,
                    "read_after": read_after,
                    "surprisal": round(surprisal, 4),
                    "n_tokens": n_tokens,
                })
    return rows


def write_rows(rows, path):
    with open(path, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    print(f"Wrote {len(rows)} rows to {path}")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--passages", type=Path, default=PASSAGES_PATH)
    parser.add_argument("--output", type=Path, default=None,
                        help=f"default {OUTPUT_PATH}, or {FULL_CONTEXT_OUTPUT_PATH} with --full-context")
    parser.add_argument("--n-stories", type=int, default=2)
    parser.add_argument("--full-context", action="store_true",
                        help="surprisal with the whole session so far as context (see above)")
    args = parser.parse_args()

    stories = read_stories(args.passages, args.n_stories)
    tokenizer = GPT2TokenizerFast.from_pretrained(MODEL_NAME)
    model = GPT2LMHeadModel.from_pretrained(MODEL_NAME)
    model.eval()

    if args.full_context:
        write_rows(full_context_rows(stories, tokenizer, model),
                   args.output or FULL_CONTEXT_OUTPUT_PATH)
        return

    out_rows = []
    unknown_frequency = []
    for topic, entries in stories.items():
        words = [w for _, _, w in entries]
        surprisals = story_surprisals(words, tokenizer, model)
        for (sentence, word_position, word), (surprisal, n_tokens) in zip(entries, surprisals):
            bare = strip_punctuation(word)
            assert bare, f"{topic} {sentence}.{word_position}: {word!r} is all punctuation"
            zipf = zipf_frequency(bare, "en")
            if zipf == 0:
                unknown_frequency.append(f"{topic} {sentence}.{word_position} {word!r}")
            out_rows.append({
                "topic": topic,
                "sentence": sentence,
                "word_position": word_position,
                "word": word,
                "length": len(bare),
                "zipf_frequency": zipf if zipf > 0 else "",
                "surprisal": round(surprisal, 4),
                "n_tokens": n_tokens,
            })

    write_rows(out_rows, args.output or OUTPUT_PATH)
    if unknown_frequency:
        print(f"{len(unknown_frequency)} word(s) unknown to wordfreq (frequency left empty):")
        print("\n".join("  " + w for w in unknown_frequency))


if __name__ == "__main__":
    main()
