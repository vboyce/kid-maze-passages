#!/bin/bash
# Pythia unigram surprisal (analysis/predictors/pythia_unigram_surprisal.py) on one GPU.
# Uses the repo's .venv on Engaging (CUDA torch, word-predictors installed
# with pip install --no-deps -e ~/word-predictors). Submit from the repo root:
#   sbatch analysis/cluster/pythia_unigram_surprisal.slurm <size> <n_samples> <max_tokens> <seed> <k>
#   sbatch analysis/cluster/pythia_unigram_surprisal.slurm 70m 100 256 1 all
# <k>: continuations per word, "all" or an integer (see the Python script).
# Sampling can differ across GPU types; to pin one, e.g. sbatch --gres=gpu:h100:1 ...
# Writes analysis/predictors/output/pythia_unigram/<size>_n<n_samples>_L<max_tokens>_seed<seed>_k<k>.csv.
# (Files without _k<k> are from the original implementation, which scored every prefix.)
#SBATCH --job-name=kid-maze-pythia-unigram
#SBATCH --partition=ou_bcs_normal
#SBATCH --account=mit_general
#SBATCH --gres=gpu:1
#SBATCH --time=24:00:00
#SBATCH --cpus-per-task=4
#SBATCH --mem=32G
#SBATCH --output=analysis/cluster/logs/%x_%j.out

set -eo pipefail
if [ "$#" -ne 5 ]; then
  echo "Usage: sbatch analysis/cluster/pythia_unigram_surprisal.slurm <size> <n_samples> <max_tokens> <seed> <k>" >&2
  exit 1
fi
export HF_HOME=/orcd/pool/005/vboyce/huggingface
nvidia-smi --query-gpu=name,memory.total --format=csv
.venv/bin/python analysis/predictors/pythia_unigram_surprisal.py --model "$1" --n-samples "$2" \
  --max-tokens "$3" --seed "$4" --continuations-per-word "$5" --device cuda \
  --output "analysis/predictors/output/pythia_unigram/$1_n$2_L$3_seed$4_k$5.csv"
