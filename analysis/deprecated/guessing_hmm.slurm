#!/bin/bash
# Fit one variant of the per-session guessing HMM (analysis/deprecated/guessing_hmm.R),
# one session per core. Submit from the repo root on the cluster:
#   sbatch analysis/deprecated/guessing_hmm.slurm <variant> <min_guessing_run> <stay_prior_strength> <read_accuracy_prior_strength>
#   sbatch analysis/deprecated/guessing_hmm.slurm v5_difficulty_min_run 5 1 1
#SBATCH --job-name=kid-maze-guessing-hmm
#SBATCH --partition=mit_normal
#SBATCH --account=mit_general
#SBATCH --time=2:00:00
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --output=analysis/cluster/logs/%x_%j.out

set -eo pipefail
if [ "$#" -ne 4 ]; then
  echo "Usage: sbatch analysis/deprecated/guessing_hmm.slurm <variant> <min_guessing_run> <stay_prior_strength> <read_accuracy_prior_strength>" >&2
  exit 1
fi
source analysis/cluster/env.sh
Rscript analysis/deprecated/guessing_hmm.R "$1" "$2" "$3" "$4"
