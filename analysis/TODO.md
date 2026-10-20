# Analysis TODO

## Start here next session (written 10-19-2026)

1. **Goal D age model.** Check job 26420107 (`d_age_interaction`) on Engaging: `ssh engaging 'sacct -j 26420107 -X -o JobName%30,State,Elapsed'`. It was waiting for maintenance to end (10-20-2026 21:00). If it failed, read `analysis/cluster/logs/fit_d_age_interaction_26420107.out` there and resubmit with `sbatch analysis/cluster/fit_model.slurm d_age_interaction`.
2. When it's done: `rsync -av engaging:kid-maze-passages/analysis/models/goal_d/ analysis/models/goal_d/`, then `Rscript analysis/summarise_prereg_fits.R d` (the 32 half summaries are already made and will be skipped), then render `analysis/prereg_goal_d.Rmd`. This report has never been rendered, so check every section and plot. Then update the goal D rows in `study1_analysis.Rmd`'s overview table and section D (they still say "missing").
3. Preliminary split-half results are in `analysis/prereg_plan.md` (Progress, 10-19-2026 evening): the same best model in both halves as on all the data.
4. The 10-19-2026 session's work was committed 10-20-2026. The goal D fits and summaries are in `analysis/models/goal_d/` and `analysis/models/goal_d_summaries/`, which are git-ignored (all of `analysis/models/` is), like the goal B/C fits.
5. Open questions from 10-19-2026, answered 10-20-2026: the verified TODO items are ticked off; the other exclusion-status plots in `study1_analysis.Rmd` keep their current grouping (not switched to kept / did-not-finish / low-accuracy). Still open: keep or drop the duplicate children's GAM in `adult_child_comparison.Rmd`.

Planned analyses for expt-1. The current data (08-14-2026 export) is a first ~10% check; the framework is being set up for the full data. Data-collection caveats that affect analysis (e.g. `cumrt` missing the 150 ms guard, `passage` being presentation order not topic) are in the root `TODO.md`, under "Affects how expt-1 data should be analyzed".

## Import / data setup

- [x] Hand-code conditions, languages, and parent feedback categories into `data/demographic_coding.csv` (all 97 sessions with free text in the 10-13-2026 export), then run `analysis/import_data.R`.
- [ ] Hand-code the children's exit-survey answers if counts are wanted. `analysis/feedback_summary.Rmd` only lists them.
- [ ] Fix formatting issues in the rendered `analysis/feedback_summary.html` (flagged 10-15-2026; specifics not yet noted).
- [ ] Clean up the "Accuracy and RT across the session" section of `analysis/study1_analysis.Rmd` (flagged 10-19-2026; specifics not yet noted).
- [x] Check that `no_child_visible` matches the wording actually used in `consent.comment` (pattern broadened after the 10-08-2026 export; 15 of 25 comments match).
- [ ] Decide how to code the other consent comments (restarts/duplicates, audio problems, children in background). `import_data.R` lists them in a warning on each run.
- [x] Add a `topic` column to `maze.csv` (dinosaurs / whales), recovered by matching each trial's words against `experiment/src/passages.js`. `passage` is still the presentation position (1 or 2).
- [x] Rewrite `analysis/basic_analysis.Rmd`. Replaced by `analysis/study1_analysis.Rmd`, which follows the study 1 analysis outline; `basic_analysis.Rmd` (the Quarto template) can be deleted.
- [x] Delete the old import outputs in `data/` (`08-14-2026_all-responses_*.csv`); the exit-survey one contains birthdates.
- [ ] Cross-study linking of children/families: deferred. Re-export from CHS with global IDs when needed and join on `response_id` in `data/participant_key.csv`. Then decide: lab master key file vs. keyed hash.

## Sanity checks on the distribution of the data

- [x] Children's ages.
- [x] Completion vs. non-completion (`completed`, `finished_reading`, `n_passage_sentences`), and where non-completers stopped.
- [x] How long it took: total session time, and per selection (word-level RT).
- [x] Accuracy, overall and per child.
- [x] RTs correlate with word length, frequency, and maybe age.

## Reliability and psychometrics

- [x] Test-retest (split-half) reliability of per-child RT across the two stories.
- [ ] Compare the goal B child-level reliabilities (`analysis/prereg_models.Rmd`: story-to-story correlations of each child's intercept and length, frequency, and surprisal slopes) with the adult reliabilities in the source paper, Haller et al. (2026), on the InDiCo data (reference in `analysis/prereg_plan.md`). How reliable are these kids on this task, against that adult baseline? Note the differences when comparing: two stories in one session here vs. two sessions there, Maze vs. their methods, and our priors (D11). (Noted 10-19-2026.)
  - Haller et al. Table 6 (p. 27), sessions ~1 week apart: SPR intercept 0.78, length 0.74, frequency 0.04, surprisal 0.28; eye-tracking measures intercept 0.72–0.86, length 0.51–0.78, frequency 0.31–0.67, surprisal 0.05–0.39. Ours (10-19-2026 fits): intercept 0.52, length 0.42, frequency 0.54, surprisal 0.60. Our two "occasions" are two stories in one session, so day-level state is shared, which may inflate slope reliability.
- [ ] Robustness check (not pre-registered) for goal B: refit the two-task model with story order (first vs. second story read) as the two "tasks" in place of story, or with an order term added. B1 shows a large order effect (almost every child is slower on the story read first), and practice that varies by child may be lowering the intercept reliability (0.52, below Haller et al.'s 0.72–0.86). Note it in `analysis/prereg_plan.md` as a deviation/addition when run. (Noted 10-19-2026.)
  - Confirmed on `data_clean/model_data.csv` (10-19-2026 code review): 76 children read dinosaurs first, 91 whales first; the second story is ~0.15 log units faster, close to the between-child intercept SD (~0.19). Raw per-child mean log RT correlates 0.52 across stories pooled, but 0.83 (dinosaurs first) and 0.85 (whales first) within order groups. So the intercept reliability is biased down by about 0.3; within order it is in Haller's range.
  - Also check whether order changes the slopes. Raw per-child OLS slope correlations, pooled vs. within the two order groups: length 0.24 vs. 0.18 / 0.37; surprisal 0.41 vs. 0.39 / 0.54.

From the 10-19-2026 code review of the goal B pipeline (nothing found that inflates the reliabilities; duplicates, child/session IDs, fit staleness, the extracted correlation, and the LKJ(2) prior were checked and are fine):

- [ ] Goal B population slopes are shared across stories (`fit_prereg_models.R`, goal B formula), while the child-level slopes are story-specific. Any difference in a story's mean slope goes into the child effects, biasing slope reliabilities down and slope SDs up. Haller et al.'s Eq. 5 has task-specific population effects. Fix: `rt ~ story * (length_z + zipf_frequency_z + surprisal_z)`. The story × predictor differences are small now (largest storywhales:surprisal 0.007, ~2 SE). Note as a deviation from the pre-registered formula if changed.
- [ ] Correct-words-only selection may inflate slope reliability: children with more errors lose mostly hard (long, rare, surprising) words in both stories, which narrows their predictor range the same way in each. Untested. Check by adding child accuracy as a covariate, or by correlating the per-child means of the dropped words' predictors across stories. Words after an error in the same sentence are also kept, adding post-error slowing that varies by child.
- [ ] In `prereg_models.Rmd`, say that the two "tasks" are two stories in one session, so the correlations are within-session consistency, not test–retest as in Haller et al. (shared device latency, child state, environment).
- [ ] `summarise_prereg_fits.R` `check_fit` only compares the fit's RT vector with `model_data.csv`, so a fit made with old predictors, child IDs or story labels still passes. This matters now: `word_predictors.py` has uncommitted changes. Fix: also compare `child`, `story` and every `*_z` column, or store the data md5 in the fit at fit time. (The current `b_two_task.rds` was checked and matches exactly.)
- [ ] `make_model_data.R` doesn't assert that (session, story, sentence, word_position) is unique, and `import_data.R` sets `finished_reading` from the count of trials, not distinct sentences. A rerun sentence in a future export would add duplicate rows. Add the uniqueness check, and check that each finished session has 49 distinct (topic, sentence) pairs. (0 duplicates in the current data.)
- [ ] Settings are duplicated across files: the chain count (4) is hard-coded in `prereg_models.Rmd`; `summarise_prereg_fits.R` hard-codes the number of fits (17) and the expected iterations/warmup separately from CHAINS/ITER/WARMUP in `fit_prereg_models.R`; `rt_density()` and `GOAL_B_NAME` are copied between `prereg_models.Rmd`, `summarise_prereg_fits.R` and `fit_prereg_models.R`. Move them into one shared helper, as `prereg_bins.R` already is.
- [x] Basic psychometric analyses, following Natural Stories Maze: Boyce & Levy (2023), "A-maze of Natural Stories: Comprehension and surprisal in the Maze task", *Glossa Psycholinguistics* 2, [doi:10.5070/G6011190](https://doi.org/10.5070/G6011190) (PDF in Zotero). What it did:
  - Per-participant accuracy distribution. In NS-Maze it was bimodal, and participants below 80% accuracy were excluded.
  - Split-half sensitivity. Participants are randomly split into two halves within each story, per-word mean RT is averaged to the sentence level, and the halves are correlated (0.36 within Maze vs. 0.23 within SPR). This is an item-level reliability, complementary to the per-child test-retest above.
  - Word exclusions: the first word of each sentence (paired with x-x-x; here "---"), RT < 100 or > 5000 ms, words with a mistake or after a mistake in the same sentence, words with no surprisal/frequency value, and words any LM splits into multiple tokens.

## Exclusions and robustness

Decide on exclusion criteria and a set of related robustness tests. Focus on sessions with complete data, but consider:

- [x] Children who restarted (`session_number > 1`, `completed_previously`, `finished_reading_previously`).
- [ ] Children with reported diagnoses (`conditions`).
- [ ] Sessions where we might suspect parent involvement.
- [ ] `no_child_visible` sessions.

## Surprisal and frequency

- [x] Source word-level surprisal and frequency estimates.
- [ ] Fit prediction models of RT from surprisal and frequency. NS-Maze (Boyce & Levy 2023) is a template:
  - Predictors: length (characters, excluding end punctuation), log unigram frequency, and surprisal from several LMs, each for the current and the previous word (spillover).
  - GAMs on by-word mean RT for the shape of the surprisal effect.
  - Bayesian LMMs (brms) with surprisal, length, frequency, surprisal × length and frequency × length, with maximal by-subject random effects and a word-token random intercept.
  - LM comparison: by-item `lm()` with one vs. two surprisal sources, compared with an F test.

- [ ] Exploratory test of whether the surprisal effect is linear: trial-level `mgcv::bam` on ms and log ms, testing the deviation from linear (not the overall `s(surprisal)` effect), with by-child and by-word random effects and NS-Maze's frequency × length and spillover controls. Plan and reasons in `analysis/prereg_plan.md`, goal C, "Exploratory addition". Goes in the not-pre-registered part of `study1_analysis.Rmd`. (Noted 10-19-2026.)

## Planning the next experiment

- [ ] Power planning.
- [ ] Age planning for the materials.
- [ ] Use children's and parents' feedback (`data/feedback.csv`) to plan the length and topics of future materials.
