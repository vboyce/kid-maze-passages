# Exclusion rules for study 1 (expt-1). Used by analysis/reports/study1_analysis.Rmd
# and analysis/models/make_model_data.R, so there is one copy of the rules.
# Expects the tidyverse to be loaded. Defines constants and functions only;
# it doesn't read any data.

# NS-Maze (Boyce & Levy 2023) excluded participants below this accuracy.
ACCURACY_THRESHOLD <- 0.8
N_PASSAGE_SENTENCES <- 49
# Word-level RT exclusions, as in Boyce & Levy (2023) NS-Maze.
MIN_RT <- 100
MAX_RT <- 5000

# Exclusions that define the analysis sample, in the order they're applied.
APPLIED_EXCLUSIONS <- c(
  did_not_finish = "did not finish",
  repeat_of_finished = "repeat of a session that finished",
  repeat_of_unfinished = "repeat of a session that did not finish",
  low_accuracy = str_c("accuracy under ", ACCURACY_THRESHOLD)
)
# Possible exclusions that we don't make; reported after the applied ones.
POSSIBLE_EXCLUSIONS <- c(
  no_consent_video = "child not visible in consent video",
  dyslexia = "reported dyslexia"
)
EXCLUSION_REASONS <- c(APPLIED_EXCLUSIONS, POSSIBLE_EXCLUSIONS)

# Proportion of each session's passage words whose first selection was
# correct. The first word of each sentence is left out: it's paired with "---".
compute_session_accuracy <- function(passage_words) {
  passage_words |>
    filter(word_position > 1) |>
    summarize(accuracy = mean(correct), n_words = n(), .by = session)
}

# One row per session: how much of the passages the child read in earlier
# sessions, and a TRUE/FALSE column for each reason in EXCLUSION_REASONS.
# A session is a repeat only if an earlier session by the same child reached
# the passages.
compute_exclusion_flags <- function(sessions, session_accuracy) {
  session_history <- sessions |>
    arrange(child, session_number) |>
    # the most passage sentences read in any of the child's earlier sessions
    mutate(prior_max_sentences = lag(cummax(n_passage_sentences), default = 0), .by = child) |>
    arrange(session) |>
    left_join(session_accuracy |> select(session, accuracy), by = "session")
  # Only sessions that never reached the passages have no accuracy.
  stopifnot(identical(is.na(session_history$accuracy),
                      session_history$n_passage_sentences == 0))

  flags <- session_history |>
    transmute(
      session,
      prior_max_sentences,
      did_not_finish = !finished_reading,
      repeat_of_finished = prior_max_sentences == N_PASSAGE_SENTENCES,
      repeat_of_unfinished = prior_max_sentences > 0 & prior_max_sentences < N_PASSAGE_SENTENCES,
      low_accuracy = !is.na(accuracy) & accuracy < ACCURACY_THRESHOLD,
      no_consent_video = no_child_visible,
      dyslexia = str_detect(replace_na(conditions, ""), "\\bdyslexia\\b")
    )
  stopifnot(
    setequal(setdiff(names(flags), c("session", "prior_max_sentences")), names(EXCLUSION_REASONS)),
    !anyNA(flags),
    # "finished" here must agree with the import's finished_reading_previously
    identical(flags$repeat_of_finished, session_history$finished_reading_previously)
  )
  flags
}

# The sessions with none of the applied exclusions.
select_analysis_sessions <- function(exclusion_flags) {
  applied <- exclusion_flags |> select(all_of(names(APPLIED_EXCLUSIONS))) |> as.matrix()
  exclusion_flags$session[rowSums(applied) == 0]
}

# Passage words in the analysis sessions, without the first word of each
# sentence. The error analyses use these as they are.
select_analysis_words <- function(passage_words, analysis_sessions) {
  passage_words |>
    filter(session %in% analysis_sessions, word_position > 1)
}

# The words the RT analyses use: correct first selections within the RT range.
# Words after a mistake in the same sentence are kept.
select_rt_words <- function(analysis_words) {
  analysis_words |>
    filter(correct == 1, rt >= MIN_RT, rt <= MAX_RT)
}
