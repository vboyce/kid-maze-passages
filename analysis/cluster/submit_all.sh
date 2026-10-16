#!/bin/bash
# Submit one fit_model.slurm job per pre-registered model (goal B + 16 goal C).
# Run from the repo root on the cluster:
#   bash analysis/cluster/submit_all.sh
#
# Copying to and from Engaging, from the repo root on the local machine:
#   rsync -avR analysis/fit_prereg_models.R analysis/cluster/ data_clean/model_data.csv \
#     kid-maze-passages.Rproj engaging:kid-maze-passages/
#   rsync -av engaging:kid-maze-passages/analysis/models/full/ analysis/models/full/

set -eo pipefail
source analysis/cluster/env.sh
mkdir -p analysis/cluster/logs
model_names=$(Rscript analysis/fit_prereg_models.R list)
n_models=$(echo "$model_names" | wc -l)
if [ "$n_models" -ne 17 ]; then
  echo "ERROR: expected 17 model names, got $n_models" >&2
  exit 1
fi
for name in $model_names; do
  sbatch --job-name="$name" analysis/cluster/fit_model.slurm "$name"
done
