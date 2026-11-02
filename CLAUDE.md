# kid-maze-passages

Expt 1 of kid-maze: an A-maze reading study with children on Children Helping
Science (CHS). Data collection is over. The commit tagged `expt1-as-run` is the
repo as it was when the study ran; expt 2 is being built in `jspsych-maze`.

## Folder types

Type definitions are in `~/.claude/project-types/`. Each folder below has a
CLAUDE.md that imports its type. The type is set by the file being edited, not
by the task.

| Folder | Type |
|---|---|
| `experiment/` | experiment (except the generated `src/passages.js`, `src/practice_distractors.js`) |
| `stimuli-build/` | pipeline |
| `stimuli/source/`, `stimuli/hand-coded/` | readonly |
| `stimuli/generated/` | generated |
| `analysis/`, `analysis/cluster/` | pipeline |
| `analysis/docs/` | notes |
| `analysis/preregistration/` | readonly |
| `analysis/reports/`, `analysis/models/` | generated |
| `data/identifiable/` (`raw/`, `hand-coded/`, `generated/`) | identifiable: Claude never reads it |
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
- `deny` (no edits even with approval): generated folders,
  `analysis/preregistration/`, `deprecated/`;
- `ask` (every edit needs the user's manual approval): `stimuli/source/`,
  `stimuli/hand-coded/`.
These rules only load when the session is started in this repo's root.

## Running things

- Tests (experiment code only): `./script/test_fast`
- Import: `Rscript analysis/import_data.R` (reads `data/identifiable/`, so the user runs it,
  in their own terminal; it rewrites `data_clean/`, diff against git)
- Reports: see the render command at the top of each `analysis/*.Rmd`
- CHS bundle: `bash stimuli-build/build_chs.sh`
