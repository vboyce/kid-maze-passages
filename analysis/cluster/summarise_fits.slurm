#!/bin/bash
# Summarise saved fits on Engaging with analysis/models/summarise_prereg_fits.R, for
# fits too big to summarise locally (the predictor-source models, x). Submit
# from the repo root on the cluster:
#   sbatch analysis/cluster/summarise_fits.slurm x
# To wait for fit jobs first: sbatch --dependency=afterok:<job>:<job> ...
# Copy the summaries back (small) from the repo root on the local machine:
#   rsync -av engaging:kid-maze-passages/analysis/models/model_results/exploratory_summaries/ analysis/models/model_results/exploratory_summaries/
#SBATCH --job-name=kid-maze-summarise
#SBATCH --partition=ou_bcs_normal
#SBATCH --account=mit_general
#SBATCH --time=04:00:00
#SBATCH --cpus-per-task=2
#SBATCH --mem=48G
#SBATCH --output=analysis/cluster/logs/summarise_%x_%j.out

set -eo pipefail
if [ "$#" -gt 1 ]; then
  echo "Usage: sbatch analysis/cluster/summarise_fits.slurm [d | x]" >&2
  exit 1
fi
source analysis/cluster/env.sh
Rscript analysis/models/summarise_prereg_fits.R "$@"
