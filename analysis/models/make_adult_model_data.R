# Writes analysis/models/data_for_models/adult_model_data.csv: the adult control's version of
# analysis/models/data_for_models/model_data.csv, for fitting the children's brms models to the
# adults (analysis/models/fit_prereg_models.R, group "adults").
#
# Same row rules as make_model_data.R: kept participants (import_adult.R's
# `kept`: one run, all passage sentences read, accuracy >= ACCURACY_THRESHOLD),
# correct first selections, RT 100-5000 ms, first word of each sentence dropped
# (analysis/data_prep/exclusions.R). The word predictors are taken from model_data.csv,
# so every word has exactly the children's values; the script stops if an adult
# word isn't in model_data.csv. Run make_model_data.R first.
#
#   Rscript analysis/models/make_adult_model_data.R

library(tidyverse)
library(here)
source(here("analysis", "data_prep", "exclusions.R"))

WORD_KEYS <- c("story", "sentence", "word_position")
# Per-word columns of model_data.csv: the same for every child who read the word.
WORD_COLUMNS <- c("word", "surprisal", "probability", "zipf_frequency", "frequency_per_billion",
                  "length", "log_length", "word_in_story", "prev_word", "prev_surprisal",
                  "prev_zipf_frequency", "prev_length")

participants <- read_csv(here("data", "expt1_adult", "participants.csv"), show_col_types = FALSE)
adult_maze <- read_csv(here("data", "expt1_adult", "maze.csv"), show_col_types = FALSE)
child_model_data <- read_csv(here("analysis", "models", "data_for_models", "model_data.csv"), show_col_types = FALSE)

# One row per word that any child has in the models, with its predictors.
word_predictors <- child_model_data |> distinct(across(all_of(c(WORD_KEYS, WORD_COLUMNS))))
stopifnot("model_data.csv has a word with two sets of predictors" =
            !anyDuplicated(select(word_predictors, all_of(WORD_KEYS))))

kept_participants <- participants$participant[participants$kept]
# The exclusion helpers name the reader `session`, as the children's data does.
passage_words <- adult_maze |>
  filter(!is_practice) |>
  rename(session = participant)
rt_words <- passage_words |>
  select_analysis_words(kept_participants) |>
  select_rt_words() |>
  rename(participant = session)

# Every kept participant must have each story sentence exactly once.
sentences_per_participant <- passage_words |>
  filter(session %in% kept_participants) |>
  summarise(n_trials = n_distinct(trial_index), n_sentences = n_distinct(story, sentence), .by = session)
stopifnot(
  setequal(sentences_per_participant$session, kept_participants),
  all(sentences_per_participant$n_sentences == N_PASSAGE_SENTENCES),
  all(sentences_per_participant$n_trials == N_PASSAGE_SENTENCES)
)

missing_words <- rt_words |> distinct(across(all_of(WORD_KEYS))) |> anti_join(word_predictors, by = WORD_KEYS)
if (nrow(missing_words) > 0) {
  stop(nrow(missing_words), " adult RT word(s) are not in model_data.csv, e.g. ",
       str_flatten_comma(head(str_c(missing_words$story, " ", missing_words$sentence, ":",
                                    missing_words$word_position), 5)))
}

adult_model_data <- rt_words |>
  select(participant, passage, all_of(WORD_KEYS), shown_word = word, rt) |>
  left_join(word_predictors, by = WORD_KEYS) |>
  select(participant, all_of(WORD_KEYS), passage, shown_word, rt, all_of(WORD_COLUMNS))

stopifnot(
  nrow(adult_model_data) == nrow(rt_words),
  # the word the adult saw is the word the predictors belong to
  identical(adult_model_data$shown_word, adult_model_data$word),
  !anyNA(adult_model_data),
  !anyDuplicated(select(adult_model_data, participant, all_of(WORD_KEYS))),
  setequal(unique(adult_model_data$participant), kept_participants),
  all(adult_model_data$rt >= MIN_RT & adult_model_data$rt <= MAX_RT),
  all(adult_model_data$word_position > 1),
  setequal(unique(adult_model_data$story), c("dinosaurs", "whales")),
  all(adult_model_data$passage %in% c(1, 2)),
  # each participant read each story in one position
  nrow(distinct(adult_model_data, participant, story, passage)) ==
    nrow(distinct(adult_model_data, participant, story))
)

adult_model_data <- adult_model_data |> select(-shown_word)
write_csv(adult_model_data, here("analysis", "models", "data_for_models", "adult_model_data.csv"))
message("Wrote ", nrow(adult_model_data), " words from ", n_distinct(adult_model_data$participant),
        " participants to analysis/models/data_for_models/adult_model_data.csv (children: ", nrow(child_model_data),
        " words from ", n_distinct(child_model_data$child), ")")
