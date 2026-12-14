# kid-maze-passages

Experiment 1 of kid-maze: an A-maze reading study with children aged 8–12 on
[Children Helping Science](https://childrenhelpingscience.com/) (CHS). Each child read two
short expository passages (whales, dinosaurs) in the A-maze task. An adult control ran the
same materials on Prolific.

Data collection is over. The commit tagged `expt1-as-run` is the repo as it was when the
study ran. Experiment 2 is being built in [jspsych-maze](https://github.com/vboyce/jspsych-maze),
starting from its kid-maze demo.

## Layout

| Folder | What's in it |
|---|---|
| `experiment/expt1/` | The child study as run on CHS (jsPsych source, styles, assets, vitest tests); `chs_bundle/` is the bundle uploaded to CHS |
| `experiment/expt1_adult/` | The adult version; `deploy/` is the build published on GitHub Pages |
| `stimuli/` | `source/` (texts, distractor-generator parameters, images, source articles), `hand-coded/` (hand review of the distractors), `generated/` (built stimulus files), `build/` (scripts that build the stimuli and the CHS bundle) |
| `data/` | Participant data by experiment: `expt1/` (kids, de-identified), `expt1_adult/` (adults; `raw/` not in git), `nsmaze/` (adult Natural Stories Maze, for comparison). The kids' raw data is in `data/identifiable/`, not in git |
| `analysis/data_prep/` | Import and exclusions: writes `data/` |
| `analysis/predictors/` | Language-model and corpus predictors per word; results in `output/` |
| `analysis/models/` | Model input files (`data_for_models/`), brms fit scripts, summaries; fits and summaries in `model_results/` (not in git) |
| `analysis/cluster/` | SLURM scripts for Engaging (predictors and fits) |
| `analysis/reports/` | Report sources (`.Rmd`) and the rendered `.html` |
| `analysis/deprecated/` | Dead ends (guessing HMMs, adult sample-size planning), kept for the record, not kept runnable |
| `analysis/preregistration/` | The pre-registration ([OSF pzhy8](https://osf.io/pzhy8/)) |
| `analysis/docs/` | Analysis plan, progress and TODO |
| `write-ups/` | One folder per paper or talk, with its figure scripts; `presentation_figures/` for one-off talk figures |
| `notes/` | Known issues with expt 1 (`notes/TODO.md`) |
| `deprecated/` | Superseded files from before the analysis |

## Analysis files

`analysis/data_prep/`
- `import_data.R`: kids' CHS export → `data/expt1/` (reads `data/identifiable/expt1/`)
- `import_adult.R`: adults' Proliferate export → `data/expt1_adult/`
- `import_nsmaze.R`: Natural Stories Maze data (downloaded) → `data/nsmaze/`
- `exclusions.R`: the exclusion rules, used by the reports and `make_model_data.R`

`analysis/predictors/` (outputs in `output/`)
- `gpt2_word_predictors.py`: length, frequency (wordfreq) and GPT-2 surprisal → `word_predictors.csv` (`--full-context`: `word_predictors_full_context.csv`; also used for `nsmaze_word_predictors.csv`)
- `pythia_surprisal.py`: contextual surprisal from the 8 Pythia sizes → `pythia_surprisal.csv`
- `pythia_unigram_surprisal.py`: Pythia unigram surprisal, one run per size and seed → `output/pythia_unigram/`
- `combine_pythia_unigram.R`: combines those runs → `pythia_unigram_surprisal.csv`
- `pile_ngram_surprisal.py`: Pile n-gram surprisal (infini-gram) → `pile_ngram_surprisal.csv`

`analysis/models/` (inputs in `data_for_models/`, fits and summaries in `model_results/`)
- `make_model_data.R`: one row per analysed word, with predictors → `model_data.csv`
- `make_adult_model_data.R`: the same for the adults → `adult_model_data.csv`
- `make_lm_model_data.R <set> [adults]`: model data with one set of LM predictors → `[adult_]lm_model_data_<set>.csv`
- `fit_prereg_models.R`: every brms model: pre-registered goals B, C, D, and the exploratory models (goal B fix, LM predictor sources, n-gram window), for kids and adults
- `fit_pythia_1b_children.R`: standalone copy of the kids' full Pythia-1b model, for sharing
- `summarise_prereg_fits.R`: fits → small summaries the reports read
- `prereg_bins.R`: word bins for the posterior-prediction plots
- `extract_child_effects.R`: per-reader coefficients from one fit, for `child_slopes.Rmd`
- `extract_new_fit_results.R`: reliability results from the goal B Pythia-1b fits, for `adult_child_comparison.Rmd`

`analysis/reports/`
- `study1_analysis.Rmd`: methods, feasibility, exclusions, model-free reliability, age, low-accuracy sessions (change points, HMMs), surprisal shape
- `prereg_models.Rmd`: pre-registered goals B and C, plus the exploratory linear-lognormal, LM-comparison and goal B fix models
- `prereg_goal_d.Rmd`: pre-registered goal D (age)
- `adult_child_comparison.Rmd`: kids vs adults on everything above, reader-to-reader reliability, n-gram window
- `child_slopes.Rmd`: per-reader slopes from one fit (kids or adults)
- `ngram_window.Rmd`: per-word comparison of n-gram windows
- `pythia_1b_fit_summary.Rmd`: brms summary of the kids' full Pythia-1b model
- `demographics.Rmd`: who took part, vs the CHS population (reads `data/identifiable/`; uses `demographic_benchmarks.csv`)
- `feedback_summary.Rmd`: parents' and children's feedback

## Rebuilding from scratch

Each step's outputs are saved, so a rebuild can start at any step.

1. Data: `Rscript analysis/data_prep/import_data.R` (needs `data/identifiable/`),
   `import_adult.R`, `import_nsmaze.R`.
2. Predictors (GPU for Pythia; `analysis/cluster/*surprisal.slurm` on Engaging):
   the scripts in `analysis/predictors/`, then `combine_pythia_unigram.R`.
3. Model data: `Rscript analysis/models/make_model_data.R`, `make_adult_model_data.R`,
   `make_lm_model_data.R <set> [adults]` for each predictor set.
4. Fits (Engaging, hours each): `bash analysis/cluster/submit_all.sh [adults]`;
   `Rscript analysis/models/fit_prereg_models.R list` lists the models.
5. Summaries: `Rscript analysis/models/summarise_prereg_fits.R [d | x] [adults]`,
   `extract_child_effects.R`, `extract_new_fit_results.R`.
6. Reports: the render command at the top of each `analysis/reports/*.Rmd`.

Other commands:
- Experiment tests: `./script/test_fast` (vitest in each `experiment/<expt>/`; run `npm ci` in each first).
- CHS bundle: `bash stimuli/build/build_chs.sh`.

Known issues that affect how the expt-1 data should be analyzed (e.g. `cumrt` missing the
150 ms key-release guard, queued keypresses with RTs of 0–5 ms) are listed in `notes/TODO.md`.
