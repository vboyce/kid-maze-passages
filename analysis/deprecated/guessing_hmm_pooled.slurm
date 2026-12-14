#!/bin/bash
# Fit the pooled guessing HMM (analysis/deprecated/guessing_hmm_pooled.R): 4 chains,
# 4 threads each (reduce_sum over sessions). Submit from the repo root on the cluster:
#   sbatch analysis/deprecated/guessing_hmm_pooled.slurm <variant> <min_guessing_run> <stay_prior_strength> <read_accuracy_prior_strength> <sessions>
#   sbatch analysis/deprecated/guessing_hmm_pooled.slurm pooled_v9 5 20 20 all
#SBATCH --job-name=kid-maze-guessing-hmm-pooled
#SBATCH --partition=mit_normal
#SBATCH --account=mit_general
#SBATCH --time=12:00:00
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --output=analysis/cluster/logs/%x_%j.out

set -eo pipefail
if [ "$#" -ne 5 ]; then
  echo "Usage: sbatch analysis/deprecated/guessing_hmm_pooled.slurm <variant> <min_guessing_run> <stay_prior_strength> <read_accuracy_prior_strength> <sessions>" >&2
  exit 1
fi
source analysis/cluster/env.sh
Rscript analysis/deprecated/guessing_hmm_pooled.R "$1" "$2" "$3" "$4" "$5"
