# Exploratory, quick: does a child switch in and out of guessing?
#
# Fits a hidden Markov model with a reading state and a guessing state to each
# finished, non-repeat session, by maximum likelihood, one session at a time
# (no pooling across children):
#   reading:  correct ~ Bernoulli(p_read), with p_read held above chance;
#             log RT ~ Normal(mean depends on word in story x story order,
#             since children speed up over the task)
#   guessing: correct ~ Bernoulli(0.5);
#             log RT ~ Normal(mean below the reading mean at the start of a
#             story, its own SD)
# Accuracy and RT are independent given the state. The state follows a Markov
# chain over the words in reading order, across both stories. Guessing lasts
# at least MIN_GUESSING_RUN words: it is a chain of that many sub-states with
# the same accuracy and RT, entered at the first and left only from the last.
# Without the speed and duration constraints (version 1, output kept in
# analysis/models/guessing_hmm_v1_unconstrained/), the guessing state in most
# kept sessions was slow and short-lived: errors on hard words, not guessing.
#
# Each session is also fit with the reading state alone; BIC decides whether
# the session has any guessing at all.
#
# RTs below MIN_RT (including the 0-5 ms queued keypresses) and above MAX_RT
# are censored, not dropped, since fast presses are evidence for guessing.
#
# Usage: Rscript analysis/guessing_hmm.R (on Engaging: analysis/cluster/guessing_hmm.slurm)
# Writes analysis/models/guessing_hmm/{session_fits,word_states}.csv.

# The tidyverse packages this uses, loaded one by one: R on Engaging has them
# but not the tidyverse package itself, whose other dependencies need system libraries.
library(dplyr)
library(readr)
library(purrr)
library(stringr)
library(tibble)
library(tidyr)
library(here)
source(here("analysis", "exclusions.R"))

GUESS_ACCURACY <- 0.5
# word_in_story enters the reading-state RT mean in units of 100 words.
POSITION_SCALE <- 100
MIN_GUESSING_RUN <- 5
N_STARTS <- 10
# Starts whose log-likelihood is this close to the best count as reaching it.
SAME_OPTIMUM_TOLERANCE <- 0.1
# All the CPUs of a SLURM job (analysis/cluster/guessing_hmm.slurm); 4 on a laptop.
N_CORES <- as.integer(Sys.getenv("SLURM_CPUS_PER_TASK", unset = "4"))
OUTPUT_DIR <- here("analysis", "models", "guessing_hmm")

READING_PARAMETERS <- c("logit_read_accuracy", "read_log_rt", "read_position", "read_second",
                        "read_position_second", "log_read_sd")
GUESSING_PARAMETERS <- c("log_guess_speedup", "log_guess_sd", "logit_stay_reading",
                         "logit_stay_guessing", "logit_start_guessing")

read_session_words <- function() {
  sessions <- read_csv(here("data_clean", "sessions.csv"), show_col_types = FALSE)
  maze <- read_csv(here("data_clean", "maze.csv"), show_col_types = FALSE)
  passage_words <- maze |> filter(!is_practice)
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
           position = word_in_story / POSITION_SCALE,
           rt_below = rt < MIN_RT,
           rt_above = rt > MAX_RT,
           # censored RTs get a placeholder; their density comes from the tails
           log_rt = if_else(rt_below | rt_above, NA_real_, log(rt)))
  stopifnot(all(words$passage %in% 1:2),
            !anyNA(select(words, correct, rt)),
            all(words$correct %in% 0:1),
            !anyDuplicated(select(words, session, trial_index, word_position)),
            # every finished session read both stories
            all(summarize(words, n_stories = n_distinct(passage), .by = session)$n_stories == 2))
  words
}

unpack_parameters <- function(theta) {
  p <- as.list(theta)
  list(
    read_accuracy = GUESS_ACCURACY + (1 - GUESS_ACCURACY) * plogis(p$logit_read_accuracy),
    read_sd = exp(p$log_read_sd),
    guess_sd = if (is.null(p$log_guess_sd)) NULL else exp(p$log_guess_sd),
    guess_log_rt = if (is.null(p$log_guess_speedup)) NULL else p$read_log_rt - exp(p$log_guess_speedup),
    stay_reading = if (is.null(p$logit_stay_reading)) NULL else plogis(p$logit_stay_reading),
    stay_guessing = if (is.null(p$logit_stay_guessing)) NULL else plogis(p$logit_stay_guessing),
    start_guessing = if (is.null(p$logit_start_guessing)) NULL else plogis(p$logit_start_guessing),
    raw = p
  )
}

# States: 1 is reading, 2..(MIN_GUESSING_RUN + 1) are the guessing sub-states.
# Reading goes to the first sub-state; each sub-state goes to the next; only
# the last can stay or go back to reading.
guessing_transition <- function(stay_reading, stay_guessing) {
  n_states <- MIN_GUESSING_RUN + 1
  transition <- matrix(0, n_states, n_states)
  transition[1, 1:2] <- c(stay_reading, 1 - stay_reading)
  for (state in seq_len(MIN_GUESSING_RUN - 1) + 1) transition[state, state + 1] <- 1
  transition[n_states, c(1, n_states)] <- c(1 - stay_guessing, stay_guessing)
  transition
}

guessing_start <- function(start_guessing) {
  c(1 - start_guessing, start_guessing, rep(0, MIN_GUESSING_RUN - 1))
}

state_log_densities <- function(parameters, words) {
  cbind(reading_log_density(parameters, words),
        matrix(guessing_log_density(parameters, words), nrow(words), MIN_GUESSING_RUN))
}

rt_log_density <- function(words, mean, sd) {
  mean <- rep_len(mean, nrow(words))
  density <- dnorm(words$log_rt, mean, sd, log = TRUE)
  density[words$rt_below] <- pnorm(log(MIN_RT), mean[words$rt_below], sd, log.p = TRUE)
  density[words$rt_above] <- pnorm(log(MAX_RT), mean[words$rt_above], sd,
                                   lower.tail = FALSE, log.p = TRUE)
  density
}

reading_log_density <- function(parameters, words) {
  p <- parameters$raw
  read_mean <- p$read_log_rt + p$read_position * words$position + p$read_second * words$read_second +
    p$read_position_second * words$position * words$read_second
  dbinom(words$correct, 1, parameters$read_accuracy, log = TRUE) +
    rt_log_density(words, read_mean, parameters$read_sd)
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

log_likelihood <- function(theta, words, n_states) {
  parameters <- unpack_parameters(theta)
  if (n_states == 1) return(sum(reading_log_density(parameters, words)))
  forward_backward(state_log_densities(parameters, words),
                   guessing_transition(parameters$stay_reading, parameters$stay_guessing),
                   guessing_start(parameters$start_guessing))$log_likelihood
}

random_start <- function(words, n_states) {
  correct_log_rt <- words$log_rt[words$correct == 1]
  reading <- c(logit_read_accuracy = rnorm(1, 2, 0.5),
               read_log_rt = mean(correct_log_rt, na.rm = TRUE) + rnorm(1, 0, 0.1),
               read_position = 0, read_second = 0, read_position_second = 0,
               log_read_sd = log(sd(correct_log_rt, na.rm = TRUE)))
  if (n_states == 1) return(reading)
  c(reading,
    # guessing RT 15-60% of reading RT
    log_guess_speedup = log(runif(1, 0.5, 1.9)), log_guess_sd = log(runif(1, 0.3, 1)),
    logit_stay_reading = rnorm(1, 4, 1), logit_stay_guessing = rnorm(1, 2, 1),
    logit_start_guessing = rnorm(1, -2, 1))
}

# Best of N_STARTS optim() runs from random starts. Fails if the best one
# didn't converge.
fit_states <- function(words, n_states) {
  fits <- map(seq_len(N_STARTS), \(start) {
    optim(random_start(words, n_states), log_likelihood, words = words, n_states = n_states,
          method = "BFGS", control = list(fnscale = -1, maxit = 1000))
  })
  values <- map_dbl(fits, "value")
  best <- fits[[which.max(values)]]
  if (best$convergence != 0) {
    stop("Best of ", N_STARTS, " starts did not converge (code ", best$convergence, ") for session ",
         words$session[1], " with ", n_states, " state(s)")
  }
  list(theta = best$par, log_likelihood = best$value,
       n_starts_at_best = sum(values > best$value - SAME_OPTIMUM_TOLERANCE))
}

bic <- function(log_likelihood, n_parameters, n_words) {
  n_parameters * log(n_words) - 2 * log_likelihood
}

fit_session <- function(words) {
  set.seed(parse_number(words$session[1]))
  one_state <- fit_states(words, n_states = 1)
  two_state <- fit_states(words, n_states = 2)
  parameters <- unpack_parameters(two_state$theta)
  states <- forward_backward(state_log_densities(parameters, words),
                             guessing_transition(parameters$stay_reading, parameters$stay_guessing),
                             guessing_start(parameters$start_guessing))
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
    read_accuracy = parameters$read_accuracy,
    read_rt_story_start = exp(parameters$raw$read_log_rt),
    guess_rt = exp(parameters$guess_log_rt),
    stay_reading = parameters$stay_reading,
    stay_guessing = parameters$stay_guessing,
    mean_guessing_episode = MIN_GUESSING_RUN - 1 + 1 / (1 - parameters$stay_guessing),
    expected_guessing_share = mean(states$p_guessing)
  ) |>
    mutate(has_guessing = bic_two_state < bic_one_state)
  list(session_fit = session_fit,
       word_states = tibble(session = words$session, word_order = words$word_order,
                            correct = words$correct, rt = words$rt, p_guessing = states$p_guessing))
}

main <- function() {
  words <- read_session_words()
  fits <- parallel::mclapply(split(words, words$session), fit_session, mc.cores = N_CORES)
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

  dir.create(OUTPUT_DIR, recursive = TRUE, showWarnings = FALSE)
  write_csv(session_fits, file.path(OUTPUT_DIR, "session_fits.csv"))
  write_csv(word_states, file.path(OUTPUT_DIR, "word_states.csv"))
  message("Fit ", nrow(session_fits), " sessions (", nrow(word_states), " words); wrote ", OUTPUT_DIR)
}

if (sys.nframe() == 0) main()
