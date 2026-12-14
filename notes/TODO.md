# TODO

Expt-1 data collection is over. The repo as it ran is the commit tagged `expt1-as-run`; since then the repo has been reorganized into typed folders (2026-11-02), so some paths below are pre-reorg. This list collects known issues for analysis and for expt-2. It was compiled on 2026-09-23 from a read-through of the repo; the numbers are file:line as of commit `33b8b27`.

**For expt-2:** start from the kid-maze demo in [jspsych-maze](https://github.com/vboyce/jspsych-maze) (`source/src/kid-maze-experiment.js`, `source/src/kid/`, `source/styles/kid.scss`). It is this experiment without consent/CHS, with the plugin and code fixes below already made, and with tests. Add back the CHS pieces (consent, exit survey, `build_chs.sh`) from here.

## Affects how expt-1 data should be analyzed

- [ ] **`cumrt` excludes the 150 ms key-release guard.** After a mistake, `handleMistake` waits 150 ms before listening again (`experiment/expt1/src/maze.js:331`), but doesn't add it to `cumrt`. So `cumrt` undercounts by 150 ms per mistake on that word. The 500 ms error delay *is* included. (jspsych-maze now has an `error_guard` parameter that is counted in `cumrt`.)
- [ ] **Some RTs are 0–5 ms: a second, already-queued keypress counted as the answer to the next word.** In the 10-13-2026 export, 140 passage selections have RT ≤ 5 ms (16 of them exactly 0), in 24 sessions (s183 alone has 38). After a *correct* selection, `afterResponse` installs the next listener immediately (`experiment/expt1/src/maze.js:367`). The 150 ms gap only follows mistakes (`maze.js:331`). jsPsych's `allow_held_key: false` only blocks the *same* key while it's held. So if a child presses both keys at once, or rolls from one to the other, the second keydown is still waiting in the browser's event queue when the new listener starts. It gets counted as the response to the next word, before the child could have seen it. Evidence: 124 of the 125 such selections that aren't the first word of a sentence used the opposite key from the press that completed the previous word, against 51.5% for RTs of 200–5000 ms. The other 15 are first words of a sentence, presumably a key queued from the end of the previous sentence. The RT exclusion (< 100 ms) drops these from RT analyses, but they still count toward accuracy. Fix in jspsych-maze: add the guard after correct selections too, or ignore keydowns whose `event.timeStamp` is earlier than when the listener was installed.
- [ ] **`passage` is the presentation position (1 or 2), not the topic.** The topic has to be recovered from `words` or `sentence` (`experiment/expt1/src/timeline.js:37`).
- [ ] **Practice maze trials have no `passage`/`sentence` fields.** `analysis/parse_responses.R:39` relies on this to flag practice.
- [ ] **Stop and pause aren't recorded.** Pressing Stop, and the times of pausing and resuming, leave no trace in the data (`experiment/expt1/src/controls.js`).
- [ ] **Distractors for the spelled-out numbers were matched to the digits.** In item 3, "forty"/"nine" got "joke"/"wish", and in item 4 "three" got "lose". The text was changed from digits to words (commit 4096a25) after distractors were generated, and the distractors were never regenerated. `stimuli/distractors_review.csv` still shows `prefix` "40"/"9"/"3" for these rows. This might matter for RT/accuracy on those words.

## Stimulus pipeline (only matters if the stimuli are ever regenerated)

- [ ] **`build_stimuli.py` doesn't write the `topic` field.** It was added to `experiment/expt1/src/passages.js` by hand (commit 0fd20fd) and is used by the experiment, so rebuilding `passages.js` drops it.
- [ ] **`build_stimuli.py --distractors` needs `--practice`.** `stimuli/generated/distractors.csv` contains the practice rows (items 50–52), so without `--practice` it exits with "no matching sentence" (`build_stimuli.py:159-164`). The usage examples omit it (`build_stimuli.py:13-20`, `generate_distractors.py:81`), and name files that don't exist (`dino_draft_2.txt`, `whale_draft_1.txt`).
  - 2026-11-02 reorg: the `build_stimuli.py` docstring examples now use the real files and include `--practice`; the `--practice` exit behavior is unchanged.
- [ ] **`generate_stimuli.py` is superseded.** It skips the review step and would overwrite the curated `stimuli/generated/distractors.csv`. It also ignores `stimuli/source/params.txt` (`num_to_test` 300 vs 100). Delete it; `generate_distractors.py` + review + `explode_distractors.py --collapse` + `build_stimuli.py` is the real workflow.
  - 2026-11-02 reorg: moved to `deprecated/generate_stimuli.py` (not deleted).
- [ ] **Stale and orphaned stimulus files:**
  - `stimuli/generated/distractor_input.csv` still has "about 40 feet ... 9 tons".
  - `stimuli/generated/distractors.csv` item 4 says "about 3 feet".
  - `stimuli/generated/practice_distractor_input.csv` and `stimuli/generated/practice_distractors.csv` aren't written by any script, and their distractors don't match what's live in `experiment/expt1/src/practice_distractors.js`.
- [ ] **The generated-file headers disagree** on which script to re-run (`passages.js:2` vs `practice_distractors.js:1-2` vs `stimuli.js:1`).
  - 2026-11-02 reorg: `build_stimuli.py` now writes "Re-run stimuli/build/build_stimuli.py" in both headers, and `stimuli.js:1` says the same. The generated `passages.js` / `practice_distractors.js` keep their old headers until they're rebuilt.
- [ ] **Practice text is duplicated by hand.** `experiment/expt1/src/stimuli.js:12-60` copies the practice sentences from `stimuli/source/practice.txt`, and the level-1 word tips (`stimuli.js:30-31`) name the current distractors ("vary", "help"). They go stale if the distractors are regenerated.
- [ ] **Absolute paths:** `generate_distractors.py:25` and `stimuli/source/params.txt:10-11` (to maze-distractor-generator), and `analyze_passage.py:6`.
  - 2026-11-02 reorg: fixed in `generate_distractors.py` and `analyze_passage.py` (both now find `../maze-distractor-generator` relative to the repo, and exit if it's missing). `stimuli/source/params.txt` still has absolute paths.
- [ ] **Depends on an unpinned sibling checkout of maze-distractor-generator.** That repo has since changed (on its `docs-update` branch):
  - labels are now strings;
  - unknown params are an error;
  - JSON output uses `sent` instead of `sentence`;
  - in rejection mode, the output file now has every sentence.

  To reproduce expt-1's pipeline exactly, check out the generator at the commit used then (c1efc39 or earlier).
- [ ] **Dead code:** `explode_distractors.py:86-88` (`first_prefix`, `first_word`, "# Actually:") and `:66,78` (`sentence_meta`); explode mode is redundant now that the generator writes the review file.
- [ ] **`analyze_passage.py:120`** labels output "GPT-2" whatever `--model` is.
- [ ] **No `requirements.txt`/`.venv` here.** The Python scripts run under the generator's venv; say so, or add one.
- [ ] **`stimuli/source/images/` vs `experiment/expt1/assets/images/`:** the 29 shared images differ byte-wise (the assets copies have EXIF stripped). Document which is canonical.

## Experiment code

- [ ] `console.log(trial_data)` on every maze trial (`experiment/expt1/src/maze.js:311`). It is in the CHS bundle (`experiment/expt1/chs_bundle/experiment.js`).
- [ ] Stale TODO/placeholder comments on text that's final:
  - `experiment/expt1/src/instructions.js:1`
  - `experiment/expt1/src/stimuli.js:10,19,43,57`
  - `experiment/expt1/src/experiment.js:50` (sendBeacon; not needed on CHS)
- [ ] `experiment/expt1/src/instructions.js:52` refers to a `WRONG_HINT_PREFIX` that doesn't exist.
- [ ] `experiment/expt1/src/instructions.js:37`: `DONE` is unused.
- [ ] **Images not preloaded in production.**
  - `experiment_chs.js:28` preloads consent, practice and passage images, but not `INSTRUCTION_IMAGES` (keyboard, owl) or the penguin gif (`survey.js:9`).
  - `experiment.js:81` preloads a confetti gif that nothing uses.
- [ ] **The GitHub raw image URL is copied in six places:**
  - `consent.js:4`
  - `instructions.js:4`
  - `stimuli.js:7`
  - `timeline.js:7`
  - `experiment.js:75`
  - `survey.js:9`

  The images must stay on `main` at `experiment/expt1/assets/images/` for the live study to work.
- [ ] **`experiment.js` (dev) has drifted from `experiment_chs.js` (production).**
  - It calls `buildConsentTimeline(chsRecord)` without `jsPsych` (`experiment.js:96` vs `experiment_chs.js:81`).
  - It doesn't add `study-active` or `button_html`.
  - About 60 lines of timeline assembly are duplicated between the two.
- [ ] **Plugin leftovers:**
  - `trial_duration` is declared but never used (`maze.js:71`).
  - `correct`/`distractor` share the pretty_name "Stimulus" and a vague description (`maze.js:9-20`).
  - The key badges are hard-coded "E"/"I" (`maze.js:179-180`).
  - Typo "splint" (`maze_helper.js:6`).
- [ ] `chart.js` is in `experiment/expt1/package.json` but never imported.
- [ ] Untested: `experiment.js`, `experiment_chs.js`, `instructions.js`, `stimuli.js`, `buildParentDebrief`.

## Repo and infrastructure

- [ ] **`experiment/expt1_adult/deploy/` is stale but still tracked (33 files).** `.gitignore` calls it stale build output, but `.github/workflows/static.yml:40` still publishes it to GitHub Pages on every push, so the Pages demo is out of date. It predates the progress bar.
- [ ] No CI runs the tests (`script/test` runs vitest and testthat locally).
- [ ] `build_chs.sh` step 1 is labelled "compile CSS", but it also rebuilds the unused webpack bundle and a 20 MB zip.
- [ ] `analysis/basic_analysis.Rmd` is still the Quarto template ("Untitled"), with a broken `read_csv()` call.
- [ ] `plan.md` is out of date:
  - line 39: model is `distilroberta-base`; actually pythia-160m
  - line 60: practice distractors are in `practice_distractors.csv`; that file is stale
  - line 115: `IMAGE_BASE_URL` is in `timeline.js`
- [ ] No README. Once expt-1 is done, add one covering: stimulus pipeline, build/upload to CHS (`build_chs.sh`, `.study-active` CSS scoping, font stripping), images served from GitHub raw, tests, data fields, and analysis scripts.
- [ ] Stray untracked files at the root: `experiment_0.1.0.zip`, a saved CHS HTML page and its `_files/` folder, a screenshot, and `__pycache__/`.

## Future studies

- [ ] **Consider an adult control on the expt-1 materials, run on Prolific.** Same two passages and distractors, to give an adult baseline for the kids' accuracy, RTs, and predictor effects (and for reliability). (Noted 2026-10-19.)
- [ ] **Could the oldest kids (12 y.o.) do NS-Maze stories?** The Natural Stories texts are adult-normed and much longer than the expt-1 passages. If 12-year-olds could read them, they could be compared with the NS-Maze adults on identical materials. (Noted 2026-10-19.)
- [ ] **Compare 12-year-olds with adults as closely as possible**, in `analysis/reports/adult_child_comparison.Rmd`: e.g. split the kids by age and see whether the oldest are closer to the NS-Maze adults on accuracy, RT, and predictor effects. 29 twelve-year-olds are in the analysis sample (36 sessions before exclusions). (Noted 2026-10-19.)
