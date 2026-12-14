#!/bin/bash
# Fit one pre-registered model on Engaging (4 chains x 4 threads). Submit from
# the repo root on the cluster:
#   sbatch analysis/cluster/fit_model.slurm <name> [adults]
#   sbatch analysis/cluster/fit_model.slurm b_two_task
#   sbatch analysis/cluster/fit_model.slurm b_two_task adults   # fit to the adult control
# Names: Rscript analysis/models/fit_prereg_models.R list. To submit all of them, use
# analysis/cluster/submit_all.sh.
#SBATCH --job-name=kid-maze-fit
#SBATCH --partition=ou_bcs_normal
#SBATCH --account=mit_general
#SBATCH --time=24:00:00
#SBATCH --cpus-per-task=16
# Memory: full-data LOO needs a ~11 GB log-likelihood matrix (16000 draws), plus
# copies. At 64G, 14 of 16 goal-C jobs were killed during LOO (2026-10-16).
#SBATCH --mem=128G
#SBATCH --output=analysis/cluster/logs/fit_%x_%j.out

set -eo pipefail
if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "Usage: sbatch analysis/cluster/fit_model.slurm <name> [adults]" >&2
  exit 1
fi
source analysis/cluster/env.sh
echo "Fitting: $*"
# fit_prereg_models.R checks the optional second argument
Rscript analysis/models/fit_prereg_models.R model "$@"
