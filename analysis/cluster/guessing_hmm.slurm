#!/bin/bash
# Fit the per-session guessing HMM (analysis/guessing_hmm.R), one session per
# core. Submit from the repo root on the cluster:
#   sbatch analysis/cluster/guessing_hmm.slurm
#SBATCH --job-name=kid-maze-guessing-hmm
#SBATCH --partition=mit_normal
#SBATCH --account=mit_general
#SBATCH --time=2:00:00
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --output=analysis/cluster/logs/%x_%j.out

set -eo pipefail
source analysis/cluster/env.sh
Rscript analysis/guessing_hmm.R
