# Summarises each saved fit in analysis/models/full/ (made by
# analysis/fit_prereg_models.R) into analysis/models/full_summaries/<name>.rds,
# so analysis/prereg_models.Rmd can render without loading the fits. Each fit
# takes about 50 s to summarise and about 1 GB of memory. With `d`, does the
# same for the goal D fits in analysis/models/goal_d/, into
# analysis/models/goal_d_summaries/, for analysis/prereg_goal_d.Rmd.
#
#   Rscript analysis/summarise_prereg_fits.R      # goal B and C (25 fits)
#   Rscript analysis/summarise_prereg_fits.R d    # goal D (34 fits)
#   Rscript analysis/summarise_prereg_fits.R x    # exploratory predictor-source fits (12)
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
# A predictor-source summary (`x`: x_full_predictors_linear_lognormal and the
# x_lm_* models in analysis/models/exploratory/, into
# analysis/models/exploratory_summaries/) has diagnostics, formula, priors,
# population, variance, loo and provenance. Its data_md5 is that of the fit's
# own data file: data_clean/lm_model_data_<set>.csv for an x_lm_ model.
# A goal D summary has only diagnostics, formula, priors, population, variance,
# loo (NULL for the age-interaction models) and provenance. The two
# age-interaction models' summaries also have `draws` of their b_ and sigma
# parameters, for the age predictions in analysis/prereg_goal_d.Rmd.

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
# Goal B, the 16 pre-registered goal C models, and the 8 exploratory
# linear-lognormal goal C models (fit_prereg_models.R).
N_GOAL_BC_FITS <- 25
# Goal D: 16 goal C models x 2 age halves, plus the age-interaction model and
# its exploratory linear-lognormal version.
N_GOAL_D_FITS <- 34
GOAL_D_AGE_NAMES <- c("d_age_interaction", "d_age_interaction_linear_lognormal")
X_FIT_DIR <- here("analysis", "models", "exploratory")
X_SUMMARY_DIR <- here("analysis", "models", "exploratory_summaries")
# The predictor-source models of fit_prereg_models.R (LM_PREDICTOR_SETS there),
# plus the full-predictors model they are compared with.
LM_PREDICTOR_SETS <- c("pile", str_c("pythia_", c("14m", "31m", "70m", "160m", "410m", "1b", "1.4b", "2.8b")),
                       "gpt2_wordfreq")
X_FIT_NAMES <- c("x_full_predictors_linear_lognormal",
                 str_c("x_lm_", LM_PREDICTOR_SETS, "_linear_lognormal"))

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
# exactly the rows of source_data that it should have been, in order (so rows
# can be matched to words): all of them, or one age half for the goal D half
# models. source_data is model_data.csv, or for an x_lm_ model its
# lm_model_data_<set>.csv. Every column of the fit's data is compared: RT,
# child, story, word, story order, the z-scored predictors and centered age, so
# a fit made with old predictors, child IDs or story labels stops here too.
# Goal C, goal D half and predictor-source models must have their LOO saved.
check_fit <- function(fit, name, source_data) {
  if (fit$fit@sim$iter != SETTINGS$expected_iter || fit$fit@sim$warmup != SETTINGS$expected_warmup) {
    stop(sprintf("%s: iter %d / warmup %d, expected %d / %d", name, fit$fit@sim$iter,
                 fit$fit@sim$warmup, SETTINGS$expected_iter, SETTINGS$expected_warmup))
  }
  expected_data <- expected_fit_data(source_data, names(fit$data))
  age_half <- str_match(name, "^d_(younger|older)_")[, 2]
  expected_rows <- if (is.na(age_half)) expected_data else filter(expected_data, age_half == !!age_half)
  for (column in names(fit$data)) {
    fit_values <- fit$data[[column]]
    expected_values <- expected_rows[[column]]
    same <- if (is.numeric(expected_values)) {
      isTRUE(all.equal(as.numeric(fit_values), expected_values, tolerance = 1e-10))
    } else {
      identical(as.character(fit_values), as.character(expected_values))
    }
    if (!same) stop(name, ": the fit's '", column, "' is not the expected '", column,
                    "' from its data file")
  }
  if (str_detect(name, "^(c_|d_younger_|d_older_|x_lm_|x_full_predictors)") && is.null(fit$criteria$loo)) {
    stop(name, ": no saved LOO (fit$criteria$loo)")
  }
}

# source_data with the columns a fit's data can have, made as in
# read_model_data(), read_lm_model_data() and add_design_columns() in
# fit_prereg_models.R: each `<predictor>_z` z-scored over all the rows (before
# any age-half split), age_c centered on the mean child age, in years,
# story_order_c (-0.5 read first, 0.5 second) and word_id. Stops on a fit
# column it doesn't know how to make.
expected_fit_data <- function(source_data, fit_columns) {
  z_columns <- str_subset(fit_columns, "_z$")
  unknown <- setdiff(fit_columns, c("rt", "child", "story", "age_c", "story_order_c", "word_id", z_columns))
  missing_predictors <- setdiff(str_remove(z_columns, "_z$"), names(source_data))
  if (length(unknown) > 0 || length(missing_predictors) > 0) {
    stop("Can't check the fit's columns: ", str_flatten_comma(c(unknown, str_c(missing_predictors, "_z"))))
  }
  mean_child_age_months <- mean(distinct(source_data, child, age_months)$age_months)
  source_data |>
    mutate(across(all_of(str_remove(z_columns, "_z$")), \(x) as.vector(scale(x)), .names = "{.col}_z"),
           age_c = (age_months - mean_child_age_months) / 12,
           story_order_c = if_else(passage == 2, 0.5, -0.5),
           word_id = str_c(story, sentence, word_position, sep = "_"))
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

# Summarises each predictor-source fit (X_FIT_NAMES) into X_SUMMARY_DIR. Each
# is checked against its own data file; only the basics are kept (no posterior
# predictions), since the report compares their LOO and population effects.
summarise_predictor_source_fits <- function(model_data) {
  fit_files <- file.path(X_FIT_DIR, str_c(X_FIT_NAMES, ".rds"))
  missing <- X_FIT_NAMES[!file.exists(fit_files)]
  if (length(missing) > 0) stop("Missing predictor-source fits in ", X_FIT_DIR, ": ", str_flatten_comma(missing))
  dir.create(X_SUMMARY_DIR, showWarnings = FALSE)
  for (name in X_FIT_NAMES) {
    fit_file <- file.path(X_FIT_DIR, str_c(name, ".rds"))
    summary_file <- file.path(X_SUMMARY_DIR, str_c(name, ".rds"))
    predictor_set <- str_match(name, "^x_lm_(.+)_linear_lognormal$")[, 2]
    data_file <- if (is.na(predictor_set)) DATA_FILE else
      here("data_clean", str_c("lm_model_data_", predictor_set, ".csv"))
    provenance <- list(fit_md5 = unname(tools::md5sum(fit_file)),
                       data_md5 = unname(tools::md5sum(data_file)),
                       settings = SETTINGS)
    if (file.exists(summary_file) && identical(readRDS(summary_file)$provenance, provenance)) {
      message(name, ": summary up to date, skipped")
      next
    }
    start <- Sys.time()
    source_data <- if (is.na(predictor_set)) model_data else read_csv(data_file, show_col_types = FALSE)
    stopifnot(identical(source_data$rt, model_data$rt), identical(source_data$child, model_data$child))
    fit <- readRDS(fit_file)
    check_fit(fit, name, source_data)
    fit_summary <- summarise_fit_basics(fit)
    fit_summary$provenance <- provenance
    saveRDS(fit_summary, summary_file)
    rm(fit)
    gc()
    message(sprintf("%s: summarised in %.1f min", name,
                    as.numeric(difftime(Sys.time(), start, units = "mins"))))
  }
}

main <- function(goal_d) {
  model_data <- read_csv(DATA_FILE, show_col_types = FALSE)
  word_bins <- make_word_bins(model_data)
  fit_dir <- if (goal_d) GOAL_D_FIT_DIR else FIT_DIR
  summary_dir <- if (goal_d) GOAL_D_SUMMARY_DIR else SUMMARY_DIR
  n_expected <- if (goal_d) N_GOAL_D_FITS else N_GOAL_BC_FITS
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
    # Marks the age models' summaries made with draws, so older ones are remade.
    if (name %in% GOAL_D_AGE_NAMES) provenance$has_draws <- TRUE
    if (file.exists(summary_file) && identical(readRDS(summary_file)$provenance, provenance)) {
      message(name, ": summary up to date, skipped")
      next
    }
    start <- Sys.time()
    fit <- readRDS(fit_file)
    check_fit(fit, name, model_data)
    if (goal_d) {
      fit_summary <- summarise_fit_basics(fit)
      if (name %in% GOAL_D_AGE_NAMES) {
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
if (!(length(args) == 0 || identical(args, "d") || identical(args, "x"))) {
  stop("Usage: Rscript analysis/summarise_prereg_fits.R [d | x]")
}
if (identical(args, "x")) {
  summarise_predictor_source_fits(read_csv(DATA_FILE, show_col_types = FALSE))
} else {
  main(goal_d = identical(args, "d"))
}
