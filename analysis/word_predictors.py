"""Word-level predictors for the two expt-1 stories: GPT-2 surprisal, word
frequency, and length.

Reads data_clean/passages.csv (written by analysis/import_data.R) and writes
data_clean/word_predictors.csv, one row per word (topic, sentence,
word_position), with:
  length          characters, excluding punctuation at the start/end of the
                  word ("ever." -> 4, "T-rex" -> 5)
  zipf_frequency  wordfreq's Zipf frequency (log10 per billion words) of the
                  word without its outer punctuation; empty if wordfreq
                  doesn't know the word
  surprisal       GPT-2 surprisal in bits, summed over the word's tokens,
                  given the whole story so far (the story is read in order,
                  so earlier sentences are context). Includes attached
                  punctuation, as the model sees it.
  n_tokens        how many GPT-2 tokens the word is split into

Run from the project root:  .venv/bin/python analysis/word_predictors.py
"""

import csv
import math
from collections import defaultdict
from pathlib import Path

import torch
from transformers import GPT2LMHeadModel, GPT2TokenizerFast
from wordfreq import zipf_frequency

PROJECT_ROOT = Path(__file__).resolve().parent.parent
PASSAGES_PATH = PROJECT_ROOT / "data_clean" / "passages.csv"
OUTPUT_PATH = PROJECT_ROOT / "data_clean" / "word_predictors.csv"
MODEL_NAME = "gpt2"
PUNCTUATION = ".,;:!?\"'()"


def strip_punctuation(word):
    return word.strip(PUNCTUATION + "‘’“”")


def read_stories(path):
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
    assert len(stories) == 2, f"expected 2 stories, got {sorted(stories)}"
    return stories


def story_surprisals(words, tokenizer, model):
    """Surprisal (bits) and token count for each word, with the story so far as context."""
    # Each word is tokenized with its preceding space, as GPT-2 sees running
    # text; the story starts after GPT-2's <|endoftext|> token.
    word_tokens = [
        tokenizer.encode(word if i == 0 else " " + word) for i, word in enumerate(words)
    ]
    assert all(len(t) > 0 for t in word_tokens)
    token_ids = [tokenizer.bos_token_id] + [t for tokens in word_tokens for t in tokens]
    assert len(token_ids) <= model.config.n_positions, (
        f"story is {len(token_ids)} tokens, longer than GPT-2's context"
    )
    # The concatenated word tokens must be how GPT-2 would tokenize the whole text.
    assert token_ids[1:] == tokenizer.encode(" ".join(words)), "word-by-word tokenization differs"

    with torch.no_grad():
        logits = model(torch.tensor([token_ids])).logits[0]
    log_probs = torch.log_softmax(logits, dim=-1)

    results = []
    position = 1  # index in token_ids of the current word's first token
    for tokens in word_tokens:
        surprisal = 0.0
        for token in tokens:
            surprisal -= log_probs[position - 1, token].item() / math.log(2)
            position += 1
        results.append((surprisal, len(tokens)))
    assert position == len(token_ids)
    return results


def main():
    stories = read_stories(PASSAGES_PATH)
    tokenizer = GPT2TokenizerFast.from_pretrained(MODEL_NAME)
    model = GPT2LMHeadModel.from_pretrained(MODEL_NAME)
    model.eval()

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

    with open(OUTPUT_PATH, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(out_rows[0]))
        writer.writeheader()
        writer.writerows(out_rows)

    print(f"Wrote {len(out_rows)} words to {OUTPUT_PATH}")
    if unknown_frequency:
        print(f"{len(unknown_frequency)} word(s) unknown to wordfreq (frequency left empty):")
        print("\n".join("  " + w for w in unknown_frequency))


if __name__ == "__main__":
    main()
