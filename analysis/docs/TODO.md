# Analysis TODO

The master todo for kid-maze is in Obsidian: `~/notes/claude/Kid-maze todo.md`. It covers priorities, the lab-meeting feedback, expt 2 and the reading list. This file holds the technical detail for analysis items (file names, numbers, how to run them); the Obsidian todo points here for that detail.

## Start here next session (written 11-09-2026; evening update at the end of 3)

1. All pre-registered goal B–D models are fit and reported: `prereg_models.Rmd` (B, C) and `prereg_goal_d.Rmd` (D). Results and convergence are in `analysis/docs/prereg_plan.md`, Progress.
2. **Exploratory linear-lognormal fits** (8 goal C specs plus goal D's age model; Kuan-Jung's suggestion, citing Lo & Andrews 2015) are fit, copied back and in the reports (11-04-2026). Still open: log them as not pre-registered (exploratory) in `prereg_plan.md`, the post-registration log of deviations and additions (Progress, and goal C "Exploratory addition"); the pre-registration itself is fixed. It has no mention of them yet (grep, 11-09).
3. **Engaging state, checked 11-09-2026:** `squeue` empty; every job since 11-05 in `sacct` is COMPLETED. A dry-run `rsync --size-only` of `analysis/models/` from Engaging shows nothing missing locally (the last 11 unigram CSVs were copied 11-09). Done and copied back since 11-05:
   - Guessing HMM v5 and v6 (jobs 28097759/60), v7 and the v7 simulation (jobs 28465577, 28467130; 11-09) → `models/guessing_hmm_*`. See 4. **Running: pooled HMM, job 28468546.**
   - `x_b_task_slopes_order_linear_lognormal` (job 28113672; commit 10c5212) → `models/exploratory/`. No report reads it yet. Next: compare its reliabilities with goal B's and note it in `prereg_plan.md` as a deviation.
   - Pythia unigram surprisal, 10,000 samples, k = 1024 continuations per word, seeds 1 and 2, for all eight sizes 14m–2.8b → `models/pythia_unigram/*_n10000_L256_seed{1,2}_k1024.csv`; plus `70m_n10000_L256_seed1_kall.csv` (all continuations, 2.3 h), the check on k = 1024. 325 rows each. The 160m, 1b and 2.8b logs have a PyTorch caching-allocator OOM warning, but each job wrote its 325 rows and exited 0; word-predictors has no OOM handling of its own. Seeds and k = 1024 vs. all not compared yet.
   - `loo_compare` of `x_lm_pile_linear_lognormal` vs. `x_full_predictors_linear_lognormal` done 11-06; numbers in the Obsidian todo.
   - **Evening update (`sacct`, checked later on 11-09-2026):** squeue empty. The pooled HMM job 28468546 was **cancelled before it started** (0 s elapsed, no output). Done on Engaging. **Copied back 11-18-2026** (all four rsyncs below; a `--dry-run --size-only` of `analysis/models/` afterwards showed nothing missing). Checked 11-18 on the three Pythia `.rds` files: 0 divergences, 0 max-treedepth hits, max R-hat 1.011 / 1.009 / 1.009 (70m / 410m / 1.4b), min bulk ESS 365 / 510 / 424, min tail ESS 865 / 1246 / 970; 16,000 draws and 85,763 rows each. The v8/v9 logs both end "Fit 193 sessions (105778 words)". No kid-maze jobs ran on Engaging between 11-09 and 11-18 (`sacct`).
     - HMM v8 and v9 (jobs 28472863/4, ~8.5 min each, all 193 sessions): v7 plus the reading-accuracy prior, strength 10 and 20 → `models/guessing_hmm_v8_read_accuracy_prior_10`, `models/guessing_hmm_v9_read_accuracy_prior_20`. See 4.
     - The three Pythia predictor-source models (jobs 28471326–8, ~2 h each, exit 0) → `models/exploratory/x_lm_pythia_{70m,410m,1.4b}_linear_lognormal.rds` (~263 MB each). Only the 70m log tail was looked at (Rhat 1.00, smallest bulk ESS shown ~1600); divergences not checked. See 5.
     - Copy back (`.claude/settings.json` now allows `rsync -av engaging:*`; add `-e 'ssh -o BatchMode=yes'` at the end so a dead connection fails instead of hanging):
       ```
       rsync -av engaging:kid-maze-passages/analysis/models/guessing_hmm_v8_read_accuracy_prior_10 analysis/models/ -e 'ssh -o BatchMode=yes'
       rsync -av engaging:kid-maze-passages/analysis/models/guessing_hmm_v9_read_accuracy_prior_20 analysis/models/ -e 'ssh -o BatchMode=yes'
       rsync -av 'engaging:kid-maze-passages/analysis/models/exploratory/x_lm_pythia_*' analysis/models/exploratory/ -e 'ssh -o BatchMode=yes'
       rsync -av 'engaging:kid-maze-passages/analysis/cluster/logs/*2847132[678]*' 'engaging:kid-maze-passages/analysis/cluster/logs/*2847286[34]*' analysis/cluster/logs/ -e 'ssh -o BatchMode=yes'
       ```
4. **Guessing HMM** (`analysis/guessing_hmm.R <variant> <min_guessing_run> <stay_prior_strength> <read_accuracy_prior_strength>`). Written up in `study1_analysis.Rmd`, "Reading and guessing states (hidden Markov model)" (rewritten 11-09 for v7).
   - **Parked (V, 11-18-2026):** enough HMM for now. v7 stays the main version; v8/v9 not adopted; the pooled model is not being resubmitted. Come back to it as a robustness check, using the HMM results to choose a robustness exclusion cut (e.g. drop mashing segments / post-onset words).
   - **Main version: v7** (`v7_guess_faster_throughout 5 20`; job 28465577, 11-09). V chose v6's settings (11-09) and then the fix below, so v7 = v6 + guessing faster than reading at every word. `session_fits.csv` now also saves the reading-trend parameters and `read_rt_fastest`.
   - Why v7: in v6 the speed constraint only compared guessing with reading at the start of story 1, and the reading RT mean moves with position and story, so the reading state could take over mashing (s159, v6: reading at 244→165 ms through story 2). v7 vs. v6: s159's guessing share 0.16 → 0.51; all 10 starts agree in 129 sessions (v6 100; v5 67); v7 and v6 agree on guessing for 190 of 193; most of v6's slow (1–2 s) "guessing" in kept sessions is gone (kept mean guessing share 0.030 → 0.020).
   - Guessing types in v7 (descriptive cutoffs, chosen on v6): kept 14 mashing-like, 2 fast but wide, 8 slow, 2 at the speed bound, 141 none; low-accuracy 16 / 1 / 2 / 5 / 2.
   - [ ] Still open: 7 low-accuracy sessions (s019, s025, s046, s120, s170, s183, s204) mash almost throughout, so the "reading" state is near chance (accuracy < 0.7 on an average word) and their guessing share is underestimated. A floor on reading accuracy would address it; V chose the speed fix only (11-09). **Later 11-09:** a Beta(s, 1) reading-accuracy prior was added to `guessing_hmm.R` (4th argument; uncommitted) and run as v8 (s = 10) and v9 (s = 20); outputs on Engaging, not copied back (see 3).
   - **First look at v8/v9 vs v7 (11-18-2026, `session_fits.csv` only; scratch script, not in the repo):** has_guessing identical in all 193 sessions for both. In the 7 sessions, reading accuracy on an average word goes from 0.50–0.64 (v7) to 0.61–0.69 (v8) and 0.65–0.81 (v9), but guessing share barely moves (only s019 0.70→0.77 and s025 0.40→0.57 in v9). Start stability is a bit worse (all 10 starts agree: v7 129, v8 125, v9 125; only 1 start: 5 / 12 / 14). Why the prior can't fix it: in these sessions the "reading" state isn't reading. It starts at ~620–690 ms (s025, s204: 1.5–2 s) and speeds up to ~190–330 ms by the end, at 0.5–0.6 accuracy; kept no-guessing sessions read at a median 1.3 s with accuracy 0.95. So there's no real reading to find, and the model splits mashing into two states. All 7 are low-accuracy (excluded) sessions, so this only affects the descriptive guessing share for excluded kids. Not yet decided: keep v7 (and treat these 7 sessions as guessing throughout), or rely on the pooled model, which shrinks each session's reading parameters toward the population.
   - [ ] **Next:** after copying v8/v9 back, compare with v7: the 7 sessions above (reading accuracy, guessing share), agreement on guessing across all 193, start stability, and whether any kept session's classification changes. If one looks good, make it the main version and update the report section.
   - [ ] Decide what counts as guessing (mashing vs. careless stretches).
   - [x] Simulation (`analysis/guessing_hmm_simulation.R v7_guess_faster_throughout 40`; job 28467130 → `models/guessing_hmm_simulation_v7_guess_faster_throughout/`; in the report). 40 sessions × 4 scenarios, reading parameters from kept no-guessing v7 sessions. No guessing: 0/40 flagged, 0.04% of words false alarms. Late switch (150 words, 250 ms): 40/40, 100% of words found. 4 × 12-word episodes at 250 ms: 40/40, 99.5%. Same at 600 ms: 38/40, 92.7%, 0.5% false alarms, less stable starts. Best case only: data from the model itself, plausible readers only.
   - [ ] **Pooled version: not fit.** Job 28468546 (`pooled_v7 5 20 all`) was cancelled before it started. The pooled R and Stan files now take `<read_accuracy_prior_strength>` too (Stan applies it to every session, as `guessing_hmm.R` does). **Next:** once v8 or v9 is chosen, resubmit with its settings, e.g. `sbatch analysis/cluster/guessing_hmm_pooled.slurm pooled_v8 5 20 10 all` (or `pooled_v9 5 20 20 all`). First rsync the current `guessing_hmm_pooled.{R,stan}` and slurm file to Engaging, which is not a git checkout, and confirm the copy there has the 5-argument usage. The likelihood check and 12-session test below were for the v7 version (no accuracy prior). Original notes: `analysis/guessing_hmm_pooled.R pooled_v7 5 20 all` (Stan: `analysis/guessing_hmm_pooled.stan`), submitted 11-09 (~3 h estimated, 12 h limit). Same model as v7; all 12 session parameters get normal population distributions (non-centered); the v7 stay penalty is kept. Checked before submitting: the Stan session likelihood equals `guessing_hmm.R`'s to < 2e-6 (s007, s022, s159); a 12-session local test (300 + 300 iterations) had 0 divergences, max R-hat 1.022, min bulk ESS 147. Copy back: `rsync -av engaging:kid-maze-passages/analysis/models/guessing_hmm_pooled_v7 analysis/models/`, then check `population.csv` and the log's divergence line, and add it to the report (the section's last paragraph says it's being fit).
   - [x] Compared with the change-point segments (report). Every session with a mashing segment has fast guessing or (3 near-chance sessions) guessing at the speed bound; the HMM also finds short or scattered fast episodes the change points miss.
   - [x] s007 (kept): both methods agree: ~417 words reading (acc 0.96, ~1.3 s), then mashing to the end (acc ~0.52, ~270 ms). Whether to drop its post-onset words goes with the "exclude mashing segments" decision in the Obsidian todo.
   - v1–v6 are superseded; v5/v6 are kept for the comparison table.
5. **Pythia unigram → predictor-source models:**
   - [x] Speed: fixed in word-predictors (3e370ab: packed continuation passes, optional priority sampling; timings in its design notes, ab7aed9). Here, `--continuations-per-word` (0b1155c). 70m at 10,000 samples now takes ~2 min with k = 1024.
   - [x] Unigram surprisal for the sizes the models use (`LM_PREDICTOR_SETS` in `fit_prereg_models.R`: 70m, 410m, 1.4b) is done: `data_clean/pythia_unigram_surprisal.csv` matches a recomputation from the seed CSVs (< 4e-15); seed r = 0.999 / 0.996 / 0.997; 70m k = 1024 vs. all r = 0.9998 (median diff 0.03 bits). Checked 11-09.
   - [ ] `analysis/combine_pythia_unigram.R`, `data_clean/pythia_unigram_surprisal.csv` and `data_clean/lm_model_data_pythia_{70m,410m,1.4b}.csv` are untracked: commit, then fit the three Pythia predictor-source models on Engaging. **Fit 11-09** (jobs 28471326–8, see 3); still to commit the inputs.
   - [ ] **Next:** copy the three `.rds` back, check divergences/R-hat/ESS in all three logs, then `loo_compare` each Pythia model with `x_lm_pile_linear_lognormal` and `x_full_predictors_linear_lognormal`, as for pile on 11-06. No report reads the LM predictor-source models yet (the pile comparison exists only as numbers in the Obsidian todo). Decide where they go: probably the exploratory section of `prereg_models.Rmd`.
6. Still open from 10-19-2026: keep or drop the duplicate children's GAM in `adult_child_comparison.Rmd`.
7. Next work is the unticked items below, e.g. the Haller et al. comparison.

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
