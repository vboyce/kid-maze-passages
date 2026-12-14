# Pulls each child's own coefficients out of one exploratory model
# (fit_prereg_models.R) and saves them small, so analysis/reports/child_slopes.Rmd can
# render without loading the fit. For Roger and Yi Ting's R01 question
# (2026-12-02): do children's slopes for current- and previous-word predictors
# covary in an interpretable way?
#
#   Rscript analysis/models/extract_child_effects.R <fit name> [adults]
#
# <fit name> is one of FIT_DATA_FILES below. With "adults", it reads the fit of
# the adult control instead (analysis/models/model_results/adults/exploratory/, fit by
# fit_prereg_models.R ... adults) and writes to analysis/models/model_results/adults/child_effects/;
# "child" then means one adult participant, as in the formulas. Fits are 250-350 MB on disk and
# take several GB in memory, so this runs on Engaging
# (analysis/cluster/extract_child_effects.slurm).
#
# Writes analysis/models/model_results/child_effects/<fit name>.rds, a list with:
#   child_coefficients  one row per child x term: posterior mean, SD and 95%
#                       interval of that child's coefficient (population effect +
#                       the child's deviation), in ms of median RT per SD of the
#                       predictor (the model is linear-lognormal, predictors z-scored)
#   child_draws         the same coefficients for N_SAVED_DRAWS posterior draws
#                       (long: draw, child, term, coefficient), so later analyses
#                       can carry the uncertainty along
#   child_cor_draws     every draw of the by-child correlations (cor_child__*):
#                       the model's own estimate of how the child effects covary.
#                       Correlations of the shrunken posterior means are biased
#                       toward the model's prior; these aren't.
#   child_sd_draws      every draw of the by-child SDs (sd_child__*)
#   provenance          md5 of the fit and of its data file, settings

library(dplyr)
library(tidyr)
library(readr)
library(purrr)
library(stringr)
library(here)
library(brms)
# Attach rstan explicitly. Otherwise R loads it on its own the first time
# coef() touches the saved stanfit, and on Engaging that load fails
# ("Unable to load module class_model_base"). Attached before posterior, so
# posterior's ess_bulk() etc. are the ones in use.
library(rstan)
library(posterior)

# Each fit this can extract from, and the data file it was fit to
# (fit_prereg_models.R: read_model_data() / read_lm_model_data()).
FIT_DATA_FILES <- c(
  x_full_predictors_linear_lognormal = "model_data.csv",
  x_lm_pythia_1b_linear_lognormal = "lm_model_data_pythia_1b.csv",
  # Its previous-word length comes from model_data.csv, which has the same rows
  # (fit_prereg_models.R, read_lm_full_model_data()).
  x_lm_full_pythia_1b_linear_lognormal = "lm_model_data_pythia_1b.csv"
)
# Each reader group's folder under analysis/models/model_results/ (fit_prereg_models.R,
# model_set_dir()), the prefix of its data files, and the data's reader column.
# The fits call every reader `child` (fit_prereg_models.R, read_adult_data()).
READER_GROUPS <- list(
  children = list(models_dir = here("analysis", "models", "model_results"), data_prefix = "", reader_column = "child"),
  adults = list(models_dir = here("analysis", "models", "model_results", "adults"), data_prefix = "adult_",
                reader_column = "participant")
)

SETTINGS <- list(
  n_saved_draws = 1000,
  seed = 2026,
  # Sampler settings of every full fit (fit_prereg_models.R)
  expected_iter = 8000,
  expected_warmup = 4000
)

# The fit must be the full-data fit of its data file, row for row, so the
# child IDs in its coefficients are the ones in the data file.
check_fit_matches_data <- function(fit, fit_name, data_file, fit_data, reader_column) {
  if (fit$fit@sim$iter != SETTINGS$expected_iter || fit$fit@sim$warmup != SETTINGS$expected_warmup) {
    stop(sprintf("%s: iter %d / warmup %d, expected %d / %d", fit_name, fit$fit@sim$iter,
                 fit$fit@sim$warmup, SETTINGS$expected_iter, SETTINGS$expected_warmup))
  }
  if (nrow(fit$data) != nrow(fit_data)) {
    stop(fit_name, ": ", nrow(fit$data), " rows in the fit, ", nrow(fit_data), " in ", data_file)
  }
  if (!identical(as.character(fit$data$child), as.character(fit_data[[reader_column]]))) {
    stop(fit_name, ": the fit's child column is not the ", reader_column, " column of ", data_file)
  }
  if (!isTRUE(all.equal(as.numeric(fit$data$rt), fit_data$rt, tolerance = 1e-10))) {
    stop(fit_name, ": the fit's rt column is not the one in ", data_file)
  }
}

# coef(summary = FALSE) gives draws x children x terms. Returns it long.
# Term names drop brms's "eta_" prefix of the non-linear parameter.
child_coefficient_draws <- function(fit) {
  draws_array <- coef(fit, summary = FALSE)$child
  if (length(dim(draws_array)) != 3) stop("Expected coef()$child to be draws x children x terms")
  as_tibble(as.data.frame.table(draws_array, responseName = "coefficient")) |>
    rename(draw = 1, child = 2, term = 3) |>
    mutate(draw = as.integer(draw), child = as.character(child),
           term = str_remove(as.character(term), "^eta_"))
}

main <- function(fit_name, reader_group) {
  if (!fit_name %in% names(FIT_DATA_FILES)) {
    stop("Unknown fit '", fit_name, "'. Valid: ", str_flatten_comma(names(FIT_DATA_FILES)))
  }
  group <- READER_GROUPS[[reader_group]]
  fit_file <- file.path(group$models_dir, "exploratory", str_c(fit_name, ".rds"))
  data_file_name <- str_c(group$data_prefix, FIT_DATA_FILES[[fit_name]])
  data_file <- here("analysis", "models", "data_for_models", data_file_name)
  fit_data <- read_csv(data_file, show_col_types = FALSE)
  fit <- readRDS(fit_file)
  check_fit_matches_data(fit, fit_name, data_file, fit_data, group$reader_column)

  coefficient_draws <- child_coefficient_draws(fit)
  n_children <- n_distinct(fit_data[[group$reader_column]])
  if (n_distinct(coefficient_draws$child) != n_children) {
    stop("coef() has ", n_distinct(coefficient_draws$child), " children; the data has ", n_children)
  }
  message("Children: ", n_children, "; terms: ", str_flatten_comma(unique(coefficient_draws$term)),
          "; draws: ", max(coefficient_draws$draw))

  child_coefficients <- coefficient_draws |>
    summarise(estimate = mean(coefficient), sd = sd(coefficient),
              lower = quantile(coefficient, 0.025), upper = quantile(coefficient, 0.975),
              .by = c(child, term))

  set.seed(SETTINGS$seed)
  saved_draws <- sort(sample(unique(coefficient_draws$draw), SETTINGS$n_saved_draws))

  provenance <- list(fit_md5 = unname(tools::md5sum(fit_file)),
                     data_md5 = unname(tools::md5sum(data_file)),
                     data_file = data_file_name,
                     settings = SETTINGS)
  output_dir <- file.path(group$models_dir, "child_effects")
  output_file <- file.path(output_dir, str_c(fit_name, ".rds"))
  dir.create(output_dir, showWarnings = FALSE)
  saveRDS(list(
    child_coefficients = child_coefficients,
    child_draws = coefficient_draws |> filter(draw %in% saved_draws),
    child_cor_draws = as_draws_df(fit, variable = "^cor_child__", regex = TRUE),
    child_sd_draws = as_draws_df(fit, variable = "^sd_child__", regex = TRUE),
    provenance = provenance
  ), output_file)
  message("Wrote ", output_file)
}

args <- commandArgs(trailingOnly = TRUE)
usage <- "Usage: Rscript analysis/models/extract_child_effects.R <fit name> [adults]"
if (length(args) == 0 || length(args) > 2) stop(usage)
if (length(args) == 2 && args[2] != "adults") stop(usage)
main(args[1], reader_group = if (length(args) == 2) "adults" else "children")
