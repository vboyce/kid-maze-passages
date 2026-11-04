#!/bin/bash
# Pythia contextual surprisal for the expt-1 stories, every size in
# analysis/pythia_surprisal.py, on CPU. Needs ~/word-predictors/.venv (the
# word-predictors repo's environment on Engaging). Submit from the repo root
# on the cluster:
#   sbatch analysis/cluster/pythia_surprisal.slurm
#SBATCH --job-name=kid-maze-pythia
#SBATCH --partition=mit_normal
#SBATCH --account=mit_general
#SBATCH --time=4:00:00
#SBATCH --cpus-per-task=8
# pythia-2.8b in fp32 is ~11 GB, loaded one model at a time.
#SBATCH --mem=32G
#SBATCH --output=analysis/cluster/logs/%x_%j.out

set -eo pipefail
export HF_HOME=/orcd/pool/005/vboyce/huggingface
PYTHON="$HOME/word-predictors/.venv/bin/python"
if [ ! -x "$PYTHON" ]; then
  echo "ERROR: no word-predictors environment at $PYTHON" >&2
  exit 1
fi
# -P: see analysis/pythia_surprisal.py
"$PYTHON" -P analysis/pythia_surprisal.py
