# Summarises each saved fit in analysis/models/full/ (made by
# analysis/fit_prereg_models.R) into analysis/models/full_summaries/<name>.rds,
# so analysis/prereg_models.Rmd can render without loading the fits. Each fit
# takes about 50 s to summarise and about 1 GB of memory. With `d`, does the
# same for the goal D fits in analysis/models/goal_d/, into
# analysis/models/goal_d_summaries/, for analysis/prereg_goal_d.Rmd.
#
#   Rscript analysis/summarise_prereg_fits.R      # goal B and C (17 fits)
#   Rscript analysis/summarise_prereg_fits.R d    # goal D (33 fits)
#
# A summary is remade only if its fit file, the data, the word bins, or the
# settings below changed since it was made. Otherwise it is skipped.
#
# Each summary is a list with:
#   diagnostics   max R-hat, min bulk/tail ESS (over all parameters), divergences
#   formula, priors (the user-set priors)
#   population    fixef() table; variance: posterior summary of SDs and sigma
#   draws         posterior draws of every b_, sd_, cor_ and sigma parameter
#   binned        mean expected RT per word bin (prereg_bins.R): posterior mean, 95% interval
#   yrep_density  density of RT in each of N_YREP_DRAWS simulated data sets
#   prop_negative share of simulated RTs below 0 ms
#   loo           the PSIS-LOO saved in the fit (NULL for goal B)
#   provenance    hashes and settings, checked by the report and on rerun
# A goal D summary has only diagnostics, formula, priors, population, variance,
# loo (NULL for the age-interaction model) and provenance. The age-interaction
# model's summary also has `draws` of its b_ and sigma parameters, for the age
# predictions in analysis/prereg_goal_d.Rmd.

library(dplyr)
library(tidyr)
library(readr)
library(purrr)
library(stringr)
library(here)
library(brms)
library(posterior)

source(here("analysis", "prereg_bins.R"))

DATA_FILE <- here("data_clean", "model_data.csv")
FIT_DIR <- here("analysis", "models", "full")
SUMMARY_DIR <- here("analysis", "models", "full_summaries")
GOAL_D_FIT_DIR <- here("analysis", "models", "goal_d")
GOAL_D_SUMMARY_DIR <- here("analysis", "models", "goal_d_summaries")
# Goal D: 16 goal C models x 2 age halves, plus the age-interaction model.
N_GOAL_D_FITS <- 33
GOAL_D_AGE_NAME <- "d_age_interaction"

SETTINGS <- list(
  # Sampler settings every fit must have (fit_prereg_models.R; see prereg_plan.md).
  expected_iter = 8000,
  expected_warmup = 4000,
  # Posterior draws used for predictions: expected-RT draws for the binned
  # means, and simulated data sets for the RT densities.
  n_epred_draws = 200,
  n_yrep_draws = 20,
  seed = 2026,
  # Range of the RT densities (ms). The lower end is negative so the Gaussian
  # models' predicted negative RTs show.
  density_range = c(-1500, 5000),
  n_density_points = 512
)

# Stops unless the saved fit has the expected sampler settings and was fit to
# exactly the rows of model_data that it should have been, in order (so rows
# can be matched to words): all of them, or one age half for the goal D half
# models. Goal C and goal D half models must have their LOO saved.
check_fit <- function(fit, name, model_data) {
  if (fit$fit@sim$iter != SETTINGS$expected_iter || fit$fit@sim$warmup != SETTINGS$expected_warmup) {
    stop(sprintf("%s: iter %d / warmup %d, expected %d / %d", name, fit$fit@sim$iter,
                 fit$fit@sim$warmup, SETTINGS$expected_iter, SETTINGS$expected_warmup))
  }
  age_half <- str_match(name, "^d_(younger|older)_")[, 2]
  expected_rows <- if (is.na(age_half)) model_data else filter(model_data, age_half == !!age_half)
  if (!identical(as.numeric(fit$data$rt), as.numeric(expected_rows$rt))) {
    stop(name, ": the fit's RTs are not the expected RTs in data_clean/model_data.csv")
  }
  if (str_detect(name, "^(c_|d_younger_|d_older_)") && is.null(fit$criteria$loo)) {
    stop(name, ": no saved LOO (fit$criteria$loo)")
  }
}

# Mean expected RT of the words in each group, per posterior draw, summarised.
# groups: one row per word and group, with a `row` column indexing epred's columns.
summarise_binned_epred <- function(epred, groups) {
  groups |>
    summarise(draw_means = list(rowMeans(epred[, row, drop = FALSE])), .by = -row) |>
    mutate(estimate = map_dbl(draw_means, mean),
           lower = map_dbl(draw_means, \(m) quantile(m, 0.025)),
           upper = map_dbl(draw_means, \(m) quantile(m, 0.975))) |>
    select(-draw_means)
}

rt_density <- function(rt) {
  d <- density(rt, from = SETTINGS$density_range[1], to = SETTINGS$density_range[2],
               n = SETTINGS$n_density_points)
  tibble(rt = d$x, density = d$y)
}

# The parts of a summary that every fit gets.
summarise_fit_basics <- function(fit) {
  draw_diagnostics <- summarise_draws(as_draws_array(fit), "rhat", "ess_bulk", "ess_tail")
  list(
    diagnostics = tibble(
      max_rhat = max(draw_diagnostics$rhat, na.rm = TRUE),
      max_rhat_variable = draw_diagnostics$variable[which.max(draw_diagnostics$rhat)],
      min_ess_bulk = min(draw_diagnostics$ess_bulk, na.rm = TRUE),
      min_ess_tail = min(draw_diagnostics$ess_tail, na.rm = TRUE),
      n_divergent = sum(nuts_params(fit) |> filter(Parameter == "divergent__") |> pull(Value))
    ),
    formula = fit$formula,
    priors = prior_summary(fit) |> as_tibble() |> filter(prior != "", source == "user"),
    population = fixef(fit) |> as_tibble(rownames = "term"),
    variance = posterior_summary(fit, variable = c("^sd_", "^sigma$"), regex = TRUE) |>
      as_tibble(rownames = "term"),
    loo = fit$criteria$loo
  )
}

summarise_fit <- function(fit, bin_groups) {
  set.seed(SETTINGS$seed)
  epred <- posterior_epred(fit, ndraws = SETTINGS$n_epred_draws)
  yrep <- posterior_predict(fit, ndraws = SETTINGS$n_yrep_draws)
  c(summarise_fit_basics(fit), list(
    draws = as_draws_df(fit, variable = c("^b_", "^sd_", "^cor_", "^sigma$"), regex = TRUE),
    binned = summarise_binned_epred(epred, bin_groups),
    yrep_density = map_dfr(seq_len(nrow(yrep)), \(i) rt_density(yrep[i, ]) |> mutate(draw = i)),
    prop_negative = mean(yrep < 0)
  ))
}

main <- function(goal_d) {
  model_data <- read_csv(DATA_FILE, show_col_types = FALSE)
  word_bins <- make_word_bins(model_data)
  fit_dir <- if (goal_d) GOAL_D_FIT_DIR else FIT_DIR
  summary_dir <- if (goal_d) GOAL_D_SUMMARY_DIR else SUMMARY_DIR
  n_expected <- if (goal_d) N_GOAL_D_FITS else 17
  fit_files <- list.files(fit_dir, pattern = "\\.rds$", full.names = TRUE)
  if (length(fit_files) != n_expected) {
    stop("Expected ", n_expected, " fits in ", fit_dir, ", found ", length(fit_files))
  }
  dir.create(summary_dir, showWarnings = FALSE)

  for (fit_file in fit_files) {
    name <- str_remove(basename(fit_file), "\\.rds$")
    summary_file <- file.path(summary_dir, basename(fit_file))
    provenance <- list(fit_md5 = unname(tools::md5sum(fit_file)),
                       # The file's md5, not a hash of the data frame: read_csv's
                       # `problems` attribute differs between R sessions.
                       data_md5 = unname(tools::md5sum(DATA_FILE)),
                       bins_hash = rlang::hash(word_bins),
                       settings = SETTINGS)
    # Marks the age model's summaries made with draws, so older ones are remade.
    if (name == GOAL_D_AGE_NAME) provenance$has_draws <- TRUE
    if (file.exists(summary_file) && identical(readRDS(summary_file)$provenance, provenance)) {
      message(name, ": summary up to date, skipped")
      next
    }
    start <- Sys.time()
    fit <- readRDS(fit_file)
    check_fit(fit, name, model_data)
    if (goal_d) {
      fit_summary <- summarise_fit_basics(fit)
      if (name == GOAL_D_AGE_NAME) {
        fit_summary$draws <- as_draws_df(fit, variable = c("^b_", "^sigma$"), regex = TRUE)
      }
    } else {
      # Goal B's two stories get separate bins; goal C pools them.
      bin_columns <- if (name == "b_two_task") c("row", "role", "bin", "story") else c("row", "role", "bin")
      fit_summary <- summarise_fit(fit, select(word_bins, all_of(bin_columns)))
    }
    fit_summary$provenance <- provenance
    saveRDS(fit_summary, summary_file)
    rm(fit)
    gc()
    message(sprintf("%s: summarised in %.1f min", name,
                    as.numeric(difftime(Sys.time(), start, units = "mins"))))
  }
}

args <- commandArgs(trailingOnly = TRUE)
if (!(length(args) == 0 || identical(args, "d"))) stop("Usage: Rscript analysis/summarise_prereg_fits.R [d]")
main(goal_d = identical(args, "d"))
