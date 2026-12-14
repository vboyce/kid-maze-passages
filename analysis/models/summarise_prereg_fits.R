# Summarises each saved fit in analysis/models/model_results/full/ (made by
# analysis/models/fit_prereg_models.R) into analysis/models/model_results/full_summaries/<name>.rds,
# so analysis/reports/prereg_models.Rmd can render without loading the fits. Each fit
# takes about 50 s to summarise and about 1 GB of memory. With `d`, does the
# same for the goal D fits in analysis/models/model_results/goal_d/, into
# analysis/models/model_results/goal_d_summaries/, for analysis/reports/prereg_goal_d.Rmd.
#
#   Rscript analysis/models/summarise_prereg_fits.R      # goal B and C (25 fits)
#   Rscript analysis/models/summarise_prereg_fits.R d    # goal D (34 fits)
#   Rscript analysis/models/summarise_prereg_fits.R x    # exploratory predictor-source fits (19)
#   Rscript analysis/models/summarise_prereg_fits.R adults     # the adult control's goal B and C (25 fits)
#   Rscript analysis/models/summarise_prereg_fits.R x adults   # the adult control's predictor-source fits (19)
#
# The adult control's fits (fit_prereg_models.R ... adults) are in
# analysis/models/model_results/adults/<set>/ and their summaries go to
# analysis/models/model_results/adults/<set>_summaries/. Their data is
# analysis/models/data_for_models/adult_<file>.csv, with predictors z-scored with the children's
# means and SDs, so their provenance also has the md5 of the children's file
# (reference_data_md5). Their word bins are made from the adults' own words.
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
# A predictor-source summary (`x`: x_full_predictors_linear_lognormal, the
# x_lm_* and the x_lm_full_pythia_* models in analysis/models/model_results/exploratory/,
# into analysis/models/model_results/exploratory_summaries/) has diagnostics, formula, priors,
# population, variance, loo and provenance. Its data_md5 is that of the fit's
# own data file: analysis/models/data_for_models/lm_model_data_<set>.csv for an x_lm_ model, and
# lm_model_data_pythia_<size>.csv for an x_lm_full_pythia_ model, whose
# previous-word length comes from model_data.csv (model_data_md5).
# A goal D summary has only diagnostics, formula, priors, population, variance,
# loo (NULL for the age-interaction models) and provenance. The two
# age-interaction models' summaries also have `draws` of their b_ and sigma
# parameters, for the age predictions in analysis/reports/prereg_goal_d.Rmd.

library(dplyr)
library(tidyr)
library(readr)
library(purrr)
library(stringr)
library(here)
library(brms)
library(posterior)

source(here("analysis", "models", "prereg_bins.R"))

READER_GROUPS <- c("children", "adults")
# Each reader group's data files are analysis/models/data_for_models/<prefix><file>.csv, and its
# fits are in analysis/models/model_results/<models subfolder>/ (fit_prereg_models.R).
DATA_PREFIX <- c(children = "", adults = "adult_")
MODELS_DIR <- c(children = here("analysis", "models", "model_results"), adults = here("analysis", "models", "model_results", "adults"))
data_file <- function(file, reader_group) here("analysis", "models", "data_for_models", str_c(DATA_PREFIX[[reader_group]], file))
GOAL_D_FIT_DIR <- here("analysis", "models", "model_results", "goal_d")
GOAL_D_SUMMARY_DIR <- here("analysis", "models", "model_results", "goal_d_summaries")
# Goal B, the 16 pre-registered goal C models, and the 8 exploratory
# linear-lognormal goal C models (fit_prereg_models.R).
N_GOAL_BC_FITS <- 25
# Goal D: 16 goal C models x 2 age halves, plus the age-interaction model and
# its exploratory linear-lognormal version.
N_GOAL_D_FITS <- 34
GOAL_D_AGE_NAMES <- c("d_age_interaction", "d_age_interaction_linear_lognormal")
# The predictor-source models of fit_prereg_models.R (LM_PREDICTOR_SETS and
# PYTHIA_SIZES there): one-spillover and full-predictor versions, plus the
# full-predictors model they are compared with.
PYTHIA_SIZES <- c("14m", "31m", "70m", "160m", "410m", "1b", "1.4b", "2.8b")
LM_PREDICTOR_SETS <- c("pile", str_c("pythia_", PYTHIA_SIZES), "gpt2_wordfreq")
X_FIT_NAMES <- c("x_full_predictors_linear_lognormal",
                 str_c("x_lm_", LM_PREDICTOR_SETS, "_linear_lognormal"),
                 str_c("x_lm_full_pythia_", PYTHIA_SIZES, "_linear_lognormal"))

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
# lm_model_data_<set>.csv (see read_source_data()); z_reference is the data
# its predictors were z-scored with (expected_fit_data()). Every column of the fit's data is compared: RT,
# child, story, word, story order, the z-scored predictors and centered age, so
# a fit made with old predictors, child IDs or story labels stops here too.
# Goal C, goal D half and predictor-source models must have their LOO saved.
check_fit <- function(fit, name, source_data, z_reference) {
  if (fit$fit@sim$iter != SETTINGS$expected_iter || fit$fit@sim$warmup != SETTINGS$expected_warmup) {
    stop(sprintf("%s: iter %d / warmup %d, expected %d / %d", name, fit$fit@sim$iter,
                 fit$fit@sim$warmup, SETTINGS$expected_iter, SETTINGS$expected_warmup))
  }
  expected_data <- expected_fit_data(source_data, names(fit$data), z_reference)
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
# read_model_data(), read_lm_model_data(), add_z_scores_from() and
# add_design_columns() in fit_prereg_models.R: each `<predictor>_z` z-scored
# with the mean and SD of that predictor over all the rows of z_reference
# (source_data itself for the children, before any age-half split; the
# children's data for the adults), age_c centered on the mean child age, in
# years (children only), story_order_c (-0.5 read first, 0.5 second) and
# word_id. Stops on a fit column it doesn't know how to make.
expected_fit_data <- function(source_data, fit_columns, z_reference) {
  z_columns <- str_subset(fit_columns, "_z$")
  unknown <- setdiff(fit_columns, c("rt", "child", "story", "age_c", "story_order_c", "word_id", z_columns))
  z_predictors <- str_remove(z_columns, "_z$")
  missing_predictors <- union(setdiff(z_predictors, names(source_data)), setdiff(z_predictors, names(z_reference)))
  if (length(unknown) > 0 || length(missing_predictors) > 0) {
    stop("Can't check the fit's columns: ", str_flatten_comma(c(unknown, str_c(missing_predictors, "_z"))))
  }
  expected_data <- source_data
  for (predictor in z_predictors) {
    expected_data[[str_c(predictor, "_z")]] <-
      (source_data[[predictor]] - mean(z_reference[[predictor]])) / sd(z_reference[[predictor]])
  }
  if ("age_c" %in% fit_columns) {
    mean_child_age_months <- mean(distinct(source_data, child, age_months)$age_months)
    expected_data <- mutate(expected_data, age_c = (age_months - mean_child_age_months) / 12)
  }
  expected_data |>
    mutate(story_order_c = if_else(passage == 2, 0.5, -0.5),
           word_id = str_c(story, sentence, word_position, sep = "_"))
}

# Reads analysis/models/data_for_models/<file> for one reader group. The adults' reader column is
# renamed `child`, as in fit_prereg_models.R (read_adult_data()).
read_reader_data <- function(file, reader_group) {
  reader_data <- read_csv(data_file(file, reader_group), show_col_types = FALSE)
  stopifnot(!anyNA(reader_data))
  if (reader_group == "children") return(reader_data)
  stopifnot("participant" %in% names(reader_data), !"child" %in% names(reader_data))
  rename(reader_data, child = participant)
}

# The data (not yet z-scored) that a predictor-source fit was fit to, and the
# data files it comes from. model_data is the same reader group's model data.
# The full-predictor Pythia models take the previous word's length from the
# model data, which must have the same rows (fit_prereg_models.R, add_prev_length()).
read_source_data <- function(name, reader_group, model_data) {
  if (name == "x_full_predictors_linear_lognormal") {
    return(list(data = model_data, files = c(data = data_file("model_data.csv", reader_group))))
  }
  full_pythia_size <- str_match(name, "^x_lm_full_pythia_(.+)_linear_lognormal$")[, 2]
  predictor_set <- if (is.na(full_pythia_size)) str_match(name, "^x_lm_(.+)_linear_lognormal$")[, 2] else
    str_c("pythia_", full_pythia_size)
  if (is.na(predictor_set)) stop("Not a predictor-source fit: ", name)
  lm_file <- str_c("lm_model_data_", predictor_set, ".csv")
  lm_data <- read_reader_data(lm_file, reader_group)
  stopifnot(all(lm_data$predictor_set == predictor_set),
            identical(lm_data$rt, model_data$rt), identical(lm_data$child, model_data$child),
            identical(str_c(lm_data$story, lm_data$sentence, lm_data$word_position),
                      str_c(model_data$story, model_data$sentence, model_data$word_position)))
  files <- c(data = data_file(lm_file, reader_group))
  if (!is.na(full_pythia_size)) {
    stopifnot(!"prev_length" %in% names(lm_data))
    lm_data <- mutate(lm_data, prev_length = model_data$prev_length)
    files <- c(files, model_data = data_file("model_data.csv", reader_group))
  }
  list(data = lm_data, files = files)
}

# Hashes of the files a summary depends on besides its fit. The children's
# summaries keep the fields they had before the adults were added (data_md5,
# model_data_md5), so the reports' staleness checks still apply. An adult
# summary also hashes the children's files its z-scores came from.
data_provenance <- function(files, reference_files) {
  provenance <- list(data_md5 = unname(tools::md5sum(files[["data"]])))
  if ("model_data" %in% names(files)) provenance$model_data_md5 <- unname(tools::md5sum(files[["model_data"]]))
  if (!is.null(reference_files)) provenance$reference_data_md5 <- unname(tools::md5sum(reference_files))
  provenance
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

# Summarises each predictor-source fit (X_FIT_NAMES) of one reader group into
# its exploratory_summaries/ folder. Each is checked against its own data file;
# only the basics are kept (no posterior predictions), since the report
# compares their LOO and population effects.
summarise_predictor_source_fits <- function(reader_group) {
  fit_dir <- file.path(MODELS_DIR[[reader_group]], "exploratory")
  summary_dir <- file.path(MODELS_DIR[[reader_group]], "exploratory_summaries")
  fit_files <- file.path(fit_dir, str_c(X_FIT_NAMES, ".rds"))
  missing <- X_FIT_NAMES[!file.exists(fit_files)]
  if (length(missing) > 0) stop("Missing predictor-source fits in ", fit_dir, ": ", str_flatten_comma(missing))
  model_data <- read_reader_data("model_data.csv", reader_group)
  child_model_data <- read_reader_data("model_data.csv", "children")
  dir.create(summary_dir, showWarnings = FALSE)
  for (name in X_FIT_NAMES) {
    fit_file <- file.path(fit_dir, str_c(name, ".rds"))
    summary_file <- file.path(summary_dir, str_c(name, ".rds"))
    source <- read_source_data(name, reader_group, model_data)
    reference <- if (reader_group == "children") source else read_source_data(name, "children", child_model_data)
    provenance <- c(list(fit_md5 = unname(tools::md5sum(fit_file))),
                    data_provenance(source$files, if (reader_group == "adults") reference$files),
                    list(settings = SETTINGS))
    if (file.exists(summary_file) && identical(readRDS(summary_file)$provenance, provenance)) {
      message(name, ": summary up to date, skipped")
      next
    }
    start <- Sys.time()
    fit <- readRDS(fit_file)
    check_fit(fit, name, source$data, z_reference = reference$data)
    fit_summary <- summarise_fit_basics(fit)
    fit_summary$provenance <- provenance
    saveRDS(fit_summary, summary_file)
    rm(fit)
    gc()
    message(sprintf("%s: summarised in %.1f min", name,
                    as.numeric(difftime(Sys.time(), start, units = "mins"))))
  }
}

# Goal B and C (both reader groups), or goal D (children only).
main <- function(goal_d, reader_group) {
  stopifnot(!(goal_d && reader_group == "adults"))
  model_data_file <- data_file("model_data.csv", reader_group)
  model_data <- read_reader_data("model_data.csv", reader_group)
  # The adults' predictors were z-scored with the children's.
  child_model_data_file <- data_file("model_data.csv", "children")
  child_model_data <- read_reader_data("model_data.csv", "children")
  word_bins <- make_word_bins(model_data)
  fit_dir <- if (goal_d) GOAL_D_FIT_DIR else file.path(MODELS_DIR[[reader_group]], "full")
  summary_dir <- if (goal_d) GOAL_D_SUMMARY_DIR else file.path(MODELS_DIR[[reader_group]], "full_summaries")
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
                       data_md5 = unname(tools::md5sum(model_data_file)),
                       bins_hash = rlang::hash(word_bins),
                       settings = SETTINGS)
    if (reader_group == "adults") provenance$reference_data_md5 <- unname(tools::md5sum(child_model_data_file))
    # Marks the age models' summaries made with draws, so older ones are remade.
    if (name %in% GOAL_D_AGE_NAMES) provenance$has_draws <- TRUE
    if (file.exists(summary_file) && identical(readRDS(summary_file)$provenance, provenance)) {
      message(name, ": summary up to date, skipped")
      next
    }
    start <- Sys.time()
    fit <- readRDS(fit_file)
    check_fit(fit, name, model_data,
              z_reference = if (reader_group == "children") model_data else child_model_data)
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
usage <- "Usage: Rscript analysis/models/summarise_prereg_fits.R [d | x] [adults]"
reader_group <- if (length(args) > 0 && args[length(args)] == "adults") "adults" else "children"
set_args <- if (reader_group == "adults") args[-length(args)] else args
if (!(length(set_args) == 0 || identical(set_args, "d") || identical(set_args, "x"))) stop(usage)
if (identical(set_args, "d") && reader_group == "adults") stop("Goal D is not fit to the adults. ", usage)
if (identical(set_args, "x")) {
  summarise_predictor_source_fits(reader_group)
} else {
  main(goal_d = identical(set_args, "d"), reader_group = reader_group)
}
