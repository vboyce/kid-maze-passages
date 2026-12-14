#!/bin/bash
# Pull each child's coefficients out of one exploratory fit on Engaging
# (analysis/models/extract_child_effects.R). Submit from the repo root on the cluster:
#   sbatch analysis/cluster/extract_child_effects.slurm <fit name> [adults]
# e.g. x_lm_pythia_1b_linear_lognormal or x_full_predictors_linear_lognormal.
# Copy the result back (small) from the repo root on the local machine:
#   rsync -av engaging:kid-maze-passages/analysis/models/model_results/child_effects/ analysis/models/model_results/child_effects/
#   rsync -av engaging:kid-maze-passages/analysis/models/model_results/adults/child_effects/ analysis/models/model_results/adults/child_effects/
#SBATCH --job-name=kid-maze-child-effects
#SBATCH --partition=ou_bcs_normal
#SBATCH --account=mit_general
#SBATCH --time=01:00:00
#SBATCH --cpus-per-task=1
#SBATCH --mem=24G
#SBATCH --output=analysis/cluster/logs/child_effects_%x_%j.out

set -eo pipefail
if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "Usage: sbatch analysis/cluster/extract_child_effects.slurm <fit name> [adults]" >&2
  exit 1
fi
source analysis/cluster/env.sh
Rscript analysis/models/extract_child_effects.R "$@"
