#!/bin/bash
# Pile n-gram counts from the infini-gram API (analysis/predictors/pile_ngram_surprisal.py).
# Network-bound: one paced query at a time. Resumes from the query cache in
# analysis/predictors/output/infini_gram/ after an error; rerun the job to continue.
# Submit from the repo root on the cluster:
#   sbatch analysis/cluster/pile_ngram_surprisal.slurm
#SBATCH --job-name=kid-maze-pile-ngrams
#SBATCH --partition=mit_normal
#SBATCH --account=mit_general
#SBATCH --time=4:00:00
#SBATCH --cpus-per-task=1
#SBATCH --mem=4G
#SBATCH --output=analysis/cluster/logs/%x_%j.out

set -eo pipefail
PYTHON="$HOME/word-predictors/.venv/bin/python"
if [ ! -x "$PYTHON" ]; then
  echo "ERROR: no word-predictors environment at $PYTHON" >&2
  exit 1
fi
"$PYTHON" analysis/predictors/pile_ngram_surprisal.py
