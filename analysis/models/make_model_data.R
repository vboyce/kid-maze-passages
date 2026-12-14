# Writes analysis/models/data_for_models/model_data.csv: one row per word that the pre-registered
# RT models use (see analysis/docs/prereg_plan.md), with the word's predictors on
# both the linear and the log scale. Also the word's position in its story and
# the previous word's predictors, for the exploratory spillover model.
#
# The rows are the RT words of analysis/reports/study1_analysis.Rmd: the analysis
# sessions, correct first selections, RT 100-5000 ms, first word of each
# sentence dropped. The rules are in analysis/data_prep/exclusions.R.
#
#   Rscript analysis/models/make_model_data.R

library(tidyverse)
library(here)
source(here("analysis", "data_prep", "exclusions.R"))

# Age split for goal D: children this old or older are in the older half.
AGE_SPLIT_MONTHS <- 126  # 10.5 years

sessions <- read_csv(here("data", "expt1", "sessions.csv"), show_col_types = FALSE)
maze <- read_csv(here("data", "expt1", "maze.csv"), show_col_types = FALSE)
word_predictors <- read_csv(here("analysis", "predictors", "output", "word_predictors.csv"), show_col_types = FALSE)

# Each word's position in its story, and the previous word's predictors
# (spillover). The first word of each sentence is not an RT word, so for every
# RT word the previous word is the one before it in the same sentence.
story_words <- word_predictors |>
  arrange(topic, sentence, word_position) |>
  mutate(word_in_story = row_number(),
         prev_word = lag(word),
         across(c(surprisal, zipf_frequency, length), lag, .names = "prev_{.col}"),
         .by = topic)

passage_words <- maze |> filter(!is_practice)
session_accuracy <- compute_session_accuracy(passage_words)
exclusion_flags <- compute_exclusion_flags(sessions, session_accuracy)
analysis_sessions <- select_analysis_sessions(exclusion_flags)
analysis_words <- select_analysis_words(passage_words, analysis_sessions)
rt_words <- select_rt_words(analysis_words)

# import_data.R sets finished_reading from the number of trials, so a sentence
# shown twice (a rerun in a future export) would pass as a finished session
# and add duplicate rows. Every analysis session must have each story sentence
# exactly once.
N_STORY_SENTENCES <- 49
sentences_per_session <- analysis_words |>
  summarise(n_trials = n_distinct(trial_index), n_sentences = n_distinct(topic, sentence), .by = session)
stopifnot(
  nrow(distinct(word_predictors, topic, sentence)) == N_STORY_SENTENCES,
  setequal(sentences_per_session$session, analysis_sessions),
  all(sentences_per_session$n_sentences == N_STORY_SENTENCES),
  all(sentences_per_session$n_trials == N_STORY_SENTENCES)
)

model_data <- rt_words |>
  select(session, passage, topic, sentence, word_position, word, rt) |>
  left_join(story_words |> select(topic, sentence, word_position, predictor_word = word,
                                  length, zipf_frequency, surprisal, word_in_story, prev_word,
                                  prev_surprisal, prev_zipf_frequency, prev_length),
            by = c("topic", "sentence", "word_position")) |>
  left_join(sessions |> select(session, child, age_months), by = "session") |>
  mutate(
    # predictors on the linear scale (the files have the log scale, except length)
    probability = 2^(-surprisal),
    frequency_per_billion = 10^zipf_frequency,
    log_length = log(length),
    age_half = if_else(age_months >= AGE_SPLIT_MONTHS, "older", "younger")
  ) |>
  select(child, session, age_months, age_half, story = topic, passage, sentence, word_position,
         word, rt, surprisal, probability, zipf_frequency, frequency_per_billion,
         length, log_length, word_in_story, prev_word, prev_surprisal, prev_zipf_frequency,
         prev_length)

# Checks on the output. Every row must be a word the RT analyses use, with
# all its predictors; any surprise here should stop the script.
stopifnot(
  # every word got its own predictors (the join keys line up with the words)
  identical(model_data$word, rt_words$word),
  identical(word_predictors$word[match(paste(model_data$story, model_data$sentence, model_data$word_position),
                                       paste(word_predictors$topic, word_predictors$sentence,
                                             word_predictors$word_position))],
            model_data$word),
  !anyNA(model_data),
  !anyDuplicated(select(model_data, session, story, sentence, word_position)),
  setequal(unique(model_data$session), analysis_sessions),
  # one session per child, so child and session are interchangeable here
  n_distinct(model_data$child) == n_distinct(model_data$session),
  all(model_data$rt >= MIN_RT & model_data$rt <= MAX_RT),
  all(model_data$word_position > 1),
  setequal(unique(model_data$story), c("dinosaurs", "whales")),
  all(model_data$probability > 0 & model_data$probability <= 1),
  all(model_data$frequency_per_billion > 0),
  all(model_data$length >= 1),
  # the previous word is the one before it in the same sentence
  identical(model_data$prev_word,
            word_predictors$word[match(paste(model_data$story, model_data$sentence, model_data$word_position - 1),
                                       paste(word_predictors$topic, word_predictors$sentence,
                                             word_predictors$word_position))]),
  all(model_data$passage %in% c(1, 2)),
  # each child read each story in one position
  nrow(distinct(model_data, child, story, passage)) == nrow(distinct(model_data, child, story))
)

write_csv(model_data, here("analysis", "models", "data_for_models", "model_data.csv"))
message("Wrote ", nrow(model_data), " words from ", n_distinct(model_data$session),
        " sessions (", sum(model_data$age_half == "older"), " words in the older half) to ",
        "analysis/models/data_for_models/model_data.csv")
