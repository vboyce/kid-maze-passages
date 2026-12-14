# Per-reader estimates shared by the adult sample-size scripts:
# analysis/deprecated/adult_sample_size.R (planning, from NS-Maze adults) and
# analysis/deprecated/adult_precision.R (the check on the Prolific adults collected).
# Expects the tidyverse and here to be loaded and analysis/data_prep/exclusions.R sourced.
# Defines functions and constants only; it doesn't read any data.

TWELVE_YEARS_IN_MONTHS <- 144

# ---- Word predictors (current word only) ----
read_predictors <- function(file) {
  read_csv(here("analysis", "predictors", "output", file), show_col_types = FALSE) |>
    mutate(story = as.character(topic)) |>
    select(story, sentence, word_position, length, zipf_frequency, surprisal)
}

# A word is "after a mistake" if an earlier word in its sentence had a
# first-selection error. The first word of each sentence is dropped.
prepare_words <- function(words, predictors) {
  words |>
    arrange(reader, story, sentence, word_position) |>
    mutate(after_mistake = lag(cumsum(correct == 0), default = 0) > 0,
           .by = c(reader, story, sentence)) |>
    filter(word_position > 1) |>
    left_join(predictors, by = c("story", "sentence", "word_position"))
}

# ---- Per-reader estimates ----
surprisal_slope <- function(d) {
  coef(lm(rt ~ surprisal + length + zipf_frequency, data = d))[["surprisal"]]
}
reader_estimates <- function(words) {
  accuracy <- words |> summarize(accuracy = mean(correct), .by = reader)
  rt_estimates <- words |>
    filter(correct == 1, !after_mistake, rt >= MIN_RT, rt <= MAX_RT, !is.na(zipf_frequency)) |>
    nest(.by = reader) |>
    transmute(reader,
              mean_rt = map_dbl(data, \(d) mean(d$rt)),
              surprisal_slope = map_dbl(data, surprisal_slope),
              rt_words = map_int(data, nrow))
  accuracy |>
    left_join(rt_estimates, by = "reader") |>
    mutate(kept = accuracy >= ACCURACY_THRESHOLD)
}

# ---- Kid SEs for the two comparison samples ----
kid_se <- function(readers, sample_name) {
  kept <- filter(readers, kept)
  tibble(sample = sample_name,
         measure = c("accuracy", "mean_rt", "surprisal_slope"),
         n = c(nrow(readers), nrow(kept), nrow(kept)),
         mean = c(mean(readers$accuracy), mean(kept$mean_rt), mean(kept$surprisal_slope)),
         sd = c(sd(readers$accuracy), sd(kept$mean_rt), sd(kept$surprisal_slope))) |>
    mutate(se = sd / sqrt(n))
}

# ---- Children: one row of estimates per reader who finished ----
# Returns list(children = reader estimates, child_twelves = sessions aged 12+,
# child_words_per_reader = median words per reader).
load_child_readers <- function() {
  sessions <- read_csv(here("data", "expt1", "sessions.csv"), show_col_types = FALSE)
  passage_words <- read_csv(here("data", "expt1", "maze.csv"), show_col_types = FALSE) |>
    filter(!is_practice)
  exclusion_flags <- compute_exclusion_flags(sessions, compute_session_accuracy(passage_words))
  # Readers for the accuracy estimate: everyone except non-finishers and repeats.
  child_finishers <- exclusion_flags |>
    filter(!did_not_finish, !repeat_of_finished, !repeat_of_unfinished) |>
    pull(session)
  child_kept <- select_analysis_sessions(exclusion_flags)
  child_twelves <- sessions |> filter(age_months >= TWELVE_YEARS_IN_MONTHS) |> pull(session)

  child_words <- passage_words |>
    filter(session %in% child_finishers) |>
    transmute(reader = session, story = topic, sentence, word_position, correct, rt) |>
    prepare_words(read_predictors("word_predictors.csv"))
  stopifnot(!anyNA(child_words$surprisal))
  children <- reader_estimates(child_words)
  stopifnot(setequal(children$reader[children$kept], child_kept),
            !anyNA(select(filter(children, kept), mean_rt, surprisal_slope)))
  list(children = children, child_twelves = child_twelves,
       child_words_per_reader = child_words |> count(reader) |> pull(n) |> median())
}
