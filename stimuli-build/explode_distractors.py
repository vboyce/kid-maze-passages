"""
Convert between sentence-level and per-word-position distractor formats.

Explode mode (default): convert distractors.csv (one row per sentence) to a
per-word-position review file with a 'rejected' column for human curation.

Collapse mode (--collapse): convert a reviewed longform file back to
distractors.csv format, reconstructing each sentence's full distractor string.
Any rows still marked rejected are an error (collapse only when curation is done).

Usage:
    python stimuli-build/explode_distractors.py stimuli/generated/distractors.csv stimuli/hand-coded/distractors_review.csv
    python stimuli-build/explode_distractors.py --collapse stimuli/hand-coded/distractors_review.csv stimuli/generated/distractors.csv
"""

import argparse
import csv
import sys
from collections import defaultdict
from pathlib import Path

LONGFORM_FIELDNAMES = ["type", "item_num", "label", "prefix", "real_word", "distractor", "options", "rejected"]


def explode(infile, outfile):
    rows = []
    with open(infile, newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            words = row["sentence"].split()
            labels = row["labels"].split()
            distractors = row["distractors"].split()

            if not (len(words) == len(labels) == len(distractors)):
                sys.exit(
                    f"Error: row mismatch for {row['type']} item {row['item_num']}: "
                    f"{len(words)} words, {len(labels)} labels, {len(distractors)} distractors"
                )

            for i, (word, label, distractor) in enumerate(zip(words, labels, distractors)):
                if distractor == "x-x-x":
                    continue
                rows.append({
                    "type": row["type"],
                    "item_num": row["item_num"],
                    "label": label,
                    "prefix": " ".join(words[:i]),
                    "real_word": word,
                    "distractor": distractor,
                    "options": "",
                    "rejected": "",
                })

    with open(outfile, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=LONGFORM_FIELDNAMES)
        writer.writeheader()
        writer.writerows(rows)

    print(f"Wrote {len(rows)} rows to {outfile}")


def collapse(infile, outfile):
    """Reconstruct sentence-level distractors.csv from a per-word-position review file."""
    # Group rows by (type, item_num), preserving insertion order
    sentences = defaultdict(list)
    sentence_meta = {}  # (type, item_num) -> type string

    with open(infile, newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            if row.get("rejected", "").strip():
                sys.exit(
                    f"Error: row still marked as rejected for {row['type']} item {row['item_num']} "
                    f"label {row['label']} — complete curation before collapsing."
                )
            key = (row["type"], row["item_num"])
            sentences[key].append(row)
            sentence_meta[key] = row["type"]

    rows = []
    for (type_val, item_num), word_rows in sentences.items():
        # Sort by label (integer) to ensure correct word order
        word_rows_sorted = sorted(word_rows, key=lambda r: int(r["label"]))

        # Reconstruct full sentence: first word is the prefix of label 1's row
        first_prefix = word_rows_sorted[0]["prefix"]
        first_word = first_prefix.split()[0] if first_prefix else word_rows_sorted[0]["prefix"]
        # Actually: prefix of label 1 = everything before position 1 = just the first word
        all_words = word_rows_sorted[0]["prefix"].split() + [r["real_word"] for r in word_rows_sorted]
        sentence = " ".join(all_words)

        # Build distractor string: x-x-x followed by distractors in label order
        distractors = ["x-x-x"] + [r["distractor"] for r in word_rows_sorted]
        distractor_sentence = " ".join(distractors)

        # Build labels string: 0 followed by labels in order
        labels = ["0"] + [r["label"] for r in word_rows_sorted]
        label_sentence = " ".join(labels)

        rows.append({
            "type": type_val,
            "item_num": item_num,
            "sentence": sentence,
            "distractors": distractor_sentence,
            "labels": label_sentence,
        })

    with open(outfile, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=["type", "item_num", "sentence", "distractors", "labels"])
        writer.writeheader()
        writer.writerows(rows)

    print(f"Collapsed {len(rows)} sentences to {outfile}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--collapse", action="store_true",
                        help="Collapse longform review file back to sentence-level distractors.csv")
    parser.add_argument("input", help="Input file")
    parser.add_argument("output", help="Output file")
    args = parser.parse_args()

    if not Path(args.input).exists():
        sys.exit(f"Error: input file not found: {args.input}")

    if args.collapse:
        collapse(args.input, args.output)
    else:
        explode(args.input, args.output)


if __name__ == "__main__":
    main()
