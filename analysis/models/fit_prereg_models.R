# Fits the pre-registered brms models described in analysis/docs/prereg_plan.md and
# saves each fit to analysis/models/model_results/<set>/<name>.rds.
#
#   Rscript analysis/models/fit_prereg_models.R test          # goal B + two goal C models on
#                                                      # TEST_N_CHILDREN children, with
#                                                      # timing and LOO memory checks
#   Rscript analysis/models/fit_prereg_models.R list          # print the names of the goal B and C models
#   Rscript analysis/models/fit_prereg_models.R list-d        # print the names of the goal D models
#   Rscript analysis/models/fit_prereg_models.R list-x        # print the names of the exploratory models
#                                                      # (x_lm_* models need
#                                                      # analysis/models/data_for_models/lm_model_data_<set>.csv)
#   Rscript analysis/models/fit_prereg_models.R model <name>  # fit one full model (one cluster job)
#   Rscript analysis/models/fit_prereg_models.R list-adults   # print the names of the models fit to the adults
#   Rscript analysis/models/fit_prereg_models.R model <name> adults
#                                                      # fit one model to the adult control
#
# Adults (agreed 2026-12-05): the adult control (analysis/models/data_for_models/adult_model_data.csv,
# analysis/models/make_adult_model_data.R) gets the children's goal B, goal C and
# exploratory models, with the same formulas and priors; not goal D, which is
# about age. Their predictors are z-scored with the children's means and SDs, so
# a coefficient is per the same change in the predictor in both groups. Their
# fits go to analysis/models/model_results/adults/<set>/.
#
# The full models are fit on Engaging, one job per model; see analysis/cluster/.
# Each goal C fit has its PSIS-LOO stored in the saved .rds (fit$criteria$loo),
# for loo_compare() across the 24 models: the 16 pre-registered ones, plus 8
# exploratory ones with RT scale "linear_lognormal" (see goal_c_specs). Goal D
# refits the 16 pre-registered goal C models within each age half (also with
# LOO), and fits the best goal C model with a continuous age interaction, plus
# an exploratory linear-lognormal version of it; its fits go to
# analysis/models/model_results/goal_d/.
#
# Reads analysis/models/data_for_models/model_data.csv (written by analysis/models/make_model_data.R); for
# the adults, also analysis/models/data_for_models/adult_model_data.csv (analysis/models/make_adult_model_data.R).
# brms refits a saved model only if its data, formula, or priors changed
# (file_refit = "on_change"), so rerunning is cheap. It does not refit when only
# ITER/WARMUP change; fit_model() stops in that case.

# Individual tidyverse packages, not the meta-package, which doesn't install on
# Engaging (see the r-hpc-env skill).
library(dplyr)
library(tidyr)
library(readr)
library(purrr)
library(stringr)
library(here)
library(brms)

options(brms.backend = "cmdstanr")

TEST_N_CHILDREN <- 20
TEST_SEED <- 2026
CHAINS <- 4
# Haller et al. (2026) used 2000 iterations including 1000 warmup. On the full
# data that left max R-hat 1.02-1.07 and bulk ESS under 120 (the intercept mixes
# slowly against the 167 child intercepts), so we run 4x as long (prereg_plan.md).
ITER <- 8000  # including WARMUP
WARMUP <- 4000
THREADS_PER_CHAIN <- 4  # 4 chains x 4 threads = 16 cores

PREDICTOR_COLUMNS <- c("surprisal", "probability", "zipf_frequency", "frequency_per_billion",
                       "length", "log_length", "word_in_story", "prev_surprisal",
                       "prev_zipf_frequency", "prev_length")

# Priors (prereg_plan.md, F4). Lognormal: Haller et al. (2026) Table 5, except
# that the intercept is centered on log(1100 ms) instead of log(400 ms).
# Gaussian: Boyce & Levy (2023) NS-Maze, plus a prior on sigma.
LOGNORMAL_PRIORS <- c(
  prior(normal(7, 1), class = Intercept),
  prior(normal(0, 1), class = b),
  prior(exponential(2), class = sd),
  prior(lkj(2), class = cor),
  prior(exponential(2), class = sigma)
)
GAUSSIAN_PRIORS <- c(
  prior(normal(1000, 1000), class = Intercept),
  prior(normal(0, 500), class = b),
  prior(normal(0, 500), class = sd),
  prior(lkj(1), class = cor),
  set_prior(str_c("exponential(", 1 / 600, ")"), class = "sigma")
)
# Linear-lognormal (exploratory, not pre-registered): the linear predictor is
# the median RT in ms, so it gets the Gaussian priors; sigma is on the log
# scale, so it gets the lognormal prior. In brms's non-linear syntax the
# intercept is a coefficient of the non-linear parameter `eta`.
LINEAR_LOGNORMAL_PRIORS <- c(
  prior(normal(1000, 1000), class = b, coef = Intercept, nlpar = eta),
  prior(normal(0, 500), class = b, nlpar = eta),
  prior(normal(0, 500), class = sd, nlpar = eta),
  prior(lkj(1), class = cor),
  prior(exponential(2), class = sigma)
)

READER_GROUPS <- c("children", "adults")

check_reader_group <- function(reader_group) {
  if (length(reader_group) != 1 || !reader_group %in% READER_GROUPS) {
    stop("Unknown reader group '", reader_group, "'; expected one of ", str_flatten_comma(READER_GROUPS))
  }
}

# The children's fits go to analysis/models/model_results/<set>/, as before the adults were added.
model_set_dir <- function(set, reader_group) {
  check_reader_group(reader_group)
  if (reader_group == "children") set else file.path("adults", set)
}

# Adds <column>_z for each column, z-scored with the means and SDs of the
# same column in `reference` (the children's data).
add_z_scores_from <- function(data, columns, reference) {
  stopifnot(all(columns %in% names(data)), all(columns %in% names(reference)))
  for (column in columns) {
    data[[str_c(column, "_z")]] <- (data[[column]] - mean(reference[[column]])) / sd(reference[[column]])
  }
  data
}

# Reads an adult data file and names its reader column `child`. The formulas
# group by `child`; renaming that term for everyone would change the formula
# of every saved children's fit, and file_refit = "on_change" would refit them.
read_adult_data <- function(file) {
  adult_data <- read_csv(here("analysis", "models", "data_for_models", file), show_col_types = FALSE)
  stopifnot(!anyNA(adult_data), "participant" %in% names(adult_data), !"child" %in% names(adult_data))
  rename(adult_data, child = participant)
}

read_model_data <- function(reader_group) {
  check_reader_group(reader_group)
  model_data <- read_csv(here("analysis", "models", "data_for_models", "model_data.csv"), show_col_types = FALSE)
  stopifnot(!anyNA(model_data), all(PREDICTOR_COLUMNS %in% names(model_data)))
  if (reader_group == "adults") {
    return(read_adult_data("adult_model_data.csv") |>
             add_z_scores_from(PREDICTOR_COLUMNS, reference = model_data) |>
             add_design_columns())
  }
  # Age in years, centered on the mean age of the children (not of the words,
  # which would weight children who have more words), for goal D.
  mean_child_age_months <- mean(distinct(model_data, child, age_months)$age_months)
  model_data |>
    # z-score every predictor over the full data, so test fits and the goal D
    # age halves use the same scaling as the full goal C fits
    mutate(across(all_of(PREDICTOR_COLUMNS), \(x) as.vector(scale(x)), .names = "{.col}_z"),
           age_c = (age_months - mean_child_age_months) / 12) |>
    add_design_columns()
}

add_design_columns <- function(data) {
  data |>
    mutate(story = factor(story, levels = c("dinosaurs", "whales")),
           # -0.5 = read first, 0.5 = read second, so main effects are at the average order
           story_order_c = if_else(passage == 2, 0.5, -0.5),
           word_id = str_c(story, sentence, word_position, sep = "_"))
}

# Goal B: Haller et al. (2026) Eq. 5, with the two stories as the two "sessions".
# Each child gets an intercept and a slope per predictor for each story, all
# in one covariance matrix; the story-to-story correlations are the reliabilities.
goal_b_formula <- bf(
  rt ~ 1 + story + length_z + zipf_frequency_z + surprisal_z +
    (0 + story + story:length_z + story:zipf_frequency_z + story:surprisal_z | child)
)

# Goal C: one model per combination of RT scale and predictor scales (3 x 2^3).
# The "log" scale of each predictor is the one already in the data files.
# RT scales:
#   linear            Gaussian; RT in ms is linear in the predictors
#   log               lognormal; log RT is linear in the predictors
#   linear_lognormal  lognormal, but the median RT in ms is linear in the
#                     predictors: rt ~ lognormal(log(eta), sigma), with eta
#                     linear. Its mean, eta * exp(sigma^2 / 2), is linear too.
#                     Exploratory, not pre-registered: it separates the link
#                     (log vs. linear) from the noise (Gaussian vs. lognormal).
goal_c_specs <- expand_grid(
  rt_scale = c("linear", "log", "linear_lognormal"),
  predictability = c("probability", "surprisal"),
  frequency = c("frequency_per_billion", "zipf_frequency"),
  length = c("length", "log_length")
) |>
  mutate(
    name = str_c("c_rt-", rt_scale,
                 "_pred-", if_else(predictability == "surprisal", "log", "linear"),
                 "_freq-", if_else(frequency == "zipf_frequency", "log", "linear"),
                 "_len-", if_else(length == "log_length", "log", "linear"))
  )
stopifnot(nrow(goal_c_specs) == 24, !anyDuplicated(goal_c_specs$name))

goal_c_formula <- function(rt_scale, predictability, frequency, length) {
  predictors <- str_c(c(predictability, frequency, length), "_z")
  linear_predictor <- str_c("1 + ", str_flatten(predictors, " + "),
                            " + (1 + ", str_flatten(predictors, " + "), " | child)")
  if (rt_scale == "linear_lognormal") {
    bf(rt ~ log(eta), as.formula(str_c("eta ~ ", linear_predictor)), nl = TRUE)
  } else {
    bf(as.formula(str_c("rt ~ ", linear_predictor)))
  }
}

# Inits for a linear-lognormal model: the eta intercept at 1000 ms and its other
# coefficients at 0, however many the formula has.
linear_lognormal_init <- function(formula, data) {
  eta_columns <- colnames(make_standata(formula, data = data, family = lognormal())$X_eta)
  if (eta_columns[1] != "Intercept") {
    stop("Expected the first eta coefficient to be the intercept, got: ", str_flatten_comma(eta_columns))
  }
  \() list(b_eta = c(1000, rep(0, length(eta_columns) - 1)))
}

# prior: the RT scale's priors (above) unless given.
# set: the folder under analysis/models/model_results/ (model_set_dir() for the reader group).
fit_model <- function(name, formula, rt_scale, data, set, prior = NULL) {
  dir.create(here("analysis", "models", "model_results", set), recursive = TRUE, showWarnings = FALSE)
  start <- Sys.time()
  fit <- brm(
    formula, data = data,
    family = switch(rt_scale, linear = gaussian(), log = lognormal(), linear_lognormal = lognormal(),
                    stop("Unknown rt_scale '", rt_scale, "'")),
    prior = if (!is.null(prior)) prior else switch(rt_scale, linear = GAUSSIAN_PRIORS, log = LOGNORMAL_PRIORS,
                                                   linear_lognormal = LINEAR_LOGNORMAL_PRIORS),
    # Linear-lognormal: eta must be positive for every word, since the likelihood
    # takes log(eta). brms's random inits (coefficients in -2 to 2) usually
    # aren't, so start the intercept at 1000 ms and every other eta coefficient
    # at 0. The other parameters keep random inits.
    init = if (rt_scale == "linear_lognormal") linear_lognormal_init(formula, data) else NULL,
    chains = CHAINS, cores = CHAINS, iter = ITER, warmup = WARMUP,
    threads = threading(THREADS_PER_CHAIN), seed = TEST_SEED,
    file = here("analysis", "models", "model_results", set, name), file_refit = "on_change"
  )
  # file_refit = "on_change" doesn't look at iter or warmup, so a saved fit run
  # with other settings would be loaded silently. Stop instead.
  if (fit$fit@sim$iter != ITER || fit$fit@sim$warmup != WARMUP) {
    stop(sprintf("%s: saved fit has iter %d / warmup %d, but ITER is %d / WARMUP %d. Move the old .rds aside and rerun.",
                 name, fit$fit@sim$iter, fit$fit@sim$warmup, ITER, WARMUP))
  }
  minutes <- as.numeric(difftime(Sys.time(), start, units = "mins"))
  max_rhat <- max(rhat(fit), na.rm = TRUE)
  n_divergent <- sum(nuts_params(fit) |> filter(Parameter == "divergent__") |> pull(Value))
  message(sprintf("%s: %.1f min (near 0 if loaded from a saved fit), max R-hat %.3f, %d divergent transitions",
                  name, minutes, max_rhat, n_divergent))
  fit
}

GOAL_B_NAME <- "b_two_task"

run_goal_b <- function(data, set) {
  fit_model(GOAL_B_NAME, goal_b_formula, rt_scale = "log", data = data, set = set)
}

run_goal_c <- function(data, set, specs = goal_c_specs) {
  pmap(specs, \(rt_scale, predictability, frequency, length, name) {
    fit_model(name, goal_c_formula(rt_scale, predictability, frequency, length), rt_scale, data, set)
  })
}

# Adds PSIS-LOO to a fit and saves it back into the fit's .rds file. brms skips
# this if the saved fit already has its LOO.
add_loo <- function(fit) {
  start <- Sys.time()
  fit <- add_criterion(fit, "loo")
  loo_result <- fit$criteria$loo
  minutes <- as.numeric(difftime(Sys.time(), start, units = "mins"))
  message(sprintf("LOO: %.1f min (near 0 if already saved); elpd_loo %.1f (SE %.1f); %d observations with Pareto k > 0.7",
                  minutes, loo_result$estimates["elpd_loo", "Estimate"],
                  loo_result$estimates["elpd_loo", "SE"],
                  sum(loo_result$diagnostics$pareto_k > 0.7)))
  fit
}

# Goal D (prereg_plan.md, D12/F6). (1) The 16 pre-registered goal C models
# (not the exploratory linear-lognormal ones) refit within each age half (split
# at AGE_SPLIT_MONTHS in make_model_data.R), to see whether the best functional
# form differs by age. (2) The best goal C model by LOO
# (prereg_models.Rmd) with centered age (years) interacting with each predictor.
# Age varies between children only, so it gets no by-child slope.
AGE_HALVES <- c("younger", "older")
goal_d_half_specs <- goal_c_specs |>
  filter(rt_scale %in% c("linear", "log")) |>
  rename(c_name = name) |>
  cross_join(tibble(age_half = AGE_HALVES)) |>
  mutate(name = str_c("d_", age_half, "_", c_name))

GOAL_D_AGE_NAME <- "d_age_interaction"
BEST_GOAL_C_NAME <- "c_rt-log_pred-log_freq-log_len-linear"
goal_d_age_formula <- bf(
  rt ~ 1 + (surprisal_z + zipf_frequency_z + length_z) * age_c +
    (1 + surprisal_z + zipf_frequency_z + length_z | child)
)
# The age model must be the best goal C model plus age: same predictors and RT scale.
stopifnot(
  identical(goal_c_specs |> filter(name == BEST_GOAL_C_NAME) |>
              select(rt_scale, predictability, frequency, length) |> as.list(),
            list(rt_scale = "log", predictability = "surprisal", frequency = "zipf_frequency",
                 length = "length"))
)
# Exploratory, not pre-registered (Kuan-Jung's suggestion, Lo & Andrews 2015):
# the same age model with RT scale "linear_lognormal", so the age x predictor
# interactions are in ms of median RT rather than in log RT.
GOAL_D_AGE_LINEAR_LOGNORMAL_NAME <- "d_age_interaction_linear_lognormal"
goal_d_age_linear_lognormal_formula <- bf(
  rt ~ log(eta),
  eta ~ 1 + (surprisal_z + zipf_frequency_z + length_z) * age_c +
    (1 + surprisal_z + zipf_frequency_z + length_z | child),
  nl = TRUE
)

# Exploratory, not pre-registered (2026-11-04): the best goal C model by LOO
# (linear-lognormal RT; log predictability, log frequency, linear length) with
# everything from the exploratory by-word checks added at once: linear
# probability on top of surprisal, frequency x length, one-word spillover (the
# previous word's surprisal and frequency x length, as in the by-word GAM), and
# word position in the story x story order (children speed up over the task).
# Maximal random effects: by child, every term that varies within a child
# (story order doesn't: each child read the stories in one order); by word, an
# intercept and story order (each word was read first by some children and
# second by others). Saved to analysis/models/model_results/exploratory/, with LOO, so it
# can be compared with the goal C models (same rows).
FULL_PREDICTORS_NAME <- "x_full_predictors_linear_lognormal"
FULL_PREDICTORS_BASE_NAME <- "c_rt-linear_lognormal_pred-log_freq-log_len-linear"
full_predictors_formula <- bf(
  rt ~ log(eta),
  eta ~ 1 + surprisal_z + probability_z + zipf_frequency_z * length_z +
    prev_surprisal_z + prev_zipf_frequency_z * prev_length_z + word_in_story_z * story_order_c +
    (1 + surprisal_z + probability_z + zipf_frequency_z * length_z +
       prev_surprisal_z + prev_zipf_frequency_z * prev_length_z + word_in_story_z | child) +
    (1 + story_order_c | word_id),
  nl = TRUE
)
# The base must be the linear-lognormal version of those predictor scales.
stopifnot(
  identical(goal_c_specs |> filter(name == FULL_PREDICTORS_BASE_NAME) |>
              select(rt_scale, predictability, frequency, length) |> as.list(),
            list(rt_scale = "linear_lognormal", predictability = "surprisal",
                 frequency = "zipf_frequency", length = "length"))
)

# Exploratory: predictor sources. The full-predictors model with probability
# dropped, unigram surprisal in place of frequency, the higher-order surprisal
# residualized on unigram surprisal (so they're uncorrelated), and one
# spillover term (the previous word's residualized higher-order surprisal).
# One model per predictor set of analysis/models/make_lm_model_data.R: Pythia
# contextual + unigram surprisal (all 8 sizes), Pile 5-gram + unigram surprisal,
# or GPT-2 surprisal + wordfreq frequency (the goal C predictors). Same rows as
# model_data.csv, so LOO is comparable with the models above.
PYTHIA_SIZES <- c("14m", "31m", "70m", "160m", "410m", "1b", "1.4b", "2.8b")
LM_PREDICTOR_SETS <- c("pile", str_c("pythia_", PYTHIA_SIZES), "gpt2_wordfreq")
LM_PREDICTOR_COLUMNS <- c("context_surprisal_resid", "unigram_surprisal", "length",
                          "prev_context_surprisal_resid", "word_in_story")
lm_model_name <- function(predictor_set) str_c("x_lm_", predictor_set, "_linear_lognormal")
lm_model_names <- lm_model_name(LM_PREDICTOR_SETS)
lm_predictors_formula <- bf(
  rt ~ log(eta),
  eta ~ 1 + context_surprisal_resid_z + unigram_surprisal_z * length_z +
    prev_context_surprisal_resid_z + word_in_story_z * story_order_c +
    (1 + context_surprisal_resid_z + unigram_surprisal_z * length_z +
       prev_context_surprisal_resid_z + word_in_story_z | child) +
    (1 + story_order_c | word_id),
  nl = TRUE
)

# Exploratory (agreed 2026-11-30): the Pythia predictor-source models with the
# full set of spillover terms. lm_predictors_formula has only the previous
# word's residualized higher-order surprisal; this adds the previous word's
# unigram surprisal, length, and their interaction, as the full-predictors
# model has for frequency and length. One model per Pythia size, so the sizes
# can be compared again with LOO.
lm_full_model_name <- function(pythia_size) str_c("x_lm_full_pythia_", pythia_size, "_linear_lognormal")
lm_full_model_names <- lm_full_model_name(PYTHIA_SIZES)
LM_FULL_PREDICTOR_COLUMNS <- c(LM_PREDICTOR_COLUMNS, "prev_unigram_surprisal", "prev_length")
lm_full_predictors_formula <- bf(
  rt ~ log(eta),
  eta ~ 1 + context_surprisal_resid_z + unigram_surprisal_z * length_z +
    prev_context_surprisal_resid_z + prev_unigram_surprisal_z * prev_length_z +
    word_in_story_z * story_order_c +
    (1 + context_surprisal_resid_z + unigram_surprisal_z * length_z +
       prev_context_surprisal_resid_z + prev_unigram_surprisal_z * prev_length_z + word_in_story_z | child) +
    (1 + story_order_c | word_id),
  nl = TRUE
)

read_lm_model_data <- function(predictor_set, reader_group) {
  check_reader_group(reader_group)
  lm_model_data <- read_csv(here("analysis", "models", "data_for_models", str_c("lm_model_data_", predictor_set, ".csv")),
                            show_col_types = FALSE)
  stopifnot(!anyNA(lm_model_data), all(lm_model_data$predictor_set == predictor_set),
            all(LM_PREDICTOR_COLUMNS %in% names(lm_model_data)))
  if (reader_group == "adults") {
    adult_lm_model_data <- read_adult_data(str_c("adult_lm_model_data_", predictor_set, ".csv"))
    stopifnot(all(adult_lm_model_data$predictor_set == predictor_set))
    return(adult_lm_model_data |>
             add_z_scores_from(LM_PREDICTOR_COLUMNS, reference = lm_model_data) |>
             add_design_columns())
  }
  lm_model_data |>
    mutate(across(all_of(LM_PREDICTOR_COLUMNS), \(x) as.vector(scale(x)), .names = "{.col}_z")) |>
    add_design_columns()
}

# Exploratory, not pre-registered (2026-11-06): goal B, linear-lognormal, with
# two problems of the pre-registered goal B model fixed (analysis/docs/TODO.md,
# goal B). The child-level part is goal B's: an intercept and three slopes per
# story, all in one covariance matrix, so the story-to-story correlations are
# still the reliabilities.
#   - Linear-lognormal (median RT in ms linear in the predictors), the RT scale
#     of the best goal C model, so the child effects are in ms.
#   - Story-specific population slopes, as in Haller et al.'s Eq. 5. Goal B
#     shares them across stories, so a story's mean slope difference goes into
#     the child effects.
#   - Story order (read first or second), within each story, on the intercept
#     and on each slope. The story read second is much faster, and which story
#     that is varies by child, which lowers the intercept reliability.
# The correlation prior is goal B's LKJ(2), not the LKJ(1) of the other
# linear-lognormal models, since it shapes the reliabilities.
GOAL_B_FIXED_NAME <- "x_b_task_slopes_order_linear_lognormal"
goal_b_fixed_formula <- bf(
  rt ~ log(eta),
  eta ~ 1 + story * story_order_c * (length_z + zipf_frequency_z + surprisal_z) +
    (0 + story + story:length_z + story:zipf_frequency_z + story:surprisal_z | child),
  nl = TRUE
)
GOAL_B_FIXED_PRIORS <- c(
  LINEAR_LOGNORMAL_PRIORS[LINEAR_LOGNORMAL_PRIORS$class != "cor", ],
  prior(lkj(2), class = cor)
)
stopifnot(sum(GOAL_B_FIXED_PRIORS$class == "cor") == 1,
          nrow(GOAL_B_FIXED_PRIORS) == nrow(LINEAR_LOGNORMAL_PRIORS))

# A full-predictors Pythia model's predictors, not yet z-scored: the predictor
# set's lm data plus the previous word's length, which only the model data
# has. The two must have the same rows in the same order (checked on rt, child
# and word), so the column can be taken over directly. `files` names the two
# files, for the error message.
add_prev_length <- function(lm_model_data, model_data, predictor_set, files) {
  stopifnot(!anyNA(lm_model_data), all(lm_model_data$predictor_set == predictor_set),
            !"prev_length" %in% names(lm_model_data))
  same_rows <- nrow(lm_model_data) == nrow(model_data) &&
    identical(lm_model_data$rt, model_data$rt) && identical(lm_model_data$child, model_data$child) &&
    identical(str_c(lm_model_data$story, lm_model_data$sentence, lm_model_data$word_position),
              str_c(model_data$story, model_data$sentence, model_data$word_position))
  if (!same_rows) stop(str_flatten(files, " and "), " don't have the same rows")
  lm_model_data |> mutate(prev_length = model_data$prev_length)
}

# Data for a full-predictors model of one predictor set (pythia_<size> or
# pile_<n>gram). model_data: read_model_data() of the same reader group.
read_lm_full_model_data <- function(predictor_set, model_data, reader_group) {
  check_reader_group(reader_group)
  lm_file <- str_c("lm_model_data_", predictor_set, ".csv")
  child_lm_full_data <- add_prev_length(read_csv(here("analysis", "models", "data_for_models", lm_file), show_col_types = FALSE),
                                        read_csv(here("analysis", "models", "data_for_models", "model_data.csv"), show_col_types = FALSE),
                                        predictor_set, files = c(lm_file, "model_data.csv"))
  if (reader_group == "adults") {
    adult_lm_file <- str_c("adult_", lm_file)
    return(add_prev_length(read_adult_data(adult_lm_file), model_data, predictor_set,
                           files = c(adult_lm_file, "adult_model_data.csv")) |>
             add_z_scores_from(LM_FULL_PREDICTOR_COLUMNS, reference = child_lm_full_data) |>
             add_design_columns())
  }
  child_lm_full_data |>
    mutate(across(all_of(LM_FULL_PREDICTOR_COLUMNS), \(x) as.vector(scale(x)), .names = "{.col}_z")) |>
    add_design_columns()
}

# Exploratory (agreed 2026-12-08): the goal B reliability model with the
# full-predictor Pythia-1b predictors (the children's best model by LOO), for
# the individual-differences question of Yi Ting's R01. As in
# goal_b_fixed_formula, the population-level part is story-specific and has
# story order within each story on every term; here that includes word
# position in the story, so story order x word position is also within story.
# By child: the intercept and the three current-word main slopes are story-
# specific, so their story-to-story correlations are the reliabilities; the
# other by-child slopes of lm_full_predictors_formula are in the same
# covariance matrix but shared across stories. The by-word effects are
# lm_full_predictors_formula's. Priors and the LKJ(2) correlation prior are
# goal_b_fixed's. No LOO: it isn't compared with other models.
GOAL_B_PYTHIA_SIZE <- "1b"
GOAL_B_PYTHIA_NAME <- str_c("x_b_task_slopes_order_full_pythia_", GOAL_B_PYTHIA_SIZE, "_linear_lognormal")
goal_b_pythia_formula <- bf(
  rt ~ log(eta),
  eta ~ 1 + story * story_order_c * (context_surprisal_resid_z + unigram_surprisal_z * length_z +
                                       prev_context_surprisal_resid_z + prev_unigram_surprisal_z * prev_length_z +
                                       word_in_story_z) +
    (0 + story + story:context_surprisal_resid_z + story:unigram_surprisal_z + story:length_z +
       unigram_surprisal_z:length_z + prev_context_surprisal_resid_z + prev_unigram_surprisal_z * prev_length_z +
       word_in_story_z | child) +
    (1 + story_order_c | word_id),
  nl = TRUE
)

# Exploratory (agreed 2026-12-08): which n-gram window fits RT, after
# Michaelov & Levy (2026), for children and adults. lm_full_predictors_formula
# with Pile n-gram surprisal (n = 2 to 5; Stupid Backoff, analysis/models/make_lm_model_data.R
# pile_<n>gram) as the higher-order surprisal, residualized on Pile unigram
# surprisal. n = 1 is the same formula without the higher-order terms (current
# and previous word), so its data can come from any pile_<n>gram set: their
# unigram surprisal is the same. Compared with LOO.
NGRAM_ORDERS <- 2:5
ngram_model_name <- function(order) str_c("x_lm_full_pile_", order, "gram_linear_lognormal")
ngram_model_names <- ngram_model_name(NGRAM_ORDERS)
NGRAM_UNIGRAM_NAME <- "x_lm_full_pile_1gram_linear_lognormal"
NGRAM_UNIGRAM_DATA_SET <- "pile_2gram"
ngram_unigram_formula <- bf(
  rt ~ log(eta),
  eta ~ 1 + unigram_surprisal_z * length_z + prev_unigram_surprisal_z * prev_length_z +
    word_in_story_z * story_order_c +
    (1 + unigram_surprisal_z * length_z + prev_unigram_surprisal_z * prev_length_z + word_in_story_z | child) +
    (1 + story_order_c | word_id),
  nl = TRUE
)

exploratory_model_names <- c(FULL_PREDICTORS_NAME, lm_model_names, lm_full_model_names, GOAL_B_FIXED_NAME,
                             GOAL_B_PYTHIA_NAME, NGRAM_UNIGRAM_NAME, ngram_model_names)

full_model_names <- c(GOAL_B_NAME, goal_c_specs$name)
goal_d_model_names <- c(goal_d_half_specs$name, GOAL_D_AGE_NAME, GOAL_D_AGE_LINEAR_LOGNORMAL_NAME)
adult_model_names <- c(full_model_names, exploratory_model_names)

# One goal D model: a goal C model on one age half (with LOO), or one of the
# age interaction models on all the data.
fit_goal_d <- function(name, data, set) {
  if (name == GOAL_D_AGE_NAME) {
    return(fit_model(name, goal_d_age_formula, rt_scale = "log", data = data, set = set))
  }
  if (name == GOAL_D_AGE_LINEAR_LOGNORMAL_NAME) {
    return(fit_model(name, goal_d_age_linear_lognormal_formula, rt_scale = "linear_lognormal",
                     data = data, set = set))
  }
  spec <- goal_d_half_specs |> filter(name == !!name)
  stopifnot(nrow(spec) == 1)
  half_data <- data |> filter(age_half == spec$age_half)
  message("Age half '", spec$age_half, "': ", nrow(half_data), " words from ",
          n_distinct(half_data$child), " children")
  fit <- fit_model(name, goal_c_formula(spec$rt_scale, spec$predictability, spec$frequency, spec$length),
                   spec$rt_scale, half_data, set = set)
  add_loo(fit)
}

fit_one_full_model <- function(name, data, reader_group) {
  check_reader_group(reader_group)
  if (reader_group == "adults" && !name %in% adult_model_names) {
    stop("'", name, "' is not fit to the adults. Valid names:\n", str_flatten(adult_model_names, "\n"))
  }
  set_dir <- \(set) model_set_dir(set, reader_group)
  if (name == GOAL_B_NAME) {
    run_goal_b(data, set = set_dir("full"))
  } else if (name %in% goal_c_specs$name) {
    fit <- run_goal_c(data, set = set_dir("full"), specs = goal_c_specs |> filter(name == !!name))[[1]]
    add_loo(fit)
  } else if (name %in% goal_d_model_names) {
    fit_goal_d(name, data, set = "goal_d")
  } else if (name == FULL_PREDICTORS_NAME) {
    fit <- fit_model(name, full_predictors_formula, rt_scale = "linear_lognormal", data = data,
                     set = set_dir("exploratory"))
    add_loo(fit)
  } else if (name %in% lm_model_names) {
    lm_data <- read_lm_model_data(LM_PREDICTOR_SETS[lm_model_names == name], reader_group)
    stopifnot(identical(lm_data$rt, data$rt), identical(lm_data$word_id, data$word_id))
    fit <- fit_model(name, lm_predictors_formula, rt_scale = "linear_lognormal", data = lm_data,
                     set = set_dir("exploratory"))
    add_loo(fit)
  } else if (name %in% lm_full_model_names) {
    lm_full_data <- read_lm_full_model_data(str_c("pythia_", PYTHIA_SIZES[lm_full_model_names == name]),
                                            data, reader_group)
    fit <- fit_model(name, lm_full_predictors_formula, rt_scale = "linear_lognormal", data = lm_full_data,
                     set = set_dir("exploratory"))
    add_loo(fit)
  } else if (name == GOAL_B_FIXED_NAME) {
    fit_model(name, goal_b_fixed_formula, rt_scale = "linear_lognormal", data = data,
              set = set_dir("exploratory"), prior = GOAL_B_FIXED_PRIORS)
  } else if (name %in% ngram_model_names) {
    lm_full_data <- read_lm_full_model_data(str_c("pile_", NGRAM_ORDERS[ngram_model_names == name], "gram"),
                                            data, reader_group)
    fit <- fit_model(name, lm_full_predictors_formula, rt_scale = "linear_lognormal", data = lm_full_data,
                     set = set_dir("exploratory"))
    add_loo(fit)
  } else if (name == NGRAM_UNIGRAM_NAME) {
    lm_full_data <- read_lm_full_model_data(NGRAM_UNIGRAM_DATA_SET, data, reader_group)
    fit <- fit_model(name, ngram_unigram_formula, rt_scale = "linear_lognormal", data = lm_full_data,
                     set = set_dir("exploratory"))
    add_loo(fit)
  } else if (name == GOAL_B_PYTHIA_NAME) {
    lm_full_data <- read_lm_full_model_data(str_c("pythia_", GOAL_B_PYTHIA_SIZE), data, reader_group)
    fit_model(name, goal_b_pythia_formula, rt_scale = "linear_lognormal", data = lm_full_data,
              set = set_dir("exploratory"), prior = GOAL_B_FIXED_PRIORS)
  } else {
    stop("Unknown model '", name, "'. Valid names:\n",
         str_flatten(c(full_model_names, goal_d_model_names, exploratory_model_names), "\n"))
  }
}

# Times PSIS-LOO on one fit and reports the size of its pointwise
# log-likelihood matrix, to decide whether full-data LOO is feasible.
check_loo <- function(fit, n_full_rows) {
  start <- Sys.time()
  loo_result <- loo(fit)
  minutes <- as.numeric(difftime(Sys.time(), start, units = "mins"))
  n_draws <- ndraws(fit)
  gb_here <- n_draws * nobs(fit) * 8 / 1e9
  gb_full <- n_draws * n_full_rows * 8 / 1e9
  message(sprintf(paste0("LOO: %.1f min; log-lik matrix %.2f GB here, about %.1f GB on the full data; ",
                         "%d observations with Pareto k > 0.7"),
                  minutes, gb_here, gb_full, sum(loo_result$diagnostics$pareto_k > 0.7)))
  loo_result
}

main <- function(which, model_name = NULL, reader_group = "children") {
  if (which == "list-adults") {
    writeLines(adult_model_names)
    return(invisible())
  }
  if (which == "list") {
    writeLines(full_model_names)
    return(invisible())
  }
  if (which == "list-d") {
    writeLines(goal_d_model_names)
    return(invisible())
  }
  if (which == "list-x") {
    writeLines(exploratory_model_names)
    return(invisible())
  }
  model_data <- read_model_data(reader_group)
  if (which == "test") {
    if (reader_group != "children") stop("The test run is for the children's data only")
    set.seed(TEST_SEED)
    test_children <- sample(unique(model_data$child), TEST_N_CHILDREN)
    test_data <- model_data |> filter(child %in% test_children)
    message("Test data: ", nrow(test_data), " words from ", n_distinct(test_data$child), " children")
    run_goal_b(test_data, set = "test")
    # one model of each RT scale, all with all predictors on the log scale
    run_goal_c(test_data, set = "test",
               specs = goal_c_specs |> filter(predictability == "surprisal",
                                              frequency == "zipf_frequency",
                                              length == "log_length"))
    check_loo(readRDS(here("analysis", "models", "model_results", "test", "c_rt-log_pred-log_freq-log_len-log.rds")),
              n_full_rows = nrow(model_data))
    # goal D: the best goal C model on the younger half, and the age model
    fit_goal_d(str_c("d_younger_", BEST_GOAL_C_NAME), test_data, set = "test")
    fit_goal_d(GOAL_D_AGE_NAME, test_data, set = "test")
  } else if (which == "model") {
    message("Full data (", reader_group, "): ", nrow(model_data), " words from ",
            n_distinct(model_data$child), " readers")
    fit_one_full_model(model_name, model_data, reader_group)
  } else {
    stop("Unknown argument '", which, "'; use test, list, list-d, list-x, list-adults, or model <name> [adults].")
  }
}

args <- commandArgs(trailingOnly = TRUE)
usage <- paste("Usage: Rscript analysis/models/fit_prereg_models.R test | list | list-d | list-x | list-adults |",
               "model <name> [adults]")
is_model_call <- length(args) >= 1 && args[1] == "model"
valid_args <- if (is_model_call) {
  length(args) == 2 || (length(args) == 3 && args[3] == "adults")
} else {
  length(args) == 1
}
if (!valid_args) stop(usage)
main(args[1], model_name = if (is_model_call) args[2] else NULL,
     reader_group = if (length(args) == 3) "adults" else "children")
