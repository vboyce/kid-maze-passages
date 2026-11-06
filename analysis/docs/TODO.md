# Analysis TODO

The master todo for kid-maze is in Obsidian: `~/notes/claude/Kid-maze todo.md`. It covers priorities, the lab-meeting feedback, expt 2 and the reading list. This file holds the technical detail for analysis items (file names, numbers, how to run them); the Obsidian todo points here for that detail.

## Start here next session (written 11-05-2026)

1. All pre-registered goal B–D models are fit and reported: `prereg_models.Rmd` (B, C) and `prereg_goal_d.Rmd` (D). Results and convergence are in `analysis/docs/prereg_plan.md`, Progress.
2. **Exploratory linear-lognormal fits** (8 goal C specs plus goal D's age model; Kuan-Jung's suggestion, citing Lo & Andrews 2015) are fit, copied back and in the reports (11-04-2026). Still open: add the motivation and result to `prereg_plan.md` (Progress, and goal C "Exploratory addition"). It has no mention of them yet (grep, 11-05).
3. **Engaging state, checked 11-05-2026** (`squeue` empty; `sacct` from 11-04). Finished on Engaging and copied back 11-05 (file sizes match Engaging):
   - `x_lm_pile_linear_lognormal` (job 27914167) → `models/exploratory/`. Max R-hat 1.006, 0 divergent, 0 Pareto k > 0.7; elpd_loo −632451.1 (SE 344.5) vs. −632330.2 (SE 344.7) for `x_full_predictors_linear_lognormal`. No `loo_compare` yet, so the difference's SE is unknown.
   - Guessing HMM v3 (`v3_difficulty`, stay prior strength 1; job 27914170) → `models/guessing_hmm_v3_difficulty/`, all 193 sessions. Results not looked at.
   - Pythia-70m unigram surprisal, seeds 1 and 2 (jobs 27914034/35) → `models/pythia_unigram/70m_n100_L256_seed{1,2}.csv`, 325 words each. Seeds not compared.
4. **Problems:**
   - [ ] The unigram run is very slow: 5.6 h (H100) and 8.7 h (A100) for 70m, 100 samples × ≤ 256 tokens. Profile or batch `pythia_unigram_surprisal.py` before running 410m and 1.4b. Until those exist, there are no `data_clean/lm_model_data_pythia_*.csv` files, so the three Pythia predictor-source models can't be fit.
   - [x] Guessing HMM v4 (`v4_difficulty_stay_penalty_20`, stay strength 20; job 27914171) failed: "12 sessions" didn't converge. Diagnosed 11-05:
     - Only s209 failed; the other 11 were its `mclapply` core-mates (prescheduling marks a whole core). Fixed: `mc.preschedule = FALSE`; checked on a toy failure that only the failing item is named.
     - Cause: not the stay prior. Refitting s209 locally, the best start put the guessing state on one word (RT 195 ms) with log-RT SD 0.0005: the mixture singularity, where the likelihood has no maximum. On Engaging BFGS chased it to `maxit`; locally it stopped and reported convergence, so v3 could contain such fits silently. v2's 5-word minimum ruled this out.
     - Fix (V's choice, 11-05): the minimum guessing episode is back, as a command-line setting: `guessing_hmm.R <variant> <min_guessing_run> <stay_prior_strength>` (1 = no minimum). `session_fits.csv` now also has `read_log_rt_sd`, `guess_log_rt_sd`, `min_guessing_run`.
     - Checked: `min_guessing_run = 1` reproduces saved v3 exactly for s022 and s034 (BIC, guess RT). s209 with minimum 5: guess SD 0.83 (strength 1) / 0.91 (strength 20), no guessing by BIC, 5 of 10 starts at the best at strength 20. Bad arguments stop with a message.
   - [ ] Run v5 (`v5_difficulty_min_run 5 1`) and v6 (`v6_difficulty_min_run_stay_20 5 20`) on Engaging.
   - [ ] s034 in v3 has a guessing state with log-RT SD ≈ 27,000: a flat catch-all absorbing a few outlying RTs, not guessing. Once v5 is out (SDs now saved), count such fits and decide whether to cap the SD or flag them.
   - [ ] v3 (no minimum) may contain spike fits like s209's; treat its short guessing states (3–6 words, e.g. s057, s222, s229) with suspicion. s022's (5 words, 191 ms, SD 0.14) is not a spike.
   - [ ] Unigram slowness, from reading `word-predictors/src/word_predictors/unigram_surprisal.py` (not profiled): `summed_over_prefixes` does 2 forward passes + a `deepcopy` of the 64×-replicated KV cache per prefix position, per word batch (6), per string; the prefix cache is rebuilt for each word batch; per-word `.item()` loop (~10⁷ GPU syncs); `at_start` recomputed per string. Fix in the word-predictors repo (TDD there); the 70m seed-1/2 CSVs are the regression check.
5. Still open from 10-19-2026: keep or drop the duplicate children's GAM in `adult_child_comparison.Rmd`.
6. Next work is the unticked items below, e.g. the goal B robustness checks (story order, task-specific population slopes) and the Haller et al. comparison.

Planned analyses for expt-1. The current data (08-14-2026 export) is a first ~10% check; the framework is being set up for the full data. Data-collection caveats that affect analysis (e.g. `cumrt` missing the 150 ms guard, `passage` being presentation order not topic) are in `notes/TODO.md`, under "Affects how expt-1 data should be analyzed".

## Import / data setup

- [x] Hand-code conditions, languages, and parent feedback categories into `data/identifiable/hand-coded/demographic_coding.csv` (all 97 sessions with free text in the 10-13-2026 export), then run `analysis/import_data.R`.
- [ ] Hand-code the children's exit-survey answers if counts are wanted. `analysis/feedback_summary.Rmd` only lists them.
- [ ] Fix formatting issues in the rendered `analysis/reports/feedback_summary.html` (flagged 10-15-2026; specifics not yet noted).
- [ ] Clean up the "Accuracy and RT across the session" section of `analysis/study1_analysis.Rmd` (flagged 10-19-2026; specifics not yet noted).
- [x] Check that `no_child_visible` matches the wording actually used in `consent.comment` (pattern broadened after the 10-08-2026 export; 15 of 25 comments match).
- [ ] Decide how to code the other consent comments (restarts/duplicates, audio problems, children in background). `import_data.R` lists them in a warning on each run.
- [x] Add a `topic` column to `maze.csv` (dinosaurs / whales), recovered by matching each trial's words against `experiment/src/passages.js`. `passage` is still the presentation position (1 or 2).
- [x] Rewrite `analysis/basic_analysis.Rmd`. Replaced by `analysis/study1_analysis.Rmd`, which follows the study 1 analysis outline; `basic_analysis.Rmd` (the Quarto template) can be deleted.
- [x] Delete the old import outputs in `data/` (`08-14-2026_all-responses_*.csv`); the exit-survey one contains birthdates.
- [ ] Cross-study linking of children/families: deferred. Re-export from CHS with global IDs when needed and join on `response_id` in `data/identifiable/hand-coded/participant_key.csv`. Then decide: lab master key file vs. keyed hash.

## Sanity checks on the distribution of the data

- [x] Children's ages.
- [x] Completion vs. non-completion (`completed`, `finished_reading`, `n_passage_sentences`), and where non-completers stopped.
- [x] How long it took: total session time, and per selection (word-level RT).
- [x] Accuracy, overall and per child.
- [x] RTs correlate with word length, frequency, and maybe age.

## Reliability and psychometrics

- [x] Test-retest (split-half) reliability of per-child RT across the two stories.
- [ ] Compare the goal B child-level reliabilities (`analysis/prereg_models.Rmd`: story-to-story correlations of each child's intercept and length, frequency, and surprisal slopes) with the adult reliabilities in the source paper, Haller et al. (2026), on the InDiCo data (reference in `analysis/docs/prereg_plan.md`). How reliable are these kids on this task, against that adult baseline? Note the differences when comparing: two stories in one session here vs. two sessions there, Maze vs. their methods, and our priors (D11). (Noted 10-19-2026.)
  - Haller et al. Table 6 (p. 27), sessions ~1 week apart: SPR intercept 0.78, length 0.74, frequency 0.04, surprisal 0.28; eye-tracking measures intercept 0.72–0.86, length 0.51–0.78, frequency 0.31–0.67, surprisal 0.05–0.39. Ours (10-19-2026 fits): intercept 0.52, length 0.42, frequency 0.54, surprisal 0.60. Our two "occasions" are two stories in one session, so day-level state is shared, which may inflate slope reliability.
- [ ] Robustness check (not pre-registered) for goal B: refit the two-task model with story order (first vs. second story read) as the two "tasks" in place of story, or with an order term added. B1 shows a large order effect (almost every child is slower on the story read first), and practice that varies by child may be lowering the intercept reliability (0.52, below Haller et al.'s 0.72–0.86). Note it in `analysis/docs/prereg_plan.md` as a deviation/addition when run. (Noted 10-19-2026.)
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

- [ ] Exploratory test of whether the surprisal effect is linear: trial-level `mgcv::bam` on ms and log ms, testing the deviation from linear (not the overall `s(surprisal)` effect), with by-child and by-word random effects and NS-Maze's frequency × length and spillover controls. Plan and reasons in `analysis/docs/prereg_plan.md`, goal C, "Exploratory addition". Goes in the not-pre-registered part of `study1_analysis.Rmd`. (Noted 10-19-2026.)

## Planning the next experiment

- [ ] Power planning.
- [ ] Age planning for the materials.
- [ ] Use children's and parents' feedback (`data/identifiable/generated/feedback.csv`) to plan the length and topics of future materials.
- [ ] Fold the user's notes in `notes/Lessons learned from Expt.txt` (untracked: UI issues like on-screen key labels taken for buttons and caps lock; random guessers; recording video during assent; a help button) into `notes/TODO.md`'s expt-2 list.
