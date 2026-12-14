# Pooled (hierarchical) version of the per-session guessing HMM: the model of
# analysis/deprecated/guessing_hmm.R (from v7: guessing faster than reading at every
# word; from v8, optionally a penalty holding reading accuracy above chance), fit to all sessions at once in Stan (analysis/deprecated/guessing_hmm_pooled.stan),
# with each of the 12 session parameters drawn from a normal population
# distribution. Sessions with little guessing then borrow their guessing
# parameters from the others, instead of fitting them to a few words.
#
# Unlike the per-session fits, there is no BIC choice between one and two
# states: every session has a guessing state, and how much it is used is
# the session's posterior guessing share.
#
# Word-level guessing probabilities are averaged over N_STATE_DRAWS posterior
# draws, each run through guessing_hmm.R's forward-backward.
#
# Usage: Rscript analysis/deprecated/guessing_hmm_pooled.R <variant> <min_guessing_run> <stay_prior_strength>
#          <read_accuracy_prior_strength> <sessions>
#   <sessions>: "all", or a number of randomly chosen sessions (for testing)
#   e.g. Rscript analysis/deprecated/guessing_hmm_pooled.R pooled_v9 5 20 20 all
# (on Engaging: analysis/deprecated/guessing_hmm_pooled.slurm). Writes
# analysis/models/model_results/guessing_hmm_<variant>/{fit.rds,session_fits.csv,word_states.csv,population.csv}.

library(here)
library(cmdstanr)
source(here("analysis", "deprecated", "guessing_hmm.R"))

CHAINS <- 4
ITER_WARMUP <- 1000
ITER_SAMPLING <- 1000
ADAPT_DELTA <- 0.9
N_STATE_DRAWS <- 200
TEST_SESSION_SEED <- 20261109
STAN_SEED <- 20261109

# The session parameters, in the order the Stan model indexes them (theta[1..12]),
# with the priors on their population means and SDs. The mean priors are
# centered near the per-session fits (v6): reading accuracy ~0.94, reading RT
# ~1 s, guessing ~3x faster, long reading stretches.
PARAMETER_PRIORS <- tribble(
  ~parameter,             ~mean_prior_mean, ~mean_prior_sd, ~sd_prior_sd,
  "logit_read_accuracy",   2,               1.5,            1,
  "read_difficulty",      -1,               1,              1,
  "read_log_rt",           log(1000),       0.5,            0.5,
  "read_position",         0,               0.5,            0.5,
  "read_second",           0,               0.5,            0.5,
  "read_position_second",  0,               0.5,            0.5,
  "log_read_sd",           log(0.4),        0.5,            0.5,
  "log_guess_speedup",     0,               1,              1,
  "log_guess_sd",          log(0.5),        0.5,            0.5,
  "logit_stay_reading",    4,               1.5,            1.5,
  "logit_stay_guessing",   2,               1.5,            1.5,
  "logit_start_guessing", -2,               1.5,            1.5
)
stopifnot(setequal(PARAMETER_PRIORS$parameter, c(READING_PARAMETERS, GUESSING_PARAMETERS)))

choose_sessions <- function(words, sessions_arg) {
  if (sessions_arg == "all") return(words)
  n <- suppressWarnings(as.integer(sessions_arg))
  if (is.na(n) || n < 2 || n != as.numeric(sessions_arg) || n > n_distinct(words$session)) {
    stop("<sessions> must be 'all' or a whole number from 2 to ", n_distinct(words$session), ", got '", sessions_arg, "'")
  }
  set.seed(TEST_SESSION_SEED)
  words |> filter(session %in% sample(unique(session), n))
}

stan_data <- function(words, settings, grainsize) {
  words <- words |> arrange(session, word_order)
  session_rows <- words |> mutate(row = row_number()) |>
    summarize(first_word = min(row), n_session_words = n(), .by = session)
  stopifnot(all(session_rows$n_session_words == table(words$session)[session_rows$session]))
  list(n_sessions = nrow(session_rows), n_words = nrow(words),
       first_word = session_rows$first_word, n_session_words = session_rows$n_session_words,
       correct = words$correct, log_rt = words$log_rt, position = words$position,
       read_second = words$read_second, difficulty = words$difficulty,
       min_guessing_run = settings$min_guessing_run, stay_prior_strength = settings$stay_prior_strength,
       read_accuracy_prior_strength = settings$read_accuracy_prior_strength,
       population_mean_prior_mean = PARAMETER_PRIORS$mean_prior_mean,
       population_mean_prior_sd = PARAMETER_PRIORS$mean_prior_sd,
       population_sd_prior_sd = PARAMETER_PRIORS$sd_prior_sd,
       grainsize = grainsize)
}

# One session's 12 parameters in one draw, named as guessing_hmm.R expects.
draw_theta <- function(session_draws, draw, session_index) {
  setNames(session_draws[draw, session_index, ], PARAMETER_PRIORS$parameter)
}

# Per-session summaries and per-word guessing probabilities, from
# N_STATE_DRAWS evenly spaced posterior draws.
summarize_sessions <- function(fit, words, settings) {
  # the order stan_data() gave the sessions
  session_ids <- unique(arrange(words, session, word_order)$session)
  draws <- posterior::as_draws_matrix(fit$draws("session_parameters"))
  draw_rows <- round(seq(1, nrow(draws), length.out = N_STATE_DRAWS))
  # session_draws[draw, session, parameter]; Stan names are session_parameters[parameter,session]
  session_draws <- array(NA_real_, c(length(draw_rows), length(session_ids), nrow(PARAMETER_PRIORS)))
  for (k in seq_len(nrow(PARAMETER_PRIORS))) {
    columns <- str_c("session_parameters[", k, ",", seq_along(session_ids), "]")
    session_draws[, , k] <- draws[draw_rows, columns, drop = FALSE]
  }
  stopifnot(!anyNA(session_draws))
  per_session <- parallel::mclapply(seq_along(session_ids), \(i) {
    session_words <- words |> filter(session == session_ids[i]) |> arrange(word_order)
    per_draw <- map(seq_along(draw_rows), \(d) {
      parameters <- unpack_parameters(draw_theta(session_draws, d, i), session_words)
      list(p_guessing = guessing_states(parameters, session_words, settings$min_guessing_run)$p_guessing,
           guess_rt = exp(parameters$guess_log_rt), guess_log_rt_sd = parameters$guess_sd,
           read_rt_fastest = exp(parameters$fastest_read_log_rt),
           read_accuracy_average_word = reading_accuracy(parameters, difficulty = 0))
    })
    p_guessing <- rowMeans(sapply(per_draw, `[[`, "p_guessing"))
    share_draws <- map_dbl(per_draw, \(x) mean(x$p_guessing))
    list(session_fit = tibble(
           session = session_ids[i], status = session_words$status[1], n_words = nrow(session_words),
           accuracy = mean(session_words$correct),
           guessing_share = mean(share_draws),
           guessing_share_lower = quantile(share_draws, 0.05), guessing_share_upper = quantile(share_draws, 0.95),
           guess_rt = median(map_dbl(per_draw, "guess_rt")),
           guess_log_rt_sd = median(map_dbl(per_draw, "guess_log_rt_sd")),
           read_rt_fastest = median(map_dbl(per_draw, "read_rt_fastest")),
           read_accuracy_average_word = median(map_dbl(per_draw, "read_accuracy_average_word"))),
         word_states = tibble(session = session_ids[i], word_order = session_words$word_order,
                              correct = session_words$correct, rt = session_words$rt, p_guessing = p_guessing))
  }, mc.cores = N_CORES, mc.preschedule = FALSE)
  failed <- map_lgl(per_session, \(x) inherits(x, "try-error"))
  if (any(failed)) stop("Summaries failed for sessions ", str_flatten_comma(session_ids[failed]))
  list(session_fits = map(per_session, "session_fit") |> list_rbind(),
       word_states = map(per_session, "word_states") |> list_rbind())
}

check_sampling <- function(fit) {
  diagnostics <- fit$diagnostic_summary(quiet = TRUE)
  population <- fit$summary(c("population_mean", "population_sd"))
  message("Divergent transitions per chain: ", str_flatten_comma(diagnostics$num_divergent),
          "; max treedepth hits: ", str_flatten_comma(diagnostics$num_max_treedepth),
          "; max R-hat (population): ", round(max(population$rhat), 3),
          "; min bulk ESS (population): ", round(min(population$ess_bulk)))
  population |>
    mutate(parameter = rep(PARAMETER_PRIORS$parameter, 2),
           level = rep(c("population_mean", "population_sd"), each = nrow(PARAMETER_PRIORS)))
}

main <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 5) {
    stop("Usage: Rscript analysis/deprecated/guessing_hmm_pooled.R <variant> <min_guessing_run> <stay_prior_strength> ",
         "<read_accuracy_prior_strength> <sessions>")
  }
  variant <- args[1]
  settings <- list(min_guessing_run = suppressWarnings(as.integer(args[2])),
                   stay_prior_strength = suppressWarnings(as.numeric(args[3])),
                   read_accuracy_prior_strength = suppressWarnings(as.numeric(args[4])))
  if (is.na(settings$min_guessing_run) || settings$min_guessing_run < 2 ||
      settings$min_guessing_run != as.numeric(args[2])) {
    # the Stan transition matrix assumes at least two guessing sub-states
    stop("min_guessing_run must be a whole number >= 2, got '", args[2], "'")
  }
  if (is.na(settings$stay_prior_strength) || settings$stay_prior_strength < 1) {
    stop("stay_prior_strength must be a number >= 1 (1 = no penalty), got '", args[3], "'")
  }
  if (is.na(settings$read_accuracy_prior_strength) || settings$read_accuracy_prior_strength < 1) {
    stop("read_accuracy_prior_strength must be a number >= 1 (1 = no penalty), got '", args[4], "'")
  }
  output_dir <- here("analysis", "models", "model_results", str_c("guessing_hmm_", variant))
  if (dir.exists(output_dir)) stop(output_dir, " already exists; pick a new variant name")

  words <- choose_sessions(read_session_words(), args[5])
  threads_per_chain <- max(1, N_CORES %/% CHAINS)
  grainsize <- max(1, n_distinct(words$session) %/% (4 * threads_per_chain))
  model <- cmdstan_model(here("analysis", "deprecated", "guessing_hmm_pooled.stan"), cpp_options = list(stan_threads = TRUE))
  fit <- model$sample(data = stan_data(words, settings, grainsize), chains = CHAINS,
                      parallel_chains = CHAINS, threads_per_chain = threads_per_chain,
                      iter_warmup = ITER_WARMUP, iter_sampling = ITER_SAMPLING,
                      adapt_delta = ADAPT_DELTA, seed = STAN_SEED, refresh = 100)
  population <- check_sampling(fit)
  summaries <- summarize_sessions(fit, words, settings)
  stopifnot(nrow(summaries$session_fits) == n_distinct(words$session),
            nrow(summaries$word_states) == nrow(words),
            !anyNA(summaries$session_fits), !anyNA(summaries$word_states$p_guessing))

  dir.create(output_dir, recursive = TRUE)
  fit$save_object(file.path(output_dir, "fit.rds"))
  write_csv(population, file.path(output_dir, "population.csv"))
  write_csv(summaries$session_fits |> mutate(min_guessing_run = settings$min_guessing_run,
                                             stay_prior_strength = settings$stay_prior_strength,
                                             read_accuracy_prior_strength = settings$read_accuracy_prior_strength),
            file.path(output_dir, "session_fits.csv"))
  write_csv(summaries$word_states, file.path(output_dir, "word_states.csv"))
  message("Fit ", nrow(summaries$session_fits), " sessions; wrote ", output_dir)
}

if (sys.nframe() == 0) main()
