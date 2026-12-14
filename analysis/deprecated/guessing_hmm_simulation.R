# Parameter recovery for the per-session guessing HMM (analysis/deprecated/guessing_hmm.R):
# does it find guessing stretches we put there, and not find any where there
# are none?
#
# Each simulated session borrows a real session: its words (position in the
# story, which story, word difficulty) and the reading-state parameters fit to
# it by a saved HMM variant. Only kept sessions with no guessing in that
# variant are borrowed, so the reading state is plausible reading. The child's
# true state for each word is set by a scenario:
#   none:        reading throughout (any guessing found is a false alarm);
#   late_switch: mashing for the last LATE_SWITCH_WORDS words (like s007);
#   episodes:    N_EPISODES guessing episodes of EPISODE_WORDS words, spread
#                evenly over the session;
#   slow_episodes: the same episodes, but guessing at SLOW_GUESS_RT, closer
#                to reading speed (careless stretches rather than mashing).
# Guessing words get accuracy 0.5 and log RT ~ Normal(log(guess RT),
# SIMULATED_GUESS_LOG_RT_SD), with guess RT MASHING_GUESS_RT except in
# slow_episodes. Words outside MIN_RT..MAX_RT are then dropped,
# as in the real data. Each simulated session is fit by fit_session() with the
# variant's own settings (min_guessing_run, stay_prior_strength,
# read_accuracy_prior_strength).
#
# Usage: Rscript analysis/deprecated/guessing_hmm_simulation.R <variant> <sessions_per_scenario>
#   e.g. Rscript analysis/deprecated/guessing_hmm_simulation.R v7_guess_faster_throughout 40
# (on Engaging: analysis/deprecated/guessing_hmm_simulation.slurm). Reads
# analysis/models/model_results/guessing_hmm_<variant>/session_fits.csv; writes
# analysis/models/model_results/guessing_hmm_simulation_<variant>/{session_fits,word_states}.csv.

library(here)
source(here("analysis", "deprecated", "guessing_hmm.R"))

SCENARIOS <- c("none", "late_switch", "episodes", "slow_episodes")
LATE_SWITCH_WORDS <- 150
N_EPISODES <- 4
EPISODE_WORDS <- 12
# Close to the mashing-like guessing states fit in v6 (median RT ~200-350 ms,
# log-RT SD ~0.3-0.6).
MASHING_GUESS_RT <- 250
# Close to the slow guessing states fit in v6 (~600-1100 ms) at their fast end.
SLOW_GUESS_RT <- 600
SIMULATED_GUESS_LOG_RT_SD <- 0.4
SIMULATION_SEED <- 20261109

# The true guessing state of each of n_words words, in reading order.
scenario_guessing <- function(scenario, n_words) {
  guessing <- rep(FALSE, n_words)
  if (scenario == "late_switch") {
    guessing[(n_words - LATE_SWITCH_WORDS + 1):n_words] <- TRUE
  } else if (scenario %in% c("episodes", "slow_episodes")) {
    starts <- round(seq(0, 1, length.out = N_EPISODES + 2)[-c(1, N_EPISODES + 2)] * n_words)
    for (start in starts) guessing[start:(start + EPISODE_WORDS - 1)] <- TRUE
  } else if (scenario != "none") {
    stop("Unknown scenario '", scenario, "'")
  }
  guessing
}

scenario_guess_rt <- function(scenario) {
  if (scenario == "slow_episodes") SLOW_GUESS_RT else MASHING_GUESS_RT
}

# The reading-state parameters fit to one real session, as a theta vector that
# unpack_parameters() reads.
reading_theta <- function(session_fit) {
  # read_accuracy_average_word = 0.5 + 0.5 * plogis(logit_read_accuracy), inverted
  c(logit_read_accuracy = qlogis((session_fit$read_accuracy_average_word - GUESS_ACCURACY) / (1 - GUESS_ACCURACY)),
    read_difficulty = session_fit$read_difficulty,
    read_log_rt = log(session_fit$read_rt_story_start),
    read_position = session_fit$read_position,
    read_second = session_fit$read_second,
    read_position_second = session_fit$read_position_second,
    log_read_sd = log(session_fit$read_log_rt_sd))
}

# Replaces a real session's correct/rt with simulated ones. Takes all of the
# session's words in reading order, before the RT filter, so the scenario's
# word counts are in words read.
simulate_session <- function(all_words, session_fit, scenario, simulated_session) {
  reading <- unpack_parameters(reading_theta(session_fit), all_words)
  guessing <- scenario_guessing(scenario, nrow(all_words))
  n_words <- nrow(all_words)
  read_mean <- reading_log_rt_mean(reading$raw, all_words)
  log_rt <- if_else(guessing,
                    rnorm(n_words, log(scenario_guess_rt(scenario)), SIMULATED_GUESS_LOG_RT_SD),
                    rnorm(n_words, read_mean, reading$read_sd))
  p_correct <- if_else(guessing, GUESS_ACCURACY, reading_accuracy(reading, all_words$difficulty))
  all_words |>
    mutate(session = simulated_session, source_session = session_fit$session, scenario = scenario,
           true_guessing = guessing,
           correct = rbinom(n_words, 1, p_correct),
           rt = exp(log_rt), log_rt = log_rt) |>
    filter(rt >= MIN_RT, rt <= MAX_RT)
}

# All of a session's words before the RT filter, as read_session_words() builds
# them. A word's difficulty is the mean over sessions of its real difficulty,
# which leaves each kept session out in turn, so it differs slightly by session.
read_all_session_words <- function() {
  real_words <- read_session_words()
  maze <- read_csv(here("data", "expt1", "maze.csv"), show_col_types = FALSE)
  difficulty <- real_words |> summarize(difficulty = mean(difficulty), .by = c(topic, sentence, word_position))
  all_words <- maze |>
    filter(!is_practice, word_position > 1, session %in% real_words$session) |>
    arrange(session, trial_index, word_position) |>
    mutate(word_order = row_number(), .by = session) |>
    mutate(word_in_story = row_number(), .by = c(session, passage)) |>
    mutate(read_second = as.integer(passage == 2), position = word_in_story / POSITION_SCALE) |>
    inner_join(difficulty, by = c("topic", "sentence", "word_position"))
  # every word read has a difficulty (each word was read by some kept child)
  stopifnot(nrow(all_words) == nrow(filter(maze, !is_practice, word_position > 1,
                                           session %in% real_words$session)))
  all_words |> select(session, word_order, passage, position, read_second, difficulty)
}

# settings: the variant's own, from its session_fits.csv.
# read_accuracy_prior_strength is saved from v8 on.
variant_settings <- function(variant_fits) {
  setting_names <- c("min_guessing_run", "stay_prior_strength", "read_accuracy_prior_strength")
  missing <- setdiff(setting_names, names(variant_fits))
  if (length(missing) > 0) stop("The variant's session_fits.csv lacks ", str_flatten_comma(missing))
  settings <- map(set_names(setting_names), \(name) unique(variant_fits[[name]]))
  if (any(lengths(settings) != 1)) stop("The variant's session_fits.csv has more than one value of a setting")
  settings
}

# The simulated words of every (scenario, borrowed session) pair.
simulate_all <- function(variant_fits, sessions_per_scenario) {
  required_columns <- c("read_position", "read_second", "read_position_second", "read_rt_fastest")
  if (!all(required_columns %in% names(variant_fits))) {
    stop("The variant's session_fits.csv lacks the reading-trend columns (saved from v7 on)")
  }
  reading_only <- variant_fits |> filter(status == "kept", !has_guessing)
  if (nrow(reading_only) < sessions_per_scenario) {
    stop("Only ", nrow(reading_only), " kept sessions without guessing; asked for ", sessions_per_scenario)
  }
  all_words <- read_all_session_words()
  set.seed(SIMULATION_SEED)
  pairs <- expand_grid(scenario = SCENARIOS, row = sample(nrow(reading_only), sessions_per_scenario)) |>
    mutate(simulated_session = sprintf("sim%04d", row_number()))
  pmap(pairs, \(scenario, row, simulated_session) {
    session_fit <- reading_only[row, ]
    simulate_session(filter(all_words, session == session_fit$session), session_fit, scenario, simulated_session)
  }) |>
    list_rbind() |>
    mutate(status = "simulated")
}

fit_simulated_session <- function(words, settings) {
  # fit_session() seeds from the session's number; sim0001 -> 1, etc.
  fit <- fit_session(words, settings)
  list(session_fit = fit$session_fit |>
         mutate(scenario = words$scenario[1], source_session = words$source_session[1]),
       word_states = fit$word_states |>
         mutate(true_guessing = words$true_guessing, scenario = words$scenario[1]))
}

main <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 2) stop("Usage: Rscript analysis/deprecated/guessing_hmm_simulation.R <variant> <sessions_per_scenario>")
  variant <- args[1]
  sessions_per_scenario <- suppressWarnings(as.integer(args[2]))
  if (is.na(sessions_per_scenario) || sessions_per_scenario < 1 || sessions_per_scenario != as.numeric(args[2])) {
    stop("sessions_per_scenario must be a whole number >= 1, got '", args[2], "'")
  }
  fits_path <- here("analysis", "models", "model_results", str_c("guessing_hmm_", variant), "session_fits.csv")
  if (!file.exists(fits_path)) stop("No fits for variant '", variant, "': ", fits_path)
  output_dir <- here("analysis", "models", "model_results", str_c("guessing_hmm_simulation_", variant))
  if (dir.exists(output_dir)) stop(output_dir, " already exists")

  variant_fits <- read_csv(fits_path, show_col_types = FALSE)
  settings <- variant_settings(variant_fits)
  words <- simulate_all(variant_fits, sessions_per_scenario)
  fits <- parallel::mclapply(split(words, words$session), fit_simulated_session,
                             settings = settings, mc.cores = N_CORES, mc.preschedule = FALSE)
  failed <- map_lgl(fits, \(fit) inherits(fit, "try-error"))
  if (any(failed)) {
    stop("Fits failed for simulated sessions ", str_flatten_comma(names(fits)[failed]), ":\n",
         str_flatten(unique(map_chr(fits[failed], as.character)), "\n"))
  }
  session_fits <- map(fits, "session_fit") |> list_rbind()
  word_states <- map(fits, "word_states") |> list_rbind()
  stopifnot(nrow(session_fits) == length(SCENARIOS) * sessions_per_scenario,
            nrow(word_states) == nrow(words),
            !anyNA(session_fits), !anyNA(word_states$p_guessing))

  dir.create(output_dir, recursive = TRUE)
  write_csv(session_fits, file.path(output_dir, "session_fits.csv"))
  write_csv(word_states, file.path(output_dir, "word_states.csv"))
  message("Fit ", nrow(session_fits), " simulated sessions; wrote ", output_dir)
}

if (sys.nframe() == 0) main()
