#!/bin/bash
# Submit one fit_model.slurm job per pre-registered model. Run from the repo
# root on the cluster:
#   bash analysis/cluster/submit_all.sh        # goal B + the 24 goal C models (25 jobs)
#   bash analysis/cluster/submit_all.sh d      # goal D: 16 goal C models x 2 age halves,
#                                              # plus the two age-interaction models (34 jobs)
#   bash analysis/cluster/submit_all.sh adults # the adult control: goal B, the 24 goal C
#                                              # models and the 26 exploratory ones (51 jobs)
#
# Copying to and from Engaging, from the repo root on the local machine:
#   rsync -avR analysis/models/fit_prereg_models.R analysis/cluster/ analysis/models/data_for_models/model_data.csv \
#     kid-maze-passages.Rproj engaging:kid-maze-passages/
#   rsync -av engaging:kid-maze-passages/analysis/models/model_results/full/ analysis/models/model_results/full/
#   rsync -av engaging:kid-maze-passages/analysis/models/model_results/goal_d/ analysis/models/model_results/goal_d/
# The adults also need the children's data files (their predictors are z-scored
# with the children's means and SDs):
#   rsync -avR analysis/models/fit_prereg_models.R analysis/cluster/ analysis/models/data_for_models/model_data.csv \
#     analysis/models/data_for_models/adult_model_data.csv analysis/models/data_for_models/lm_model_data_*.csv analysis/models/data_for_models/adult_lm_model_data_*.csv \
#     kid-maze-passages.Rproj engaging:kid-maze-passages/
#   rsync -av engaging:kid-maze-passages/analysis/models/model_results/adults/ analysis/models/model_results/adults/

set -eo pipefail
source analysis/cluster/env.sh
mkdir -p analysis/cluster/logs
reader_group_args=()
job_prefix=""
case "${1:-}" in
  "") list_command=list; expected_models=25 ;;
  d) list_command=list-d; expected_models=34 ;;
  adults) list_command=list-adults; expected_models=51; reader_group_args=(adults); job_prefix="adults_" ;;
  *) echo "Usage: bash analysis/cluster/submit_all.sh [d | adults]" >&2; exit 1 ;;
esac
model_names=$(Rscript analysis/models/fit_prereg_models.R "$list_command")
n_models=$(echo "$model_names" | wc -l)
if [ "$n_models" -ne "$expected_models" ]; then
  echo "ERROR: expected $expected_models model names, got $n_models" >&2
  exit 1
fi
# Every job links against CmdStan's main_threads.o. If it doesn't exist yet,
# all jobs try to build it at once and some link a half-written copy (this
# broke 4 of 17 jobs on 2026-10-15). Build it first by compiling any model.
cmdstan_dir=$(Rscript -e 'cat(cmdstanr::cmdstan_path())')
if [ ! -s "$cmdstan_dir/src/cmdstan/main_threads.o" ]; then
  echo "ERROR: $cmdstan_dir/src/cmdstan/main_threads.o is missing. Fit one model" >&2
  echo "first (sbatch analysis/cluster/fit_model.slurm b_two_task), then run this." >&2
  exit 1
fi
for name in $model_names; do
  sbatch --job-name="$job_prefix$name" analysis/cluster/fit_model.slurm "$name" "${reader_group_args[@]}"
done
