# kid-maze-passages

Kid-maze: A-maze reading studies with children on Children Helping Science
(CHS). Expt 1's data collection is over; the commit tagged `expt1-as-run` is the
repo as it was when it ran. Expt 2 lives here too. Its maze task comes from
`jspsych-maze`, an unreleased package that is the source of truth for the task
code: fix task code there, and include a copy of it here for the experiment to use.

## Folder types

Type definitions are in `~/.claude/project-types/`. Each folder below has a
CLAUDE.md that imports its type. The type is set by the file being edited, not
by the task.

| Folder | Type |
|---|---|
| `experiment/<expt>/` (`expt1/`, `expt1_adult/`) | experiment (except the generated `src/passages.js`, `src/practice_distractors.js`, and `packaged/`) |
| `experiment/expt1/chs_bundle/`, `experiment/expt1_adult/deploy/` | generated |
| `stimuli/build/` | pipeline |
| `stimuli/source/`, `stimuli/hand-coded/` | readonly |
| `stimuli/generated/` | generated |
| `data/expt1/`, `data/expt1_adult/`, `data/nsmaze/` (tidy, de-identified) | generated |
| `data/expt1_adult/raw/` | readonly |
| `data/identifiable/expt1/` (`raw/`, `hand-coded/`, `generated/`): the children's CHS data | identifiable: Claude never reads it |
| `analysis/` (`data_prep/`, `predictors/`, `models/`, `cluster/`) | pipeline |
| `analysis/reports/` | pipeline for the `.Rmd`; the rendered `.html`, `*_files/`, `*_cache/`, `old/` are generated |
| `analysis/predictors/output/`, `analysis/models/data_for_models/`, `analysis/models/model_results/` | generated |
| `analysis/docs/` | notes |
| `analysis/preregistration/` | readonly |
| `analysis/deprecated/`, `deprecated/` | readonly (dead ends; not kept runnable) |
| `write-ups/<paper or talk>/` | pipeline (figure scripts); `figures/` is generated; `notes/`, `poster/` are notes |
| `notes/` | notes |
| `script/` | test runners (`script/test`, `script/test_fast`); edit only when asked |

Root files: `ai-use-log.md` is maintained by the `log-ai-use` skill;
`study_image.png` is the CHS study image (readonly).

Enforced in `.claude/settings.json` (local, not committed):
- `Read` deny (no reading or editing): `data/identifiable/`, also denied globally;
- `deny` (no edits even with approval): generated folders, `data/`,
  `analysis/preregistration/`, `analysis/deprecated/`, `deprecated/`;
- `ask` (every edit needs the user's manual approval): `stimuli/source/`,
  `stimuli/hand-coded/`.
These rules only load when the session is started in this repo's root.

## Running things

- Tests (experiment code only): `./script/test_fast` runs each experiment's vitest suite;
  a new experiment folder has to be added to its list.
- Import: `Rscript analysis/data_prep/import_data.R` (reads `data/identifiable/expt1/`, so the
  user runs it, in their own terminal; it rewrites `data/expt1/`, diff against git)
- Adult control: `Rscript analysis/data_prep/import_adult.R` (reads `data/expt1_adult/raw/`,
  not identifiable, so Claude can run it), then `Rscript analysis/models/make_adult_model_data.R`
  and `Rscript analysis/models/make_lm_model_data.R <set> adults`;
  brms fits with `bash analysis/cluster/submit_all.sh adults` on Engaging
- Reports: see the render command at the top of each `analysis/reports/*.Rmd`
- CHS bundle: `bash stimuli/build/build_chs.sh`. It writes `experiment/expt1/chs_bundle/`,
  whose committed `experiment.js` is the as-run bundle: don't commit a rebuild over it.
- Engaging has a copy of the project made with rsync, not a git checkout.
