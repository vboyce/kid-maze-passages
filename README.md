# kid-maze-passages

Experiment 1 of kid-maze: an A-maze reading study with children aged 8–12 on
[Children Helping Science](https://childrenhelpingscience.com/) (CHS). Each child read two
short expository passages (whales, dinosaurs) in the A-maze task.

Data collection is over. The commit tagged `expt1-as-run` is the repo as it was when the
study ran. Experiment 2 is being built in [jspsych-maze](https://github.com/vboyce/jspsych-maze),
starting from its kid-maze demo.

## Layout

| Folder | What's in it |
|---|---|
| `experiment/<expt>/` | One jsPsych experiment per folder (source, styles, assets, vitest tests): `expt1/` is the child study as run on CHS, `expt1_adult/` is the adult version |
| `stimuli/source/` | Stimulus texts, distractor-generator parameters, images and source articles, as used in expt 1 |
| `stimuli/hand-coded/` | Hand review of the generated distractors |
| `stimuli/generated/` | Stimulus files built from the above |
| `stimuli-build/` | Scripts that build the stimuli and the CHS bundle |
| `chs_output/` | The bundle uploaded to CHS |
| `analysis/` | Import, exclusions, model fitting (`analysis/cluster/` for the SLURM jobs) and report sources (`.Rmd`) |
| `analysis/reports/` | Rendered reports |
| `analysis/preregistration/` | The pre-registration ([OSF pzhy8](https://osf.io/pzhy8/)) |
| `analysis/docs/` | Analysis plan, progress and TODO |
| `data_clean/` | De-identified data, written by the analysis scripts |
| `presentations/` | Figure scripts and talk / poster material |
| `notes/` | Known issues with expt 1 (`notes/TODO.md`) and planning notes |
| `deprecated/` | Superseded scripts |

Raw and hand-coded participant data live in `data/identifiable/`, which is not in git.

## Data (`data_clean/`)

- `maze.csv`: one row per word presented (practice and passages): session, word, distractor,
  whether the first press was correct, RT of the first press, and cumulative RT. `passage`
  is the presentation position (1 or 2); `topic` is the story.
- `sessions.csv`, `exit_survey.csv`, `parent_feedback.csv`: per-session information,
  children's exit-survey answers, and coded parent feedback.
- `collection_date_range.csv`: first and last session date (individual dates are identifying).
- `passages.csv`: the passage words and their distractors.
- `word_predictors.csv`: per-word length, frequency (`wordfreq` Zipf) and GPT-2 surprisal;
  `word_predictors_full_context.csv`: surprisal with the other story as preceding context.
- `model_data.csv`: the trial-level data the pre-registered models are fit to.
- `nsmaze_*.csv`: adult Natural Stories Maze data (Boyce & Levy 2023), for comparison.

## Running things

- Experiment tests: `./script/test_fast` (vitest in each `experiment/<expt>/`; run `npm ci` in each first).
- Import: `Rscript analysis/import_data.R` reads `data/identifiable/` and rewrites
  `data_clean/`.
- Model data and fits: `Rscript analysis/make_model_data.R` writes `data_clean/model_data.csv`;
  `Rscript analysis/fit_prereg_models.R test | list | model <name>` fits the pre-registered
  brms models (full fits run one job per model on a cluster; see `analysis/cluster/`).
- Reports: each `analysis/*.Rmd` renders to `analysis/reports/`, e.g.
  `Rscript -e 'rmarkdown::render("analysis/study1_analysis.Rmd", output_dir = here::here("analysis", "reports"))'`.
  `study1_analysis` is the main report (feasibility, exclusions, reliability, exploratory
  analyses); `prereg_models` and `prereg_goal_d` report the pre-registered Bayesian models.
- Word predictors: `analysis/gpt2_word_predictors.py` (`--full-context` for the second file).
- CHS bundle: `bash stimuli-build/build_chs.sh`.

Known issues that affect how the expt-1 data should be analyzed (e.g. `cumrt` missing the
150 ms key-release guard, queued keypresses with RTs of 0–5 ms) are listed in `notes/TODO.md`.
