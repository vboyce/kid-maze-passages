# Writes analysis/models/data_for_models/lm_model_data_<set>.csv: the rows of analysis/models/data_for_models/model_data.csv
# (run analysis/models/make_model_data.R first) with one set of LM / corpus predictors,
# for the exploratory models comparing predictor sources:
#   unigram_surprisal              unigram surprisal (bits)
#   context_surprisal              higher-order surprisal (bits)
#   context_surprisal_resid        context_surprisal minus its linear prediction
#                                  from unigram_surprisal, so the two are uncorrelated
#   prev_context_surprisal_resid   the same for the previous word (spillover),
#                                  residualized on the previous word's unigram surprisal
# The residuals come from a regression over the distinct word positions in the
# rows (each story position once, however many children read it).
#
# Sets:
#   pile           Pile 5-gram (Stupid Backoff) and Pile unigram surprisal,
#                  analysis/predictors/output/pile_ngram_surprisal.csv
#   pile_<n>gram   the same with Pile n-gram surprisal (n = 2 to 5) as the
#                  higher-order surprisal, for the n-gram window comparison
#                  (agreed 2026-12-08); pile_5gram has the values of pile
#   pythia_<size>  Pythia contextual surprisal (analysis/predictors/output/pythia_surprisal.csv)
#                  and Pythia's own unigram surprisal
#                  (analysis/predictors/output/pythia_unigram_surprisal.csv)
#   gpt2_wordfreq  GPT-2 small surprisal and wordfreq's frequency as unigram
#                  surprisal (analysis/predictors/output/word_predictors.csv): the predictors of
#                  the goal C models, in this formula
#
# With "adults", writes analysis/models/data_for_models/adult_lm_model_data_<set>.csv instead: the
# rows of analysis/models/data_for_models/adult_model_data.csv (analysis/models/make_adult_model_data.R).
# The residuals still come from the children's positions (model_data.csv), so
# every word has exactly the children's predictor values.
#
#   Rscript analysis/models/make_lm_model_data.R <set> [adults]
#   Rscript analysis/models/make_lm_model_data.R pile
#   Rscript analysis/models/make_lm_model_data.R pythia_1b adults

library(tidyverse)
library(here)

PILE_CONTEXT_ORDER <- 5
WORD_KEYS <- c("story", "sentence", "word_position")

# For each reader group: its model data, the reader columns to keep, and the output file prefix.
READER_GROUPS <- list(
  children = list(model_data_file = "model_data.csv", reader_columns = c("child", "session", "age_months"),
                   output_prefix = "lm_model_data_"),
  adults = list(model_data_file = "adult_model_data.csv", reader_columns = "participant",
                output_prefix = "adult_lm_model_data_")
)

args <- commandArgs(trailingOnly = TRUE)
usage <- "Usage: Rscript analysis/models/make_lm_model_data.R <set> [adults]"
if (length(args) == 0 || length(args) > 2) stop(usage)
if (length(args) == 2 && args[2] != "adults") stop(usage)
predictor_set <- args[1]
reader_group <- READER_GROUPS[[if (length(args) == 2) "adults" else "children"]]

# The children's rows: the positions the residuals are fit over, for both groups.
model_data <- read_csv(here("analysis", "models", "data_for_models", "model_data.csv"), show_col_types = FALSE)
group_model_data <- read_csv(here("analysis", "models", "data_for_models", reader_group$model_data_file), show_col_types = FALSE)
pile <- read_csv(here("analysis", "predictors", "output", "pile_ngram_surprisal.csv"), show_col_types = FALSE) |>
  rename(story = topic)
# The word without outer punctuation, as word-predictors strips it: the Pile
# unigram of each position. Pythia's unigram surprisal is per stripped word.
bare_words <- pile |> filter(order == 1) |> select(all_of(WORD_KEYS), bare_word = ngram)

# One row per story position (all of them, including sentence-initial words,
# which are previous words for spillover), with unigram and context surprisal.
pile_ngram_order <- if (predictor_set == "pile") {
  PILE_CONTEXT_ORDER
} else if (str_detect(predictor_set, "^pile_[2-5]gram$")) {
  as.integer(str_match(predictor_set, "^pile_([2-5])gram$")[, 2])
} else {
  NA_integer_
}
position_predictors <- if (!is.na(pile_ngram_order)) {
  pile |>
    filter(order %in% c(1, pile_ngram_order)) |>
    mutate(name = if_else(order == 1, "unigram_surprisal", "context_surprisal")) |>
    select(all_of(WORD_KEYS), name, ngram_surprisal) |>
    pivot_wider(names_from = name, values_from = ngram_surprisal)
} else if (str_starts(predictor_set, "pythia_")) {
  size <- str_remove(predictor_set, "^pythia_")
  contextual <- read_csv(here("analysis", "predictors", "output", "pythia_surprisal.csv"), show_col_types = FALSE) |>
    filter(model == size) |>
    select(story = topic, sentence, word_position, context_surprisal = surprisal)
  unigram <- read_csv(here("analysis", "predictors", "output", "pythia_unigram_surprisal.csv"), show_col_types = FALSE) |>
    filter(model == size) |>
    select(bare_word = word, unigram_surprisal)
  if (nrow(contextual) == 0 || nrow(unigram) == 0) {
    stop("No Pythia-", size, " rows: contextual ", nrow(contextual), ", unigram ", nrow(unigram))
  }
  stopifnot(!anyDuplicated(unigram$bare_word))
  contextual |>
    left_join(bare_words, by = WORD_KEYS) |>
    left_join(unigram, by = "bare_word") |>
    select(-bare_word)
} else if (predictor_set == "gpt2_wordfreq") {
  # Zipf = log10(frequency per billion words), so P(word) = 10^(zipf - 9).
  read_csv(here("analysis", "predictors", "output", "word_predictors.csv"), show_col_types = FALSE) |>
    transmute(story = topic, sentence, word_position,
              unigram_surprisal = (9 - zipf_frequency) * log2(10),
              context_surprisal = surprisal)
} else {
  stop("Unknown predictor set '", predictor_set, "': expected pile, pile_<n>gram (n = 2-5), pythia_<size> or gpt2_wordfreq")
}
stopifnot(nrow(position_predictors) == nrow(bare_words),
          !anyNA(position_predictors),
          !anyDuplicated(select(position_predictors, all_of(WORD_KEYS))))

with_previous <- position_predictors |>
  arrange(story, sentence, word_position) |>
  mutate(prev_unigram_surprisal = lag(unigram_surprisal),
         prev_context_surprisal = lag(context_surprisal),
         prev_word_position = lag(word_position),
         .by = c(story, sentence))

# Only the positions the models use (no sentence-initial words), each once.
analyzed_positions <- model_data |>
  distinct(across(all_of(WORD_KEYS))) |>
  left_join(with_previous, by = WORD_KEYS)
stopifnot(!anyNA(analyzed_positions),
          all(analyzed_positions$prev_word_position == analyzed_positions$word_position - 1))
context_fit <- lm(context_surprisal ~ unigram_surprisal, data = analyzed_positions)
prev_context_fit <- lm(prev_context_surprisal ~ prev_unigram_surprisal, data = analyzed_positions)
residualized <- analyzed_positions |>
  mutate(context_surprisal_resid = resid(context_fit),
         prev_context_surprisal_resid = resid(prev_context_fit)) |>
  select(all_of(WORD_KEYS), unigram_surprisal, context_surprisal, context_surprisal_resid,
         prev_unigram_surprisal, prev_context_surprisal, prev_context_surprisal_resid)

lm_model_data <- group_model_data |>
  select(all_of(reader_group$reader_columns), story, passage, sentence, word_position, word, rt,
         length, word_in_story) |>
  left_join(residualized, by = WORD_KEYS) |>
  mutate(predictor_set = predictor_set, .before = 1)

stopifnot(
  nrow(lm_model_data) == nrow(group_model_data),
  identical(lm_model_data$rt, group_model_data$rt),
  !anyNA(lm_model_data),
  # residuals are uncorrelated with the unigram (over positions, by construction)
  abs(cor(residualized$context_surprisal_resid, residualized$unigram_surprisal)) < 1e-8,
  abs(cor(residualized$prev_context_surprisal_resid, residualized$prev_unigram_surprisal)) < 1e-8
)

output_path <- here("analysis", "models", "data_for_models", str_c(reader_group$output_prefix, predictor_set, ".csv"))
write_csv(lm_model_data, output_path)
message("Wrote ", nrow(lm_model_data), " rows to ", output_path, ". Over ", nrow(residualized),
        " analyzed positions: r(context, unigram) = ",
        round(cor(residualized$context_surprisal, residualized$unigram_surprisal), 3),
        "; context on unigram slope = ", round(coef(context_fit)[2], 3),
        ", R^2 = ", round(summary(context_fit)$r.squared, 3), ". At trial level, r(resid, unigram) = ",
        round(cor(lm_model_data$context_surprisal_resid, lm_model_data$unigram_surprisal), 3))
