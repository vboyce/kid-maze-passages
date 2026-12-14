#!/bin/bash
# Parameter recovery for the guessing HMM (analysis/deprecated/guessing_hmm_simulation.R),
# one simulated session per core. Submit from the repo root on the cluster:
#   sbatch analysis/deprecated/guessing_hmm_simulation.slurm <variant> <sessions_per_scenario>
#   sbatch analysis/deprecated/guessing_hmm_simulation.slurm v7_guess_faster_throughout 40
#SBATCH --job-name=kid-maze-guessing-hmm-simulation
#SBATCH --partition=mit_normal
#SBATCH --account=mit_general
#SBATCH --time=2:00:00
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --output=analysis/cluster/logs/%x_%j.out

set -eo pipefail
if [ "$#" -ne 2 ]; then
  echo "Usage: sbatch analysis/deprecated/guessing_hmm_simulation.slurm <variant> <sessions_per_scenario>" >&2
  exit 1
fi
source analysis/cluster/env.sh
Rscript analysis/deprecated/guessing_hmm_simulation.R "$1" "$2"
