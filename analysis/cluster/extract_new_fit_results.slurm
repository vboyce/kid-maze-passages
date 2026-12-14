#!/bin/bash
# Pull the goal B Pythia-1b reliabilities and the n-gram LOO out of their fits
# on Engaging (analysis/models/extract_new_fit_results.R). Submit from the repo root on the cluster:
#   sbatch analysis/cluster/extract_new_fit_results.slurm
# Copy the result back (small) from the repo root on the local machine:
#   rsync -av engaging:kid-maze-passages/analysis/models/model_results/new_fit_results.rds analysis/models/model_results/
#SBATCH --job-name=kid-maze-new-results
#SBATCH --partition=ou_bcs_normal
#SBATCH --account=mit_general
#SBATCH --time=03:00:00
#SBATCH --cpus-per-task=1
#SBATCH --mem=48G
#SBATCH --output=analysis/cluster/logs/new_results_%x_%j.out

set -eo pipefail
source analysis/cluster/env.sh
Rscript analysis/models/extract_new_fit_results.R
