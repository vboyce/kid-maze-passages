# Children's A-maze RTs: the linear-lognormal model with Pythia-1b predictors
# and the previous word's predictors (spillover).
#
#   Rscript analysis/models/fit_pythia_1b_children.R
#
# Fits 4 chains x 4 threads (16 cores), adds PSIS-LOO, saves the fit to the
# file named below, and prints its summary.

library(dplyr)
library(readr)
library(stringr)
library(here)
library(brms)

FIT_FILE <- here("analysis", "models", "model_results", "pythia_1b_children")  # brms adds .rds

# ---- Data ------------------------------------------------------------------
# Pythia-1b predictors (analysis/models/make_lm_model_data.R), plus the previous
# word's length, which only model_data.csv has. The two files have the same
# rows in the same order; checked before the column is copied over.
lm_data <- read_csv(here("analysis", "models", "data_for_models", "lm_model_data_pythia_1b.csv"), show_col_types = FALSE)
model_data <- read_csv(here("analysis", "models", "data_for_models", "model_data.csv"), show_col_types = FALSE)

stopifnot(!anyNA(lm_data), all(lm_data$predictor_set == "pythia_1b"))
same_rows <- nrow(lm_data) == nrow(model_data) &&
  identical(lm_data$rt, model_data$rt) &&
  identical(lm_data$child, model_data$child) &&
  identical(str_c(lm_data$story, lm_data$sentence, lm_data$word_position),
            str_c(model_data$story, model_data$sentence, model_data$word_position))
if (!same_rows) stop("lm_model_data_pythia_1b.csv and model_data.csv don't have the same rows")

PREDICTORS <- c("context_surprisal_resid",       # Pythia-1b surprisal, residualized on unigram surprisal
                "unigram_surprisal",             # Pythia-1b's own unigram surprisal
                "length",
                "prev_context_surprisal_resid",  # the same three for the previous word
                "prev_unigram_surprisal",
                "prev_length",
                "word_in_story")

data <- lm_data |>
  mutate(prev_length = model_data$prev_length) |>
  # z-scored over the children's data
  mutate(across(all_of(PREDICTORS), \(x) as.vector(scale(x)), .names = "{.col}_z")) |>
  mutate(story = factor(story, levels = c("dinosaurs", "whales")),
         # -0.5 = read first, 0.5 = read second, so main effects are at the average order
         story_order_c = if_else(passage == 2, 0.5, -0.5),
         word_id = str_c(story, sentence, word_position, sep = "_"))

# ---- Model -----------------------------------------------------------------
# Linear-lognormal: rt ~ lognormal(log(eta), sigma), with eta, the median RT in
# ms, linear in the predictors. brms's non-linear syntax is what puts the
# linear predictor inside log().
formula <- bf(
  rt ~ log(eta),
  eta ~ 1 + context_surprisal_resid_z + unigram_surprisal_z * length_z +
    prev_context_surprisal_resid_z + prev_unigram_surprisal_z * prev_length_z +
    word_in_story_z * story_order_c +
    (1 + context_surprisal_resid_z + unigram_surprisal_z * length_z +
       prev_context_surprisal_resid_z + prev_unigram_surprisal_z * prev_length_z + word_in_story_z | child) +
    (1 + story_order_c | word_id),
  nl = TRUE
)

# eta's coefficients and SDs are in ms, so their priors are in ms; sigma is on
# the log scale. In non-linear syntax the intercept is a coefficient of eta,
# not class = Intercept.
priors <- c(
  prior(normal(1000, 1000), class = b, coef = Intercept, nlpar = eta),
  prior(normal(0, 500), class = b, nlpar = eta),
  prior(normal(0, 500), class = sd, nlpar = eta),
  prior(lkj(1), class = cor),
  prior(exponential(2), class = sigma)
)

# eta must be positive for every word, since the likelihood takes log(eta).
# brms's random inits (coefficients in -2 to 2) usually aren't, so start the
# intercept at 1000 ms and every other eta coefficient at 0.
eta_columns <- colnames(make_standata(formula, data = data, family = lognormal())$X_eta)
if (eta_columns[1] != "Intercept") stop("Expected the first eta coefficient to be the intercept")
inits <- \() list(b_eta = c(1000, rep(0, length(eta_columns) - 1)))

# ---- Fit -------------------------------------------------------------------
fit <- brm(
  formula, data = data, family = lognormal(), prior = priors, init = inits,
  chains = 4, cores = 4, iter = 8000, warmup = 4000,  # iter includes warmup
  threads = threading(4), seed = 2026,
  file = FIT_FILE
)
fit <- add_criterion(fit, "loo", file = FIT_FILE)
print(summary(fit))
