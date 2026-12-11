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
| `stimuli-build/` | pipeline |
| `stimuli/source/`, `stimuli/hand-coded/` | readonly |
| `stimuli/generated/` | generated |
| `analysis/`, `analysis/cluster/` | pipeline |
| `analysis/docs/` | notes |
| `analysis/preregistration/` | readonly |
| `analysis/reports/`, `analysis/models/` | generated |
| `data/` (raw inputs; nothing writes here), incl. `data/adult/` | readonly |
| `data/identifiable/` (`raw/`, `hand-coded/`, `generated/`): the children's CHS data | identifiable: Claude never reads it |
| `data_clean/` | generated (de-identified) |
| `chs_output/`, `deploy_experiment/` | generated |
| `presentations/scripts/` | pipeline |
| `presentations/figures*/` | generated |
| `presentations/notes/`, `presentations/poster/`, `notes/` | notes |
| `deprecated/` | readonly |
| `script/` | test runners (`script/test`, `script/test_fast`); edit only when asked |

Root files: `ai-use-log.md` is maintained by the `log-ai-use` skill;
`study_image.png` is the CHS study image (readonly).

Enforced in `.claude/settings.json` (local, not committed):
- `Read` deny (no reading or editing): `data/identifiable/`, also denied globally;
- `deny` (no edits even with approval): generated folders, `data/`,
  `analysis/preregistration/`, `deprecated/`;
- `ask` (every edit needs the user's manual approval): `stimuli/source/`,
  `stimuli/hand-coded/`.
These rules only load when the session is started in this repo's root.

## Running things

- Tests (experiment code only): `./script/test_fast` runs each experiment's vitest suite;
  a new experiment folder has to be added to its list.
- Import: `Rscript analysis/import_data.R` (reads `data/identifiable/`, so the user runs it,
  in their own terminal; it rewrites `data_clean/`, diff against git)
- Adult control: `Rscript analysis/import_adult.R` (reads `data/adult/`, not identifiable, so Claude can run it), then
  `Rscript analysis/make_adult_model_data.R` and `Rscript analysis/make_lm_model_data.R <set> adults`;
  brms fits with `bash analysis/cluster/submit_all.sh adults` on Engaging
- Reports: see the render command at the top of each `analysis/*.Rmd`
- CHS bundle: `bash stimuli-build/build_chs.sh`
