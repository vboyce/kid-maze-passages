# Plan: running the pre-registered analyses (study 1)

Pre-registration: `analysis/preregistration/preregistration.md` (OSF pzhy8, registered 2026-08-11). This plan maps each pre-registered analysis onto what `analysis/reports/study1_analysis.Rmd` already does. It lists what's missing and the decisions needed before the missing parts can be written. Decisions are numbered **D1, D2, …** and collected at the end.

## Exclusions

| | Pre-registered | Current report | Status |
|---|---|---|---|
| Didn't finish both stories | exclude | exclude | matches |
| Accuracy under 80% | exclude | exclude | matches |
| Repeat sessions (earlier session reached the passages) | not mentioned | exclude | **deviation** (D1) |
| Child not visible in consent video, reported dyslexia | not mentioned | shown, not applied | matches |
| First word of each sentence | not mentioned | dropped (paired with "---", no real choice) | **deviation** (D1) |
| Words answered incorrectly | dropped for goals B–D | dropped for RT analyses | matches |
| RTs under 100 ms or over 5000 ms | not mentioned | dropped | **deviation** (D1) |

The unit is "participants" in the pre-registration and sessions in the report. After exclusions they're the same: 167 sessions from 167 children.

## Goal A: feasibility

Pre-registered: how long the study takes, what fraction of children complete it, maze accuracy, and feedback.

All four are already in the report: "Ages and how long it took", "How far children got", "Accuracy", and `analysis/reports/feedback_summary.Rmd`. The gaps are small:

- Completion is reported per session. The pre-registration asks about the fraction of *children*, so add a per-child version that counts a child as completing if any of their sessions did.
- The children's exit-survey answers are listed but not coded (already in `analysis/docs/TODO.md`).

No decisions needed.

## Goal B: reliability

Pre-registered, in three parts:

1. **Correlation of RT across the two passages.** Done: "Split-half reliability of RT" (r = 0.508, Spearman-Brown 0.674 on the current sample).
2. **"For the predictors of interest we will independently fit the correlations for each child on each passage and then compare."** Mostly done: "Per-child correlations of RT with each predictor" gives each child a Pearson correlation per story, and correlates them across stories. Open question (D2): did "fit the correlations" mean simple correlations, as now, or per-child regression slopes with all three predictors together? The two differ because the predictors are correlated with each other (length and frequency r = −0.69).
3. **Rouder & Haaf (2019) two-task model, following Haller et al. (2026), with the two stories as the two tasks.** Not done. Both papers are in Zotero with PDFs:
   - Haller, Ding, Stegenwallner-Schütz, Reich, Koncic, Makowski & Jäger (2026). Replicate me if you can: Assessing measurement reliability of individual differences in reading across measurement occasions and methods. *Cognitive Science* 50(1), e70121. [doi:10.1111/cogs.70121](https://doi.org/10.1111/cogs.70121). Code: https://github.com/DiLi-Lab/measurement-reliability
   - Rouder & Haaf (2019). A psychometrics of individual differences in experimental tasks. *Psychonomic Bulletin & Review* 26(2), 452–467. [doi:10.3758/s13423-018-1558-y](https://doi.org/10.3758/s13423-018-1558-y)

   Haller et al.'s model for reliability across two sessions (their Eq. 5, section 3.2.1) is, for self-paced reading RTs:
   - a **lognormal** brms model;
   - predictors **z-scored**, entered as population-level effects;
   - a population-level **session effect** (treatment-coded), which here would be a story effect;
   - **by-subject-by-session random intercepts and slopes** for every predictor, all in one covariance matrix. Reliability is the correlation between a subject's session-1 and session-2 effect, for the intercept and for each predictor;
   - **no by-item random effects** (their footnote 16);
   - **no spillover terms** in the across-occasions model. Spillover is added only for their cross-method model (Eq. 6);
   - priors (their Table 5, continuous DV): $\beta_0 \sim \text{Normal}(6, 1)$, $\beta_m \sim \text{Normal}(0, 1)$, random-effect SDs $\sim \text{Exponential}(2)$, correlations $\sim \text{LKJ}(2)$, $\sigma \sim \text{Exponential}(2)$;
   - 4 chains × 2000 iterations (1000 warm-up). Where convergence was poor, they used 4000 iterations and tighter priors.

   Here, roughly:

   $$\text{RT} \sim \text{story} + \text{length} + \text{frequency} + \text{surprisal} + (0 + \text{story} + \text{story}:(\text{length} + \text{frequency} + \text{surprisal}) \mid \text{child})$$

   with `family = lognormal()`. One difference from their design: their two sessions are the same readers on different occasions, and here the two "tasks" are two different stories in one session. So the story effect also absorbs differences between the two texts. Needs D3–D5.

## Goal C: regression and functional form

Pre-registered: "a series of bayesian mixed effect models predicting RT from word length, predictability and frequency; using either log or normal scales for the independent x dependent variables."

The current big-3 model is a preliminary lme4 model and isn't this. Needs D6–D11.

**Exploratory addition (not pre-registered; planned 2026-10-19): is the surprisal effect linear?** The goal C grid only compares surprisal with probability, and its best model (lognormal; surprisal, Zipf frequency, length) is linear in surprisal on the log-RT scale. That is exponential in ms, so it doesn't answer whether RT in ms is linear in surprisal. The by-word-means GAM in `study1_analysis.Rmd` rises roughly linearly in ms and then flattens above about 10 bits, where words are sparse. Plan for a direct test:

- Fit on both RT scales (ms and log ms) and report both, since "linear" means something different on each.
- Test the nonlinear part itself, not the overall effect: a linear surprisal term plus a smooth of the deviation from linear, or a linear-surprisal model against a smooth-surprisal model compared by ML/AIC. The p-value of a plain `s(surprisal)` tests any effect, not nonlinearity.
- Fit trial-level data with `mgcv::bam`, with by-child random intercepts and surprisal slopes and a by-word random intercept. Every child reads the same ~560 words, so without the by-word term repeated readings of a word are treated as independent and spurious wiggles look significant.
- Same controls as NS-Maze: `te(frequency, length)` and the previous word's surprisal and `te(frequency, length)`.
- Expect wide intervals above about 10 bits: two ~300-word stories have few high-surprisal words. Worth planning for in the next study's materials.

## Goal D: relationship with age

Pre-registered:

1. "age split half and repeat C to determine if the best fitting functional forms differ by age"
2. "Using the best fitting of the models from C, we will add age as a (continuous) interaction term."

Not done, and depends on goal C. Needs D12.

Decided 2026-10-19:

- **Split half:** refit all 16 goal C models (2 RT scales × 2³ predictor scales) within each age half, split at 126 months (F6): 76 younger and 91 older children. That's 32 fits, each with PSIS-LOO, compared within each half. All 16 because the question is whether the best functional form differs by age, which needs the whole grid in each half. Predictors keep their full-data z-scoring, so slopes are on the same scale in both halves and in goal C.
- **Age interaction:** the best goal C model by LOO (lognormal; surprisal, Zipf frequency, length; `c_rt-log_pred-log_freq-log_len-linear`), plus age in years, centered on the mean age of the children (D12), interacting with each predictor: `rt ~ (surprisal + frequency + length) * age + (1 + surprisal + frequency + length | child)`. Age varies only between children, so there is no by-child age slope. The model with log length was within 1 SE of it (ELPD −13.1 ± 12.6), so "best" here is the top-ranked model, not a clear winner.
- Code: `fit_prereg_models.R` (`list-d`; fits in `analysis/models/model_results/goal_d/`), submitted with `bash analysis/cluster/submit_all.sh d`.

## Infrastructure

- brms, cmdstanr (CmdStan 2.38.0), and loo are installed locally, and the machine has 16 cores. Whether the fits are fast enough locally is unknown until one runs (D13).
- Proposed structure, which keeps the report from refitting anything:
  - `analysis/models/fit_prereg_models.R` fits each model once and saves it with brms `file =` to `analysis/models/model_results/<name>.rds`. It reads the same analysis sample as the report. To avoid two copies of the exclusion code drifting apart, the sample is written out once (`analysis/models/data_for_models/analysis_sessions.csv`) by the report or a small script.
  - `analysis/prereg_analyses.Rmd` only reads the saved fits and reports them. It stops if a fit is missing or was fit to a different sample, by checking a hash of the data stored alongside the fit.
  - Before the full runs, a test fit on about 20 children to check timing and convergence.

## Decisions needed

**Exclusions**

- **D1.** Confirm that dropping repeat sessions, first words, and RTs outside 100–5000 ms are reported as deviations from or additions to the pre-registration. Should the pre-registered-only exclusions (just "didn't finish" and accuracy) also be run as a robustness check?
* we should check what RT distributions to use -- check what we did in nat-stories-maze, and check distributionally on the kids -- might be that something like 200-7000 or something is better, but yes, we should exclude outlier/implausible RTs. and exclude 1st words. no robustness checks yet. 

**Goal B**

- **D2.** Per-child "correlations": simple correlations (current) or per-child multiple-regression slopes?
run both
- **D3.** Follow Haller et al.'s Eq. 5 exactly (lognormal, z-scored predictors, their priors, no by-word effects), translating their code from the DiLi-Lab repo? Or adapt it, e.g. by adding a by-word intercept? Suggested: follow it exactly, since that's what was pre-registered.
yes, follow exactly to start with
- **D4.** Report reliability for the intercept (overall speed) and all three slopes, as Haller et al. do? Suggested: yes.
yes, all 3
- **D5.** Haller et al. use lognormal. Keep that regardless of goal C's result, or switch to goal C's winning scale? Suggested: keep lognormal, so goal B doesn't wait on goal C.
yes, lognormal is good

**Goal C**

- **D6.** What exactly is the grid of "log or normal scales"? A suggested reading:
  - DV: RT (Gaussian) vs. log RT (or a lognormal family).
  - IV: each predictor on a linear vs. log scale.
* there is some debate in the literature on the functional form between predictability and RT that we want to test. so we want linear and log RT x linear and log (frequency, predictability, length) -- let's see how fitting times look, I think the 16 models probably, but we can check. 

  But two predictors are already logs. Surprisal is −log₂ of probability, and Zipf frequency is log₁₀ of frequency. So does "normal scale" mean raw probability and raw frequency, or just the values as they are? And is length raw vs. log length? Should all predictors switch scale together (giving 2 × 2 = 4 models), or each separately (2 DV scales × 2³ IV scales = 16 models)?
- **D7.** How to pick the "best fitting" model: LOO (expected log predictive density, ELPD), or something else? Note that LOO can't directly compare a model of RT with a model of log RT. That needs a Jacobian adjustment, or comparison on one shared scale.
tell me more about the options here! ... what did we use for refbank comparison? would that work here? 

- **D8.** Predictability source: GPT-2 small (current) only, or other LMs too (e.g. the child-input models in `notes/lm-research/`)? Anything beyond GPT-2 is presumably exploratory.
for now gpt2small
- **D9.** Spillover: current word only (as pre-registered), or also previous-word predictors? Maze usually has little spillover.
current word only 
- **D10.** Random-effects structure: maximal by-child slopes for all three predictors. Add a by-word intercept, as in the lme4 model? Haller et al. leave it out.
let's follow Haller for now, but note this as a robustness check for the future
- **D11.** Priors: Haller et al.'s (above) for the log-RT models? The raw-RT models need priors on the ms scale, e.g. $\beta_0 \sim \text{Normal}(1000, 500)$ and $\beta_m \sim \text{Normal}(0, 200)$ for z-scored predictors.
do haller's make sense? we have presumably slower data b/c kids and maze. and intercept at least needs to cover our data distribution (so center around 1second). 

**Goal D**

- **D12.** Where to split for "age split half": the median age of the 167 kept children, or a fixed age (e.g. 10.5 years)? Is age centered for the continuous interaction model?
yes, center age. for split half -- 10.5 is good. 

**Infrastructure**

- **D13.** Fit locally, or on Sherlock if the test fit is slow?
we use engaging now b/c at MIT -- text run on local, and if it's slow, use engaging. 
- **D14.** OK to add `analysis/models/data_for_models/analysis_sessions.csv` as the single source of truth for the sample?
yes, write a "for models" data csv. 

## Follow-up questions (round 2, 2026-10-15)

These follow up on the answers above. The facts behind them come from:
- the Boyce & Levy (2023) NS-Maze paper PDF in Zotero (the NS-Maze analysis code isn't on this machine);
- the code in `~/Research/refbank-dataset-paper`;
- the kids' RTs in `data/expt1/maze.csv`.

**F1 (follows D1). RT cutoffs, and words after a mistake.**
- NS-Maze (paper, section 3.6.2) dropped:
  - RTs under 100 or over 5000 ms;
  - the first word of each sentence;
  - words with a mistake *or after a mistake in the same sentence*.
- **The current report keeps words after a mistake.** Should we drop them, as NS-Maze did?
- How much each cutoff keeps, for correct RTs in sessions that finished with accuracy of at least 0.8 (88,737 words). This is approximately the analysis sample: repeat sessions weren't removed.

  | cutoff | data kept |
  |---|---|
  | 100–5000 ms | 99.36% |
  | 200–7000 ms | 99.49% |
  | 150–10000 ms | 99.72% |

  For reference, 0.5% of RTs are under 339 ms and 0.5% are over 5182 ms. The median is 1050 ms.
- Suggested: 100–5000 ms, to match NS-Maze. The queued double-press RTs (0–5 ms; see `notes/TODO.md`) are removed by any of these.
okay lets do 100-5000, but we are keeping words after mistakes. 


**F2 (follows D6). What "linear" and "log" mean for each variable.** Proposed reading of the 16 models (2 RT scales × 2³ predictor scales):

| variable | linear | log |
|---|---|---|
| RT | ms, Gaussian | ms, `lognormal()` family |
| predictability | probability, $p = 2^{-\text{surprisal}}$ | surprisal (bits) |
| frequency | occurrences per billion words, $10^{\text{Zipf}}$ (Zipf is log₁₀ per billion words; corrected 2026-10-15 from $10^{\text{Zipf} - 3}$, which is per million) | Zipf |
| length | characters | log characters |

Raw probability and raw frequency are very skewed, but that is the functional-form question. All predictors are z-scored after transforming. Is this the intended grid?

yes, correct
**F3 (follows D7). How to compare models.**
- Refbank (`refbank-dataset-paper/code/run_reduction_loo.R`, `save_preds.R`) used PSIS-LOO and ELPD with `loo_compare()`. Its log-outcome models were Gaussian on log(words), with a manual Jacobian correction ($\log p(y) = \log p(\log y) - \log y$) to put them on the raw scale.
- Here, if the log-RT models use brms's `lognormal()` family, their likelihood is already over RT in ms. So `loo_compare()` across all 16 models works with no correction. Suggested: do that.
- Two things noticed in refbank, for the record:
  - The paper text doesn't mention the Jacobian correction.
  - The final comparison mixes moment-matched LOO (raw models) with plain PSIS-LOO (corrected log models).


  If we do our own correction for anything, we should use one LOO method for all models, report it, and report Pareto-k diagnostics.
- **Memory:** a pointwise log-likelihood matrix of 4000 draws × about 89,000 words is about 2.8 GB per model. Options are `loo::loo_subsample()` or computing LOO from fewer draws. The test fit will show whether this is a problem.
- Alternative: K-fold cross-validation holding out children. It's more directly about new children, but costs K refits × 16 models.

yes, loo_compare or some approximation 

**F4 (follows D11). Priors.** Our data: mean log RT 7.0 (about 1100 ms), within-session SD of log RT 0.39, and SD of the sessions' mean log RT 0.18. Raw RT: mean 1210 ms, SD 600 ms. All on the same approximate sample as F1, after the 100–5000 ms cutoff.
- **Lognormal models, including goal B:** Haller et al.'s $\beta_0 \sim \text{Normal}(6, 1)$ is centered on about 400 ms. Suggested: $\beta_0 \sim \text{Normal}(7, 1)$ (about 1100 ms), and keep their other priors:
  - $\beta_m \sim \text{Normal}(0, 1)$;
  - random-effect SDs and $\sigma \sim \text{Exponential}(2)$, with a mean of 0.5, which is consistent with the 0.18 and 0.39 above;
  - LKJ(2).
 
 agreed, move intercept to 7,1; keep other priors 

  For goal B this would be the only change from "follow Haller exactly". OK?
- **Gaussian raw-RT models:** NS-Maze used $\text{Normal}(1000, 1000)$ for the intercept, $\text{Normal}(0, 500)$ for slopes and SDs, and LKJ(1). The paper gives no prior on $\sigma$. Suggested: those, plus $\sigma \sim \text{Exponential}(1/600)$ (a mean of 600 ms).

agreed 

**F5 (follows D2).** Fit the per-child multiple-regression slopes on log RT, to match the lognormal models? Suggested: yes.

yes

**F6 (follows D12).** Ten and a half years is 126 months. Children aged exactly 126 months go in the older half.
good

**F7 (follows D14).** Proposed:
- Write `analysis/models/data_for_models/model_data.csv`, containing exactly the rows the models use, with predictors on both scales.
- Move the exclusion rules out of `study1_analysis.Rmd` into `analysis/data_prep/exclusions.R`. The report and the CSV script would both use it, so there's one copy of the rules.

OK?
good

**F8 (follows D13).** Running on Engaging needs your account and partition, and a check that R, brms and CmdStan work there. The `r-hpc-env` skill only covers Sherlock. This can wait until the local test fit shows whether it's needed.
see paper-b for something that used engaging -- feel free to update the skill to cover engaging 
## Progress

- 2026-10-15: step 1 done.
  - The exclusion rules are in `analysis/data_prep/exclusions.R`, used by both `study1_analysis.Rmd` and `analysis/models/make_model_data.R`. The report re-rendered with the same tables, text, and figures as before.
  - `analysis/models/data_for_models/model_data.csv` has 85,763 words from 167 sessions (91 older, 76 younger children).
  - The report now also counts completion per child.
  - `analysis/models/fit_prereg_models.R` is written.
- 2026-10-15: test fit done (`Rscript analysis/models/fit_prereg_models.R test`; 20 random children, 10,048 words; 4 chains × 2000 iterations, 4 threads per chain, locally). The first attempt died without output and was rerun.

  | model | time | max R-hat | divergences |
  |---|---|---|---|
  | goal B two-task | 15.0 min | 1.006 | 0 |
  | goal C, log RT, all-log predictors | 5.3 min | 1.006 | 0 |
  | goal C, linear RT, all-log predictors | 5.3 min | 1.005 | 0 |

  - PSIS-LOO on the log-RT goal-C model: 0.4 min, all Pareto k < 0.7. Its log-likelihood matrix is 0.32 GB, extrapolating to about 2.7 GB on the full data. This machine has 13 GB RAM (about 6 GB free), so full-data LOO may be tight.
  - Extrapolating linearly in the number of words (×8.5): goal B about 2 h, each goal-C model about 45 min, so the 16 goal-C models about 12 h. This is a rough guess; more children also means more random effects.
  - All 17 full fits (goal B and the 16 goal-C models) go to Engaging instead, so they run in parallel and full-data LOO has enough memory. The local goal-B fit was stopped.
  - Each model is one SLURM job: `analysis/cluster/submit_all.sh` submits `analysis/cluster/fit_model.slurm` once per name from `Rscript analysis/models/fit_prereg_models.R list`. A job has 16 CPUs and 32 GB, and a 24 h limit.
  - Each goal-C job also computes PSIS-LOO on the full data and saves it in the fit's .rds (`fit$criteria$loo`). Checked locally on a test fit: it is saved, and isn't recomputed on a rerun.
- 2026-10-16: first full fits on Engaging (2000 iterations, 1000 warmup, as in Haller et al.).
  - 4 of 17 jobs failed at compilation. All jobs built CmdStan's `main_threads.o` at once, and some linked a half-written copy. Resubmitted, and all 17 finished (20–63 min each).
  - None converged well enough: max R-hat 1.016–1.070, min bulk ESS 56–118, min tail ESS 42–394. No divergences, and no Pareto k > 0.7 in any goal-C LOO. The worst parameter is usually `b_Intercept` (sometimes `sd_child__Intercept`), mixing slowly against the 167 child intercepts.
  - **Deviation:** refitting all 17 with 8000 iterations including 4000 warmup (4× Haller et al.'s). Job memory raised to 64 GB for the larger LOO matrix (about 11 GB). The old fits are in `analysis/models/model_results/full_2000iter/`.
  - Preliminary goal-C ELPDs from the old fits (not to be relied on): log RT beats linear RT by about 23,600 in every pairing, and surprisal beats probability by about 550 among log-RT models. The lognormal models' ELPD is on the ms scale, so it is directly comparable with the Gaussian models' (no Jacobian needed; D7).
- 2026-10-16: refits on Engaging (8000 iterations, 4000 warmup, 64 GB).
  - Sampling finished for all 17 (50–210 min each), and every fit is saved. Max R-hat 1.006–1.037 (9 of 17 above 1.01; worst `c_rt-log_pred-log_freq-log_len-log` at 1.037). One model (`c_rt-linear_pred-linear_freq-linear_len-log`) had 2 divergent transitions; the rest had none. `b_Intercept` bulk ESS is still the lowest (e.g. 284 in `c_rt-linear_pred-log_freq-linear_len-linear`, 574 in `b_two_task`).
  - 14 of the 16 goal-C jobs were killed for running out of memory during PSIS-LOO, after their fits were saved. Only `c_rt-linear_pred-linear_freq-log_len-log` and `c_rt-linear_pred-log_freq-linear_len-linear` have LOO (both 0 Pareto k > 0.7), and both peaked at about 64 GB.
- 2026-10-19: decided this convergence (max R-hat ≤ 1.037) is good enough; no further refitting. Job memory raised to 128 GB and all 17 jobs resubmitted so the 14 missing LOOs get computed. The saved fits load without resampling, and fits that already have LOO skip it.
  - Engaging's monthly maintenance (2026-10-20 00:00–21:00) blocked the 24 h jobs from starting, so their time limit was lowered to 4 h with `scontrol update` (jobs 26368696–26368716). `fit_model.slurm` still asks for 24 h, which a fresh fit needs.
  - All 17 jobs finished (8–19 min per LOO, peak memory about 76 GB, one at 87 GB). All 16 goal-C fits now have LOO, with no Pareto k > 0.7. The fits were copied to `analysis/models/model_results/full/` locally.
  - Report: `analysis/models/summarise_prereg_fits.R` summarises each fit once into `analysis/models/model_results/full_summaries/` (about 1 min per fit), and `analysis/reports/prereg_models.Rmd` renders from the summaries (about 20 s). It describes the models and shows the convergence, goal-B reliabilities, goal-C slopes, binned posterior predictions against the observed means, simulated RT distributions, and LOO comparisons.
- 2026-10-19: goal D code (see goal D above). Local test on the 20 test children: the younger-half best model sampled in 5.3 min (max R-hat 1.001, no divergences) and was fit to exactly the younger half's rows; its LOO was killed for memory locally (about 4 GB free), so LOO is left to the cluster, where the same `add_loo()` ran for goal C. The age model sampled in 13 min (max R-hat 1.002, no divergences).
  - Submitted the 33 goal D jobs on Engaging (`submit_all.sh d`; jobs 26420019–26420107), with the same 8000 iterations / 4000 warmup and 128 GB. Monthly maintenance (2026-10-20 00:00–21:00) blocked 24 h jobs from starting, so the 32 half-data jobs' time limit was lowered to 4 h with `scontrol update`; 11 started that evening. The full-data age model (`d_age_interaction`) kept 24 h and waits for maintenance to end. A half job that hits 4 h is killed with nothing saved and has to be resubmitted.
  - Next: `rsync -av engaging:kid-maze-passages/analysis/models/model_results/goal_d/ analysis/models/model_results/goal_d/`, then `Rscript analysis/models/summarise_prereg_fits.R d` and render `analysis/reports/prereg_goal_d.Rmd`.
- 2026-10-19 (evening): all 32 half-data jobs completed (`sacct` COMPLETED; 37–50 min each, under the 4 h limit). Max R-hat 1.003–1.032, no divergences, no Pareto k > 0.7 (max 0.32). Copied back to `analysis/models/model_results/goal_d/` and summarised into `analysis/models/model_results/goal_d_summaries/` with `summarise_prereg_fits.R`'s functions (its `d` mode needs all 33 fits, so it was run through a one-off driver; the summaries have the same provenance, so `summarise_prereg_fits.R d` skips them later). All 32 passed `check_fit` (settings, rows = that half's rows, LOO present).
  - Preliminary split-half results (from the summaries, not yet in the rendered report):
    - The best model is the same in both halves, and the same as on all the data: lognormal; surprisal, Zipf frequency, length (`c_rt-log_pred-log_freq-log_len-linear`).
    - Log length is close behind in both halves: ELPD −1.9 ± 7.9 (younger), −11.5 ± 10.0 (older).
    - Surprisal beats probability in every matched pair in both halves (by 197–228 younger, 335–405 older). Log RT beats linear RT by about 9,500 (younger) and 14,000 (older).
    - Zipf beats raw frequency by more than 2 SE in 4 of 8 pairs in the older half and 1 of 8 in the younger; linear length beats log length by more than 2 SE in 7 of 8 (older) and 4 of 8 (younger). The younger half has fewer children and words (76 / 38,502 vs. 91 / 47,261), so smaller ELPD differences there partly reflect less data.
    - Slopes of the best model (log ms per SD), younger vs. older: surprisal 0.083 vs. 0.089, Zipf frequency 0.012 vs. 0.013, length 0.048 vs. 0.052; intercept 7.07 vs. 6.96 (older children faster).
  - Still pending: `d_age_interaction` (job 26420107, 24 h limit), waiting for maintenance to end (2026-10-20 21:00).
- 2026-10-21: `d_age_interaction` (job 26420107) completed (`sacct` COMPLETED; started 2026-10-20 13:46, 37 min). Max R-hat 1.020 (`b_Intercept`, bulk ESS 373, tail ESS 787), no divergences, within the 10-19 convergence bar (max R-hat ≤ 1.037). Copied back, summarised with `summarise_prereg_fits.R d` (the 32 half summaries were skipped as up to date), and `prereg_goal_d.Rmd` rendered for the first time with no warnings; its tables and all three plots were checked against the summaries above.
  - Age model (log ms; age in years, centered): age main effect −0.046 [−0.064, −0.028] per year (older children faster). The age interactions with all three slopes are small and their 95% intervals include 0: surprisal × age 0.0029 [−0.0005, 0.0062], Zipf frequency × age 0.0010 [−0.0029, 0.0049], length × age 0.0028 [−0.0009, 0.0065]. The main-effect slopes are close to the goal C ones (surprisal 0.087, Zipf frequency 0.013, length 0.050).
  - `study1_analysis.Rmd`'s overview table and section D now point to `prereg_goal_d.Rmd`.

## Suggested order

1. Decide D1, D2, D13 and D14. Write out the analysis sample and the small goal-A additions.
2. Decide D3–D5, then run the goal-B two-task model (it doesn't depend on goal C if D5 keeps lognormal). Start with a test fit on a subset for timing.
3. Decide D6–D11. Fit the goal-C grid and compare (D7).
4. Goal D (D12): refit all 16 goal C models within each age half (decided 2026-10-19, see goal D above), then add the age interaction.
5. Write `prereg_analyses.Rmd`, with a deviations section built from D1 and anything that comes up later.
