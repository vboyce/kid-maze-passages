# Exploratory, quick: does a child switch in and out of guessing?
#
# Fits a hidden Markov model with a reading state and a guessing state to each
# finished, non-repeat session, by maximum likelihood, one session at a time
# (no pooling across children):
#   reading:  correct ~ Bernoulli(p_read), with p_read held above chance and
#             depending on the word's difficulty for other children;
#             log RT ~ Normal(mean depends on word in story x story order,
#             since children speed up over the task)
#   guessing: correct ~ Bernoulli(0.5);
#             log RT ~ Normal(mean below the fastest reading mean of any of
#             the session's words, its own SD)
# Accuracy and RT are independent given the state. The state follows a Markov
# chain over the words in reading order, across both stories. Guessing lasts
# at least min_guessing_run words: it is a chain of that many sub-states with
# the same accuracy and RT, entered at the first and left only from the last.
# Without the speed constraint (version 1, output kept in
# analysis/models/model_results/guessing_hmm_v1_unconstrained/), the guessing state in most
# kept sessions was slow and short-lived: errors on hard words, not guessing.
# With it and a 5-word minimum guessing episode, but without word difficulty
# (version 2, output kept in analysis/models/model_results/guessing_hmm_v2_speed_min_run/),
# it was ~1.1 s and barely longer than the minimum in kept sessions: careless
# stretches, not mashing. Version 3 (word difficulty, no minimum) and version 4
# (also a stay penalty of 20) let the guessing state collapse onto one word
# with its RT SD going to 0, where the likelihood has no maximum (s209 failed
# to converge in v4), so the minimum is back as a setting. Through version 6,
# guessing only had to be faster than reading at the start of the first story;
# since the reading mean moves with position and story, the reading state
# could take over mashing in a later stretch (s159: reading at ~200 ms in its
# second story), so from version 7 guessing is faster than reading at every word.
#
# Longer segments can be favoured with a Beta(stay_prior_strength, 1) prior on
# both stay probabilities (penalized maximum likelihood); its density rises
# toward a stay probability of 1, and it acts like stay_prior_strength - 1
# extra observed stays. 1 means no penalty.
#
# Reading accuracy can be held away from chance the same way: the reading
# accuracy of an average word is 0.5 + 0.5 q, and a Beta(read_accuracy_prior_strength, 1)
# penalty on q pulls it toward 1, in both the one- and two-state fits. Without
# it (through v7), a child who mashes almost throughout got a near-chance
# "reading" state (7 low-accuracy sessions in v7). 1 means no penalty.
#
# Each session is also fit with the reading state alone; BIC (on the
# unpenalized log-likelihood) decides whether the session has any guessing.
#
# Words with RTs below MIN_RT (including the 0-5 ms queued keypresses) or
# above MAX_RT are dropped, as in the other RT analyses, after word_in_story is
# counted, so position is still the word's place in the story. (Through v4 they
# were censored instead, as evidence for guessing.)
#
# Usage: Rscript analysis/deprecated/guessing_hmm.R <variant> <min_guessing_run> <stay_prior_strength> <read_accuracy_prior_strength>
#   e.g. Rscript analysis/deprecated/guessing_hmm.R v5_difficulty_min_run 5 1 1
# (on Engaging: analysis/deprecated/guessing_hmm.slurm). Writes
# analysis/models/model_results/guessing_hmm_<variant>/{session_fits,word_states}.csv.

# The tidyverse packages this uses, loaded one by one: R on Engaging has them
# but not the tidyverse package itself, whose other dependencies need system libraries.
library(dplyr)
library(readr)
library(purrr)
library(stringr)
library(tibble)
library(tidyr)
library(here)
source(here("analysis", "data_prep", "exclusions.R"))

GUESS_ACCURACY <- 0.5
# word_in_story enters the reading-state RT mean in units of 100 words.
POSITION_SCALE <- 100
N_STARTS <- 10
# Starts whose log-likelihood is this close to the best count as reaching it.
SAME_OPTIMUM_TOLERANCE <- 0.1
# All the CPUs of a SLURM job (analysis/deprecated/guessing_hmm.slurm); 4 on a laptop.
N_CORES <- as.integer(Sys.getenv("SLURM_CPUS_PER_TASK", unset = "4"))

READING_PARAMETERS <- c("logit_read_accuracy", "read_difficulty", "read_log_rt", "read_position", "read_second",
                        "read_position_second", "log_read_sd")
GUESSING_PARAMETERS <- c("log_guess_speedup", "log_guess_sd", "logit_stay_reading",
                         "logit_stay_guessing", "logit_start_guessing")

read_session_words <- function() {
  sessions <- read_csv(here("data", "expt1", "sessions.csv"), show_col_types = FALSE)
  maze <- read_csv(here("data", "expt1", "maze.csv"), show_col_types = FALSE)
  passage_words <- maze |> filter(!is_practice)
  # checked before the RT filter below, which would drop missing RTs silently
  stopifnot(!anyNA(passage_words$rt))
  exclusion_flags <- compute_exclusion_flags(sessions, compute_session_accuracy(passage_words))
  finished_sessions <- exclusion_flags |>
    filter(!did_not_finish, !repeat_of_finished, !repeat_of_unfinished) |>
    transmute(session, status = if_else(low_accuracy, "low accuracy", "kept"))

  words <- passage_words |>
    filter(word_position > 1) |>
    inner_join(finished_sessions, by = "session") |>
    arrange(session, trial_index, word_position) |>
    mutate(word_order = row_number(), .by = session) |>
    mutate(word_in_story = row_number(), .by = c(session, passage)) |>
    mutate(read_second = as.integer(passage == 2),
           position = word_in_story / POSITION_SCALE) |>
    filter(rt >= MIN_RT, rt <= MAX_RT) |>
    mutate(log_rt = log(rt))
  words <- add_word_difficulty(words)
  stopifnot(all(words$passage %in% 1:2),
            !anyNA(words$difficulty),
            !anyNA(select(words, correct, rt)),
            all(words$rt >= MIN_RT & words$rt <= MAX_RT),
            all(words$correct %in% 0:1),
            !anyDuplicated(select(words, session, trial_index, word_position)),
            # every finished session read both stories
            all(summarize(words, n_stories = n_distinct(passage), .by = session)$n_stories == 2))
  words
}

# A word's difficulty for a session: the logit of its error rate among the
# other kept sessions (leaving this session out if it is kept; +0.5 smoothing),
# standardized. Low-accuracy sessions are left out because their errors come
# mostly from guessing.
add_word_difficulty <- function(words) {
  word_keys <- c("topic", "sentence", "word_position")
  kept_errors <- words |>
    filter(status == "kept") |>
    summarize(kept_errors = sum(1 - correct), kept_n = n(), .by = all_of(word_keys))
  words |>
    left_join(kept_errors, by = word_keys) |>
    mutate(is_kept = status == "kept",
           other_errors = kept_errors - if_else(is_kept, 1 - correct, 0),
           other_n = kept_n - is_kept,
           difficulty_logit = qlogis((other_errors + 0.5) / (other_n + 1)),
           difficulty = (difficulty_logit - mean(difficulty_logit)) / sd(difficulty_logit)) |>
    select(-c(kept_errors, kept_n, is_kept, other_errors, other_n, difficulty_logit))
}

reading_accuracy <- function(parameters, difficulty) {
  p <- parameters$raw
  GUESS_ACCURACY + (1 - GUESS_ACCURACY) * plogis(p$logit_read_accuracy + p$read_difficulty * difficulty)
}

# The reading state's mean log RT for each word: it changes with position in
# the story, separately for the story read first and second.
reading_log_rt_mean <- function(p, words) {
  p$read_log_rt + p$read_position * words$position + p$read_second * words$read_second +
    p$read_position_second * words$position * words$read_second
}

# words: the session's words, needed because the guessing mean is set below
# the fastest reading mean among them.
unpack_parameters <- function(theta, words) {
  p <- as.list(theta)
  fastest_read_log_rt <- min(reading_log_rt_mean(p, words))
  list(
    read_sd = exp(p$log_read_sd),
    fastest_read_log_rt = fastest_read_log_rt,
    guess_sd = if (is.null(p$log_guess_sd)) NULL else exp(p$log_guess_sd),
    guess_log_rt = if (is.null(p$log_guess_speedup)) NULL else fastest_read_log_rt - exp(p$log_guess_speedup),
    stay_reading = if (is.null(p$logit_stay_reading)) NULL else plogis(p$logit_stay_reading),
    stay_guessing = if (is.null(p$logit_stay_guessing)) NULL else plogis(p$logit_stay_guessing),
    start_guessing = if (is.null(p$logit_start_guessing)) NULL else plogis(p$logit_start_guessing),
    raw = p
  )
}

# States: 1 is reading, 2..(min_guessing_run + 1) are the guessing sub-states.
# Reading goes to the first sub-state; each sub-state goes to the next; only
# the last can stay or go back to reading.
guessing_transition <- function(stay_reading, stay_guessing, min_guessing_run) {
  n_states <- min_guessing_run + 1
  transition <- matrix(0, n_states, n_states)
  transition[1, 1:2] <- c(stay_reading, 1 - stay_reading)
  for (state in seq_len(min_guessing_run - 1) + 1) transition[state, state + 1] <- 1
  transition[n_states, c(1, n_states)] <- c(1 - stay_guessing, stay_guessing)
  transition
}

guessing_start <- function(start_guessing, min_guessing_run) {
  c(1 - start_guessing, start_guessing, rep(0, min_guessing_run - 1))
}

state_log_densities <- function(parameters, words, min_guessing_run) {
  cbind(reading_log_density(parameters, words),
        matrix(guessing_log_density(parameters, words), nrow(words), min_guessing_run))
}

# The forward-backward of a fitted two-state model.
guessing_states <- function(parameters, words, min_guessing_run) {
  forward_backward(state_log_densities(parameters, words, min_guessing_run),
                   guessing_transition(parameters$stay_reading, parameters$stay_guessing, min_guessing_run),
                   guessing_start(parameters$start_guessing, min_guessing_run))
}

rt_log_density <- function(words, mean, sd) {
  dnorm(words$log_rt, mean, sd, log = TRUE)
}

reading_log_density <- function(parameters, words) {
  dbinom(words$correct, 1, reading_accuracy(parameters, words$difficulty), log = TRUE) +
    rt_log_density(words, reading_log_rt_mean(parameters$raw, words), parameters$read_sd)
}

guessing_log_density <- function(parameters, words) {
  dbinom(words$correct, 1, GUESS_ACCURACY, log = TRUE) +
    rt_log_density(words, parameters$guess_log_rt, parameters$guess_sd)
}

# Scaled forward-backward. Returns the log-likelihood and, for each word, the
# probability that it was read in a guessing sub-state (any state but the first).
forward_backward <- function(log_densities, transition, start) {
  n_words <- nrow(log_densities)
  # per-word rescaling keeps exp() from underflowing; added back to the log-likelihood
  row_max <- apply(log_densities, 1, max)
  densities <- exp(log_densities - row_max)
  forward <- matrix(NA_real_, n_words, ncol(log_densities))
  scale <- numeric(n_words)
  alpha <- start * densities[1, ]
  for (t in seq_len(n_words)) {
    if (t > 1) alpha <- as.vector(forward[t - 1, ] %*% transition) * densities[t, ]
    scale[t] <- sum(alpha)
    forward[t, ] <- alpha / scale[t]
  }
  backward <- matrix(1, n_words, ncol(log_densities))
  for (t in rev(seq_len(n_words - 1))) {
    backward[t, ] <- as.vector(transition %*% (densities[t + 1, ] * backward[t + 1, ])) / scale[t + 1]
  }
  state_probability <- forward * backward
  list(log_likelihood = sum(log(scale)) + sum(row_max),
       p_guessing = rowSums(state_probability[, -1, drop = FALSE]) / rowSums(state_probability))
}

log_likelihood <- function(theta, words, n_states, min_guessing_run) {
  parameters <- unpack_parameters(theta, words)
  if (n_states == 1) return(sum(reading_log_density(parameters, words)))
  guessing_states(parameters, words, min_guessing_run)$log_likelihood
}

# Beta(stay_prior_strength, 1) log density of both stay probabilities, up to a constant.
stay_log_penalty <- function(theta, stay_prior_strength) {
  (stay_prior_strength - 1) *
    (plogis(theta[["logit_stay_reading"]], log.p = TRUE) + plogis(theta[["logit_stay_guessing"]], log.p = TRUE))
}

# Beta(read_accuracy_prior_strength, 1) log density of q, where reading accuracy
# on an average word is 0.5 + 0.5 q, up to a constant.
read_accuracy_log_penalty <- function(theta, read_accuracy_prior_strength) {
  (read_accuracy_prior_strength - 1) * plogis(theta[["logit_read_accuracy"]], log.p = TRUE)
}

# settings: list(min_guessing_run, stay_prior_strength, read_accuracy_prior_strength),
# from the command line.
objective <- function(theta, words, n_states, settings) {
  stay_penalty <- if (n_states == 2) stay_log_penalty(theta, settings$stay_prior_strength) else 0
  log_likelihood(theta, words, n_states, settings$min_guessing_run) + stay_penalty +
    read_accuracy_log_penalty(theta, settings$read_accuracy_prior_strength)
}

random_start <- function(words, n_states) {
  correct_log_rt <- words$log_rt[words$correct == 1]
  reading <- c(logit_read_accuracy = rnorm(1, 2, 0.5), read_difficulty = rnorm(1, -1, 0.3),
               read_log_rt = mean(correct_log_rt) + rnorm(1, 0, 0.1),
               read_position = 0, read_second = 0, read_position_second = 0,
               log_read_sd = log(sd(correct_log_rt)))
  if (n_states == 1) return(reading)
  c(reading,
    # guessing RT 15-60% of reading RT
    log_guess_speedup = log(runif(1, 0.5, 1.9)), log_guess_sd = log(runif(1, 0.3, 1)),
    logit_stay_reading = rnorm(1, 4, 1), logit_stay_guessing = rnorm(1, 2, 1),
    logit_start_guessing = rnorm(1, -2, 1))
}

# Best of N_STARTS optim() runs from random starts, by the penalized objective.
# Fails if the best one didn't converge. log_likelihood is unpenalized.
fit_states <- function(words, n_states, settings) {
  fits <- map(seq_len(N_STARTS), \(start) {
    optim(random_start(words, n_states), objective, words = words, n_states = n_states,
          settings = settings,
          method = "BFGS", control = list(fnscale = -1, maxit = 1000))
  })
  values <- map_dbl(fits, "value")
  best <- fits[[which.max(values)]]
  if (best$convergence != 0) {
    stop("Best of ", N_STARTS, " starts did not converge (code ", best$convergence, ") for session ",
         words$session[1], " with ", n_states, " state(s)")
  }
  list(theta = best$par, log_likelihood = log_likelihood(best$par, words, n_states, settings$min_guessing_run),
       n_starts_at_best = sum(values > best$value - SAME_OPTIMUM_TOLERANCE))
}

bic <- function(log_likelihood, n_parameters, n_words) {
  n_parameters * log(n_words) - 2 * log_likelihood
}

fit_session <- function(words, settings) {
  set.seed(parse_number(words$session[1]))
  one_state <- fit_states(words, n_states = 1, settings)
  two_state <- fit_states(words, n_states = 2, settings)
  parameters <- unpack_parameters(two_state$theta, words)
  states <- guessing_states(parameters, words, settings$min_guessing_run)
  stopifnot(abs(states$log_likelihood - two_state$log_likelihood) < 1e-6)
  n_words <- nrow(words)
  session_fit <- tibble(
    session = words$session[1], status = words$status[1], n_words,
    accuracy = mean(words$correct),
    bic_one_state = bic(one_state$log_likelihood, length(READING_PARAMETERS), n_words),
    bic_two_state = bic(two_state$log_likelihood,
                        length(READING_PARAMETERS) + length(GUESSING_PARAMETERS), n_words),
    n_starts_at_best_one_state = one_state$n_starts_at_best,
    n_starts_at_best_two_state = two_state$n_starts_at_best,
    min_guessing_run = settings$min_guessing_run,
    stay_prior_strength = settings$stay_prior_strength,
    read_accuracy_prior_strength = settings$read_accuracy_prior_strength,
    read_accuracy_average_word = reading_accuracy(parameters, difficulty = 0),
    read_difficulty = parameters$raw$read_difficulty,
    read_rt_story_start = exp(parameters$raw$read_log_rt),
    read_position = parameters$raw$read_position,
    read_second = parameters$raw$read_second,
    read_position_second = parameters$raw$read_position_second,
    read_rt_fastest = exp(parameters$fastest_read_log_rt),
    read_log_rt_sd = parameters$read_sd,
    guess_rt = exp(parameters$guess_log_rt),
    guess_log_rt_sd = parameters$guess_sd,
    stay_reading = parameters$stay_reading,
    stay_guessing = parameters$stay_guessing,
    mean_guessing_episode = settings$min_guessing_run - 1 + 1 / (1 - parameters$stay_guessing),
    expected_guessing_share = mean(states$p_guessing)
  ) |>
    mutate(has_guessing = bic_two_state < bic_one_state)
  list(session_fit = session_fit,
       word_states = tibble(session = words$session, word_order = words$word_order,
                            correct = words$correct, rt = words$rt, p_guessing = states$p_guessing))
}

main <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 4) {
    stop("Usage: Rscript analysis/deprecated/guessing_hmm.R <variant> <min_guessing_run> <stay_prior_strength> ",
         "<read_accuracy_prior_strength>")
  }
  variant <- args[1]
  settings <- list(min_guessing_run = suppressWarnings(as.integer(args[2])),
                   stay_prior_strength = suppressWarnings(as.numeric(args[3])),
                   read_accuracy_prior_strength = suppressWarnings(as.numeric(args[4])))
  if (is.na(settings$min_guessing_run) || settings$min_guessing_run < 1 ||
      settings$min_guessing_run != as.numeric(args[2])) {
    stop("min_guessing_run must be a whole number >= 1 (1 = no minimum), got '", args[2], "'")
  }
  if (is.na(settings$stay_prior_strength) || settings$stay_prior_strength < 1) {
    stop("stay_prior_strength must be a number >= 1 (1 = no penalty), got '", args[3], "'")
  }
  if (is.na(settings$read_accuracy_prior_strength) || settings$read_accuracy_prior_strength < 1) {
    stop("read_accuracy_prior_strength must be a number >= 1 (1 = no penalty), got '", args[4], "'")
  }
  output_dir <- here("analysis", "models", "model_results", str_c("guessing_hmm_", variant))
  if (dir.exists(output_dir)) stop(output_dir, " already exists; pick a new variant name")

  words <- read_session_words()
  # mc.preschedule = FALSE forks once per session, so a failure marks only its
  # own session; prescheduled, it marks every session sent to the same core.
  fits <- parallel::mclapply(split(words, words$session), fit_session,
                             settings = settings, mc.cores = N_CORES,
                             mc.preschedule = FALSE)
  # mclapply returns a try-error object instead of stopping when a worker fails
  failed <- map_lgl(fits, \(fit) inherits(fit, "try-error"))
  if (any(failed)) {
    stop("Fits failed for sessions ", str_flatten_comma(names(fits)[failed]), ":\n",
         str_flatten(unique(map_chr(fits[failed], as.character)), "\n"))
  }
  session_fits <- map(fits, "session_fit") |> list_rbind()
  word_states <- map(fits, "word_states") |> list_rbind()
  stopifnot(nrow(session_fits) == n_distinct(words$session),
            nrow(word_states) == nrow(words),
            !anyNA(session_fits), !anyNA(word_states$p_guessing))

  dir.create(output_dir, recursive = TRUE)
  write_csv(session_fits, file.path(output_dir, "session_fits.csv"))
  write_csv(word_states, file.path(output_dir, "word_states.csv"))
  message("Fit ", nrow(session_fits), " sessions (", nrow(word_states), " words); wrote ", output_dir)
}

if (sys.nframe() == 0) main()
