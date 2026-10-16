# Analysis TODO

Planned analyses for expt-1. The current data (08-14-2026 export) is a first ~10% check; the framework is being set up for the full data. Data-collection caveats that affect analysis (e.g. `cumrt` missing the 150 ms guard, `passage` being presentation order not topic) are in the root `TODO.md`, under "Affects how expt-1 data should be analyzed".

## Import / data setup

- [x] Hand-code conditions, languages, and parent feedback categories into `data/demographic_coding.csv` (all 97 sessions with free text in the 10-13-2026 export), then run `analysis/import_data.R`.
- [ ] Hand-code the children's exit-survey answers if counts are wanted. `analysis/feedback_summary.Rmd` only lists them.
- [ ] Fix formatting issues in the rendered `analysis/feedback_summary.html` (flagged 10-15-2026; specifics not yet noted).
- [x] Check that `no_child_visible` matches the wording actually used in `consent.comment` (pattern broadened after the 10-08-2026 export; 15 of 25 comments match).
- [ ] Decide how to code the other consent comments (restarts/duplicates, audio problems, children in background). `import_data.R` lists them in a warning on each run.
- [x] Add a `topic` column to `maze.csv` (dinosaurs / whales), recovered by matching each trial's words against `experiment/src/passages.js`. `passage` is still the presentation position (1 or 2).
- [x] Rewrite `analysis/basic_analysis.Rmd`. Replaced by `analysis/study1_analysis.Rmd`, which follows the study 1 analysis outline; `basic_analysis.Rmd` (the Quarto template) can be deleted.
- [ ] Delete the old import outputs in `data/` (`08-14-2026_all-responses_*.csv`); the exit-survey one contains birthdates.
- [ ] Cross-study linking of children/families: deferred. Re-export from CHS with global IDs when needed and join on `response_id` in `data/participant_key.csv`. Then decide: lab master key file vs. keyed hash.

## Sanity checks on the distribution of the data

- [ ] Children's ages.
- [ ] Completion vs. non-completion (`completed`, `finished_reading`, `n_passage_sentences`), and where non-completers stopped.
- [ ] How long it took: total session time, and per selection (word-level RT).
- [ ] Accuracy, overall and per child.
- [ ] RTs correlate with word length, frequency, and maybe age.

## Reliability and psychometrics

- [ ] Test-retest (split-half) reliability of per-child RT across the two stories.
- [ ] Basic psychometric analyses, following Natural Stories Maze: Boyce & Levy (2023), "A-maze of Natural Stories: Comprehension and surprisal in the Maze task", *Glossa Psycholinguistics* 2, [doi:10.5070/G6011190](https://doi.org/10.5070/G6011190) (PDF in Zotero). What it did:
  - Per-participant accuracy distribution. In NS-Maze it was bimodal, and participants below 80% accuracy were excluded.
  - Split-half sensitivity. Participants are randomly split into two halves within each story, per-word mean RT is averaged to the sentence level, and the halves are correlated (0.36 within Maze vs. 0.23 within SPR). This is an item-level reliability, complementary to the per-child test-retest above.
  - Word exclusions: the first word of each sentence (paired with x-x-x; here "---"), RT < 100 or > 5000 ms, words with a mistake or after a mistake in the same sentence, words with no surprisal/frequency value, and words any LM splits into multiple tokens.

## Exclusions and robustness

Decide on exclusion criteria and a set of related robustness tests. Focus on sessions with complete data, but consider:

- [ ] Children who restarted (`session_number > 1`, `completed_previously`, `finished_reading_previously`).
- [ ] Children with reported diagnoses (`conditions`).
- [ ] Sessions where we might suspect parent involvement.
- [ ] `no_child_visible` sessions.

## Surprisal and frequency

- [ ] Source word-level surprisal and frequency estimates.
- [ ] Fit prediction models of RT from surprisal and frequency. NS-Maze (Boyce & Levy 2023) is a template:
  - Predictors: length (characters, excluding end punctuation), log unigram frequency, and surprisal from several LMs, each for the current and the previous word (spillover).
  - GAMs on by-word mean RT for the shape of the surprisal effect.
  - Bayesian LMMs (brms) with surprisal, length, frequency, surprisal × length and frequency × length, with maximal by-subject random effects and a word-token random intercept.
  - LM comparison: by-item `lm()` with one vs. two surprisal sources, compared with an F test.

## Planning the next experiment

- [ ] Power planning.
- [ ] Age planning for the materials.
- [ ] Use children's and parents' feedback (`data/feedback.csv`) to plan the length and topics of future materials.
