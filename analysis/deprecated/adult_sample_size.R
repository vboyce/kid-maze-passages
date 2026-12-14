# How many adults to recruit for the expt-1 adult control on Prolific.
#
# The adults are a comparison group for a fixed kid sample, so the precision
# of an adult-child difference is limited by the kids:
#   SE_diff = sqrt(SE_kids^2 + SE_adults^2).
# The target used here is SE_adults <= SE_kids / 2, which leaves SE_diff within
# ~12% of its floor (SE_kids).
#
# Adult variability comes from the NS-Maze adults (Boyce & Levy 2023), with
# each reader cut down to the number of words a child reads in expt 1, so that
# per-reader estimates are as noisy as they will be in the new study.
# Each estimate is computed per reader, then averaged over readers.
#   accuracy        first-selection accuracy, all readers (before exclusions)
#   mean_rt         mean RT (MIN_RT-MAX_RT ms), kept readers
#   surprisal_slope ms per bit, from a per-reader regression of RT on
#                   surprisal + length + frequency, kept readers
# Word rules follow analysis/reports/adult_child_comparison.Rmd.
#
# Run: Rscript analysis/deprecated/adult_sample_size.R   (reads analysis/models/data_for_models/ only; prints tables)

library(tidyverse)
library(here)
source(here("analysis", "data_prep", "exclusions.R"))
source(here("analysis", "deprecated", "reader_estimates.R"))

set.seed(2026)
N_RESAMPLES <- 2000
RECRUITED_N_GRID <- c(20, 30, 40, 60, 80, 100, 150)
SE_RATIO_TARGET <- 0.5

# ---- Children ----
child_readers <- load_child_readers()
children <- child_readers$children
child_twelves <- child_readers$child_twelves
CHILD_WORDS_PER_READER <- child_readers$child_words_per_reader

# ---- Adults: NS-Maze, each reader cut to the first CHILD_WORDS_PER_READER words ----
adult_words <- read_csv(here("data", "nsmaze", "maze.csv"), show_col_types = FALSE) |>
  transmute(reader = str_c("nsmaze-", subject), story = as.character(story), sentence,
            word_position = word_num + 1L, correct, rt) |>
  prepare_words(read_predictors("nsmaze_word_predictors.csv")) |>
  arrange(reader, sentence, word_position) |>
  slice_head(n = CHILD_WORDS_PER_READER, by = reader)
stopifnot(!anyNA(adult_words$surprisal),
          all(count(adult_words, reader)$n == CHILD_WORDS_PER_READER))

adults <- reader_estimates(adult_words)
# Readers near chance can have too few clean RT words for a slope; only kept
# readers' RT estimates are used, and those must all exist.
stopifnot(!anyNA(select(filter(adults, kept), mean_rt, surprisal_slope)))
cat("Readers without an RT slope (all excluded):",
    sum(is.na(adults$surprisal_slope)), "adults,", sum(is.na(children$surprisal_slope)), "kids\n")

kids <- bind_rows(kid_se(children, "all kids"),
                  kid_se(filter(children, reader %in% child_twelves), "12-year-olds"))

# ---- Adults: resample recruits, apply the accuracy exclusion, record the means ----
resample_adult_means <- function(n_recruited) {
  map(seq_len(N_RESAMPLES), \(i) {
    recruits <- slice_sample(adults, n = n_recruited, replace = TRUE)
    kept <- filter(recruits, kept)
    tibble(n_kept = nrow(kept), accuracy = mean(recruits$accuracy),
           mean_rt = mean(kept$mean_rt), surprisal_slope = mean(kept$surprisal_slope))
  }) |> list_rbind()
}
adult_resamples <- tibble(n_recruited = RECRUITED_N_GRID) |>
  mutate(draws = map(n_recruited, resample_adult_means)) |>
  unnest(draws)
adult_se <- adult_resamples |>
  pivot_longer(c(accuracy, mean_rt, surprisal_slope), names_to = "measure") |>
  summarize(median_kept = median(n_kept), se = sd(value, na.rm = TRUE),
            .by = c(n_recruited, measure))

# ---- Report ----
cat("Words per reader (kids' median, first word of each sentence excluded):",
    CHILD_WORDS_PER_READER, "\n")
cat("NS-Maze adults:", nrow(adults), "readers;", sum(adults$kept), "kept at accuracy >=",
    ACCURACY_THRESHOLD, "on the cut-down words\n\n")

cat("Per-reader estimates, kept readers (accuracy: all readers)\n")
bind_rows(
  adults |> summarize(group = "NS-Maze adults (cut down)", accuracy_mean = mean(accuracy),
                      accuracy_sd = sd(accuracy), rt_mean = mean(mean_rt[kept]),
                      rt_sd = sd(mean_rt[kept]), slope_mean = mean(surprisal_slope[kept]),
                      slope_sd = sd(surprisal_slope[kept])),
  children |> summarize(group = "kids (all kept)", accuracy_mean = mean(accuracy),
                        accuracy_sd = sd(accuracy), rt_mean = mean(mean_rt[kept]),
                        rt_sd = sd(mean_rt[kept]), slope_mean = mean(surprisal_slope[kept]),
                        slope_sd = sd(surprisal_slope[kept]))
) |> mutate(across(where(is.numeric), \(x) signif(x, 3))) |> print(width = Inf)

cat("\nKid SEs\n")
kids |> mutate(across(c(mean, sd, se), \(x) signif(x, 3))) |> print(width = Inf)

cat("\nAdult SE by number recruited (", N_RESAMPLES, " resamples), and SE_diff relative to its floor\n",
    sep = "")
adult_se |>
  left_join(kids |> select(sample, measure, kid_se = se), by = "measure",
            relationship = "many-to-many") |>
  mutate(se_ratio = se / kid_se, se_diff_vs_floor = sqrt(1 + se_ratio^2)) |>
  select(sample, measure, n_recruited, median_kept, adult_se = se, kid_se, se_ratio,
         se_diff_vs_floor) |>
  arrange(sample, measure, n_recruited) |>
  mutate(across(where(is.double), \(x) signif(x, 3))) |>
  print(n = Inf, width = Inf)

# Analytic version by number of adults *counted* (kept, or all for accuracy),
# using the NS-Maze per-reader SDs: SE_adults = sd / sqrt(n). The smallest
# detectable difference is for 80% power, two-sided alpha = .05.
DETECTABLE_DIFFERENCE_MULTIPLIER <- qnorm(0.975) + qnorm(0.8)
COUNTED_N_GRID <- c(30, 50, 75, 100, 150, 200)
adult_sd <- tibble(measure = c("accuracy", "mean_rt", "surprisal_slope"),
                   adult_sd = c(sd(adults$accuracy), sd(adults$mean_rt[adults$kept]),
                                sd(adults$surprisal_slope[adults$kept])))
analytic <- kids |>
  select(sample, measure, kid_n = n, kid_se = se) |>
  left_join(adult_sd, by = "measure")

cat("\nAdults to count for adult SE = kid SE (SE_diff = 1.41 x floor) and adult SE =",
    SE_RATIO_TARGET, "x kid SE (1.12 x floor)\n")
analytic |>
  mutate(n_for_equal_se = ceiling((adult_sd / kid_se)^2),
         n_for_target_se = ceiling((adult_sd / (SE_RATIO_TARGET * kid_se))^2)) |>
  select(sample, measure, kid_n, n_for_equal_se, n_for_target_se) |>
  print()

cat("\nSmallest detectable adult-kid difference (80% power, alpha .05) by adults counted\n")
analytic |>
  cross_join(tibble(adults_counted = COUNTED_N_GRID)) |>
  mutate(se_diff = sqrt(kid_se^2 + adult_sd^2 / adults_counted),
         detectable_difference = DETECTABLE_DIFFERENCE_MULTIPLIER * se_diff,
         floor = DETECTABLE_DIFFERENCE_MULTIPLIER * kid_se) |>
  select(sample, measure, adults_counted, detectable_difference, floor) |>
  mutate(across(c(detectable_difference, floor), \(x) signif(x, 3))) |>
  pivot_wider(names_from = adults_counted, values_from = detectable_difference,
              names_prefix = "n=") |>
  print(width = Inf)
