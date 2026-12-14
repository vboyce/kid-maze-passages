# Precision check for the expt-1 adult control on Prolific: with the adults
# collected so far, how precise are the adult estimates, and how many more kept
# adults would reach the targets in analysis/deprecated/adult_sample_size.R?
#
# It uses the adults' own between-reader SDs on these materials in place of
# the NS-Maze ones. The decision to recruit more is made on precision only, so
# this prints SDs and SEs, never the adult means or adult-kid differences.
#
#   Rscript analysis/deprecated/adult_precision.R [adult data folder]
#
# The folder holds import_adult.R's adult_maze.csv and adult_participants.csv;
# default analysis/models/data_for_models/. Kid data and word predictors come from analysis/models/data_for_models/.

library(tidyverse)
library(here)
source(here("analysis", "data_prep", "exclusions.R"))
source(here("analysis", "deprecated", "reader_estimates.R"))

set.seed(2026)
N_BOOTSTRAP <- 2000
SE_RATIO_TARGET <- 0.5
DETECTABLE_DIFFERENCE_MULTIPLIER <- qnorm(0.975) + qnorm(0.8)  # 80% power, two-sided alpha .05

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1) stop("Usage: Rscript analysis/deprecated/adult_precision.R [adult data folder]")
adult_dir <- if (length(args) == 1) args[1] else here("data", "expt1_adult")

# ---- Kids ----
child_readers <- load_child_readers()
kids <- bind_rows(kid_se(child_readers$children, "all kids"),
                  kid_se(filter(child_readers$children, reader %in% child_readers$child_twelves),
                         "12-year-olds"))

# ---- Adults: one run each, read all the passages ----
adult_participants <- read_csv(file.path(adult_dir, "participants.csv"), show_col_types = FALSE)
adult_finishers <- adult_participants |> filter(n_runs == 1, finished_passages) |> pull(participant)
adult_words <- read_csv(file.path(adult_dir, "maze.csv"), show_col_types = FALSE) |>
  filter(!is_practice, participant %in% adult_finishers) |>
  transmute(reader = participant, story, sentence, word_position, correct, rt) |>
  prepare_words(read_predictors("word_predictors.csv"))
stopifnot(!anyNA(adult_words$surprisal))
adults <- reader_estimates(adult_words)
# Same accuracy rule as the import, on the same words, so the same people are kept.
stopifnot(setequal(adults$reader[adults$kept], adult_participants$participant[adult_participants$kept]),
          !anyNA(select(filter(adults, kept), mean_rt, surprisal_slope)))
kept_adults <- filter(adults, kept)

# Per-reader SD of each measure; accuracy over all finishers, as for the kids.
measure_sd <- function(finishers) {
  kept <- filter(finishers, kept)
  tibble(measure = c("accuracy", "mean_rt", "surprisal_slope"),
         n = c(nrow(finishers), nrow(kept), nrow(kept)),
         sd = c(sd(finishers$accuracy), sd(kept$mean_rt), sd(kept$surprisal_slope)))
}
adult_sd <- measure_sd(adults)
# 90% bootstrap interval for each SD: with ~50 adults the SD itself is uncertain,
# and the number of adults needed scales with its square.
adult_sd_interval <- map(seq_len(N_BOOTSTRAP), \(i) measure_sd(slice_sample(adults, prop = 1, replace = TRUE))) |>
  list_rbind() |>
  summarise(sd_low = quantile(sd, 0.05), sd_high = quantile(sd, 0.95), .by = measure)

precision <- kids |>
  select(sample, measure, kid_n = n, kid_se = se) |>
  left_join(adult_sd |> rename(adult_n = n, adult_sd = sd), by = "measure") |>
  left_join(adult_sd_interval, by = "measure") |>
  mutate(adult_se = adult_sd / sqrt(adult_n),
         se_ratio = adult_se / kid_se,
         se_diff_vs_floor = sqrt(1 + se_ratio^2),
         detectable_now = DETECTABLE_DIFFERENCE_MULTIPLIER * sqrt(kid_se^2 + adult_se^2),
         detectable_floor = DETECTABLE_DIFFERENCE_MULTIPLIER * kid_se,
         n_for_equal_se = ceiling((adult_sd / kid_se)^2),
         n_for_target_se = ceiling((adult_sd / (SE_RATIO_TARGET * kid_se))^2),
         n_for_target_se_low = ceiling((sd_low / (SE_RATIO_TARGET * kid_se))^2),
         n_for_target_se_high = ceiling((sd_high / (SE_RATIO_TARGET * kid_se))^2))

# ---- Report ----
cat("Adults:", nrow(adult_participants), "in the data;", length(adult_finishers),
    "finished in one run;", nrow(kept_adults), "kept at accuracy >=", ACCURACY_THRESHOLD, "\n\n")

cat("Between-reader SD, adults collected vs kids (accuracy: all finishers; RT and slope: kept)\n")
adult_sd |>
  left_join(adult_sd_interval, by = "measure") |>
  left_join(measure_sd(child_readers$children) |> select(measure, kid_sd = sd), by = "measure") |>
  mutate(across(where(is.double), \(x) signif(x, 3))) |>
  print(width = Inf)

cat("\nPrecision now, and adults (counted as above) needed for adult SE = kid SE and adult SE =",
    SE_RATIO_TARGET, "x kid SE\n(n_for_target_se_low/high use the ends of the SD's 90% bootstrap interval)\n")
precision |>
  select(sample, measure, adult_n, adult_se, kid_se, se_ratio, se_diff_vs_floor,
         detectable_now, detectable_floor, n_for_equal_se, n_for_target_se,
         n_for_target_se_low, n_for_target_se_high) |>
  mutate(across(where(is.double), \(x) signif(x, 3))) |>
  arrange(measure, sample) |>
  print(width = Inf)
