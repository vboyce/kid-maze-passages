# Pulls what analysis/reports/adult_child_comparison.Rmd needs out of the fits that no
# summary covers yet, so the report can render without loading them:
#   - goal B with full-predictor Pythia-1b (x_b_task_slopes_order_full_pythia_1b_linear_lognormal),
#     children and adults: every draw of the story-to-story correlations of the
#     reader effects (the between-story reliabilities) and of the by-reader SDs;
#   - the n-gram window models (x_lm_full_pile_<n>gram_linear_lognormal, n = 1-5),
#     children and adults: their saved PSIS-LOO and population effects, and
#     loo_compare() across n within each group.
# Plus diagnostics (max R-hat, min ESS, divergences) for all 12 fits.
#
# The fits are 250-350 MB on disk and several GB in memory, so this runs on
# Engaging (analysis/cluster/extract_new_fit_results.slurm). Writes
# analysis/models/model_results/new_fit_results.rds.

library(dplyr)
library(tidyr)
library(purrr)
library(stringr)
library(here)
library(brms)
# Attached explicitly for the same reason as in extract_child_effects.R: on
# Engaging, loading rstan implicitly from a saved fit fails.
library(rstan)
library(posterior)
library(loo)

GOAL_B_PYTHIA_NAME <- "x_b_task_slopes_order_full_pythia_1b_linear_lognormal"
NGRAM_NAMES <- str_c("x_lm_full_pile_", 1:5, "gram_linear_lognormal")
FIT_DIRS <- c(children = here("analysis", "models", "model_results", "exploratory"),
              adults = here("analysis", "models", "model_results", "adults", "exploratory"))
# The four reader effects that are story-specific in the goal B Pythia formula
# (fit_prereg_models.R, goal_b_pythia_formula); "" is the story intercept.
STORY_TERMS <- c(intercept = "", context_surprisal = ":context_surprisal_resid_z",
                 unigram_surprisal = ":unigram_surprisal_z", length = ":length_z")

read_fit <- function(reader_group, name) {
  path <- file.path(FIT_DIRS[[reader_group]], str_c(name, ".rds"))
  if (!file.exists(path)) stop("Missing fit: ", path)
  message("reading ", path)
  list(fit = readRDS(path), md5 = unname(tools::md5sum(path)))
}

fit_diagnostics <- function(fit) {
  summary_table <- summarise_draws(as_draws_array(fit), "rhat", "ess_bulk", "ess_tail")
  tibble(
    max_rhat = max(summary_table$rhat, na.rm = TRUE),
    max_rhat_variable = summary_table$variable[which.max(summary_table$rhat)],
    min_ess_bulk = min(summary_table$ess_bulk, na.rm = TRUE),
    min_ess_tail = min(summary_table$ess_tail, na.rm = TRUE),
    n_divergent = sum(nuts_params(fit) |> filter(Parameter == "divergent__") |> pull(Value))
  )
}

goal_b_results <- function(reader_group) {
  loaded <- read_fit(reader_group, GOAL_B_PYTHIA_NAME)
  draws <- as_draws_df(loaded$fit)
  cor_variables <- str_c("cor_child__eta_storydinosaurs", STORY_TERMS, "__eta_storywhales", STORY_TERMS)
  sd_variables <- c(str_c("sd_child__eta_storydinosaurs", STORY_TERMS),
                    str_c("sd_child__eta_storywhales", STORY_TERMS))
  missing <- setdiff(c(cor_variables, sd_variables), variables(draws))
  if (length(missing) > 0) stop(GOAL_B_PYTHIA_NAME, " (", reader_group, ") lacks ", str_flatten(missing, ", "))
  result <- list(
    diagnostics = fit_diagnostics(loaded$fit),
    story_cor_draws = subset_draws(draws, variable = cor_variables),
    story_sd_draws = subset_draws(draws, variable = sd_variables),
    n_readers = n_distinct(loaded$fit$data$child),
    n_words_per_reader_story = loaded$fit$data |> count(child, story, name = "n_words"),
    fit_md5 = loaded$md5
  )
  rm(loaded, draws)
  gc()
  result
}

ngram_results <- function(reader_group) {
  per_fit <- map(set_names(NGRAM_NAMES), \(name) {
    loaded <- read_fit(reader_group, name)
    loo_result <- loaded$fit$criteria$loo
    if (is.null(loo_result)) stop(name, " (", reader_group, ") has no saved LOO")
    result <- list(
      diagnostics = fit_diagnostics(loaded$fit),
      loo = loo_result,
      population = as_tibble(fixef(loaded$fit), rownames = "term"),
      rt = loaded$fit$data$rt,
      fit_md5 = loaded$md5
    )
    rm(loaded)
    gc()
    result
  })
  # loo_compare() is only meaningful for fits to the same observations, in order.
  walk(per_fit[-1], \(r) stopifnot(identical(r$rt, per_fit[[1]]$rt)))
  list(
    fits = map(per_fit, \(r) r[c("diagnostics", "population", "fit_md5")]),
    loo_estimates = map_dfr(per_fit, \(r) as_tibble(r$loo$estimates, rownames = "statistic"), .id = "model"),
    pareto_k_above_0.7 = map_int(per_fit, \(r) sum(pareto_k_values(r$loo) > 0.7)),
    loo_compare = loo_compare(map(per_fit, "loo"))
  )
}

results <- map(set_names(names(FIT_DIRS)), \(reader_group) list(
  goal_b_pythia = goal_b_results(reader_group),
  ngram = ngram_results(reader_group)
))
saveRDS(results, here("analysis", "models", "model_results", "new_fit_results.rds"))
message("wrote analysis/models/model_results/new_fit_results.rds")
