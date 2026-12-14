# Writes analysis/predictors/output/pythia_unigram_surprisal.csv, the Pythia unigram surprisal
# read by analysis/models/make_lm_model_data.R: one row per (model, word), from the
# runs of analysis/predictors/pythia_unigram_surprisal.py in analysis/predictors/output/pythia_unigram/.
#
# Each model's two seeds are combined by averaging their word probabilities,
# then taking -log2. With equal n_samples per seed this is about the same as
# pooling all the samples (exactly the same if both seeds sampled the same
# number of words in total). Averaging surprisals instead would be biased
# upward (Jensen). The seed values are kept as columns, to show the noise.
#
#   Rscript analysis/predictors/combine_pythia_unigram.R

library(tidyverse)
library(here)

PYTHIA_UNIGRAM_SIZES <- c("14m", "31m", "70m", "160m", "410m", "1b", "1.4b", "2.8b")
N_SAMPLES <- 10000
MAX_TOKENS <- 256
CONTINUATIONS_PER_WORD <- "1024"
SEEDS <- c(1, 2)
N_STORY_WORDS <- 325

run_path <- function(size, seed) {
  here("analysis", "predictors", "output", "pythia_unigram",
       str_glue("{size}_n{N_SAMPLES}_L{MAX_TOKENS}_seed{seed}_k{CONTINUATIONS_PER_WORD}.csv"))
}

read_run <- function(size, seed) {
  path <- run_path(size, seed)
  if (!file.exists(path)) stop("Missing unigram run: ", path)
  run <- read_csv(path, show_col_types = FALSE, col_types = cols(continuations_per_word = "c"))
  stopifnot(nrow(run) == N_STORY_WORDS, !anyDuplicated(run$word), !anyNA(run$unigram_surprisal),
            all(run$model == size), n_distinct(run$model_revision) == 1,
            all(run$n_samples == N_SAMPLES), all(run$max_tokens == MAX_TOKENS),
            all(run$seed == seed), all(run$continuations_per_word == CONTINUATIONS_PER_WORD))
  run
}

combine_seeds <- function(size) {
  runs <- map(SEEDS, \(seed) read_run(size, seed))
  stopifnot(setequal(runs[[1]]$word, runs[[2]]$word),
            runs[[1]]$model_revision[1] == runs[[2]]$model_revision[1])
  runs |>
    bind_rows() |>
    select(model, model_revision, word, seed, unigram_surprisal) |>
    pivot_wider(names_from = seed, values_from = unigram_surprisal, names_prefix = "surprisal_seed") |>
    mutate(unigram_surprisal = -log2((2^-surprisal_seed1 + 2^-surprisal_seed2) / 2),
           n_samples_per_seed = N_SAMPLES, max_tokens = MAX_TOKENS,
           continuations_per_word = CONTINUATIONS_PER_WORD)
}

pythia_unigram <- map(PYTHIA_UNIGRAM_SIZES, combine_seeds) |> list_rbind()
stopifnot(nrow(pythia_unigram) == N_STORY_WORDS * length(PYTHIA_UNIGRAM_SIZES),
          !anyNA(pythia_unigram))

output_path <- here("analysis", "predictors", "output", "pythia_unigram_surprisal.csv")
write_csv(pythia_unigram, output_path)
message("Wrote ", nrow(pythia_unigram), " rows (", str_flatten_comma(PYTHIA_UNIGRAM_SIZES), ") to ",
        output_path)
