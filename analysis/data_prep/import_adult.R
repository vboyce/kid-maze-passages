# Import the adult control (expt-1 materials on Prolific) from Proliferate's
# trials export, write de-identified CSVs, and print a summary of the run.
#
#   Rscript analysis/data_prep/import_adult.R
#
# Input:
#   data/expt1_adult/raw/RAW_FILE   Proliferate's "trials" CSV: one row per jsPsych trial,
#                         one column per data field. Not identifiable: the
#                         Prolific ID columns are empty (checked below), and
#                         workerid is Proliferate's own number.
# Writes:
#   data/expt1_adult/participant_key.csv
#       Proliferate workerid -> our participant ID (a001, ...). Existing IDs are
#       kept when the export is re-downloaded with more participants.
#   data/expt1_adult/feedback.csv       the free-text survey answers
#   data/expt1_adult/maze.csv           one row per maze word
#   data/expt1_adult/participants.csv   one row per participant: completion,
#                                       accuracy, minutes, age, gender, education,
#                                       n_runs (participants with n_runs > 1 are
#                                       left out: see "A participant can do...")
#
# The Prolific ID columns (prolific_pid, prolific_study_id,
# prolific_session_id) must be empty; the script stops otherwise, since filled
# ones would be identifiable. They're dropped. workerid is replaced by our ID.

library(tidyverse)
library(here)
library(jsonlite)

source(here("analysis", "data_prep", "exclusions.R"))  # ACCURACY_THRESHOLD, N_PASSAGE_SENTENCES

RAW_FILE <- "adult_expt_1.csv"
RAW_PATH <- here("data", "expt1_adult", "raw", RAW_FILE)
ADULT_DATA_DIR <- here("data", "expt1_adult")
KEY_PATH <- file.path(ADULT_DATA_DIR, "participant_key.csv")
FEEDBACK_PATH <- file.path(ADULT_DATA_DIR, "feedback.csv")
PASSAGES_JS_PATH <- here("experiment", "expt1_adult", "src", "passages.js")

IDENTIFYING_COLUMNS <- c("prolific_pid", "prolific_study_id", "prolific_session_id")
REQUIRED_COLUMNS <- c("workerid", "trial_type", "trial_index", "time_elapsed", "experiment_version",
                      "passage", "sentence", "words", "distractors", "order", "correct", "rt", "cumrt",
                      "screen", "response", IDENTIFYING_COLUMNS)
MAZE_ARRAY_COLUMNS <- c("words", "distractors", "order", "correct", "rt", "cumrt")
# Survey fields (survey.js). The free text goes to its own file, the
# structured answers to adult_participants.csv.
STRUCTURED_SURVEY_FIELDS <- c("age", "gender", "education")
FREE_TEXT_FIELDS <- c("gender_self_describe", "native_languages", "comments")

# Proliferate's export writes jsPsych's arrays and objects as Python literals
# (['The', 'cat'], {'age': '34'}), not JSON. Python quotes a word containing an
# apostrophe with double quotes, so a regex rewrite isn't safe; this has Python
# itself read each literal and write it back as JSON. Stops if any cell isn't
# a valid Python literal.
python_literals_to_json <- function(cells) {
  converter <- paste(
    "import ast, json, sys",
    "cells = json.load(sys.stdin)",
    "print(json.dumps([None if c is None else json.dumps(ast.literal_eval(c)) for c in cells]))",
    sep = "\n")
  converted <- system2("python3", c("-I", "-c", shQuote(converter)),
                       input = toJSON(cells, na = "null"), stdout = TRUE)
  status <- attr(converted, "status")
  if (!is.null(status) && status != 0) stop("python3 couldn't read the export's Python literals")
  result <- fromJSON(str_flatten(converted))
  if (length(result) != length(cells)) stop("Python literal conversion returned the wrong number of cells")
  result
}

# Parses one JSON value from a CSV cell, stopping with the row's trial index if
# it isn't valid JSON, so a format surprise in the export fails loudly.
parse_json_cell <- function(cell, column, trial_index) {
  tryCatch(fromJSON(cell, simplifyVector = TRUE),
           error = \(e) stop("Can't parse '", column, "' as JSON in trial ", trial_index,
                             " (", conditionMessage(e), "). First 60 characters: ",
                             str_trunc(cell, 60)))
}

raw <- read_csv(RAW_PATH, col_types = cols(.default = col_character()), na = c("", "NA", "null"))
missing_columns <- setdiff(REQUIRED_COLUMNS, names(raw))
if (length(missing_columns) > 0) {
  stop("The export is missing column(s): ", str_flatten_comma(missing_columns),
       ". Columns it has: ", str_flatten_comma(names(raw)))
}
filled_id_columns <- IDENTIFYING_COLUMNS[map_lgl(IDENTIFYING_COLUMNS, \(column) any(!is.na(raw[[column]])))]
if (length(filled_id_columns) > 0) {
  stop("Prolific ID column(s) have values: ", str_flatten_comma(filled_id_columns),
       ". This export is identifiable; it belongs in data/identifiable/expt1/, not data/expt1_adult/raw/.")
}

# --- IDs -----------------------------------------------------------------------
old_key <- if (file.exists(KEY_PATH)) read_csv(KEY_PATH, col_types = "cc") else
  tibble(workerid = character(), participant = character())
new_workers <- setdiff(unique(raw$workerid), old_key$workerid)
first_new_number <- if (nrow(old_key) == 0) 1 else max(parse_number(old_key$participant)) + 1
key <- bind_rows(old_key, tibble(workerid = new_workers,
                                 participant = sprintf("a%03d", first_new_number + seq_along(new_workers) - 1)))
stopifnot(!anyDuplicated(key$workerid), !anyDuplicated(key$participant))

trials <- raw |>
  select(-all_of(IDENTIFYING_COLUMNS)) |>
  left_join(key, by = "workerid") |>
  select(-workerid) |>
  mutate(trial_index = as.integer(trial_index), time_elapsed = as.numeric(time_elapsed))
stopifnot(!anyNA(trials$participant), !anyNA(trials$trial_index))

# A participant can do the whole study twice under one Proliferate ID (seen
# 2026-12-04). Each run starts again at trial_index 0. The export has no
# timestamps, so which run came first isn't known for certain; as a repeat of
# the materials, every run of such a participant is left out (not kept), and
# only n_runs is recorded for them.
runs <- trials |> summarise(n_runs = sum(trial_index == 0), .by = participant)
stopifnot(all(runs$n_runs >= 1))
repeat_participants <- runs$participant[runs$n_runs > 1]
if (length(repeat_participants) > 0) {
  message(length(repeat_participants), " participant(s) did the study more than once; all their runs are ",
          "left out: ", str_flatten_comma(repeat_participants))
}
single_run_trials <- trials |> filter(!participant %in% repeat_participants)

# --- Maze words ------------------------------------------------------------------
maze_trials <- single_run_trials |> filter(trial_type == "maze")
maze <- maze_trials |>
  select(participant, trial_index, passage, sentence, all_of(MAZE_ARRAY_COLUMNS))
for (column in MAZE_ARRAY_COLUMNS) {
  maze[[column]] <- map2(python_literals_to_json(maze[[column]]), maze$trial_index,
                         \(cell, i) parse_json_cell(cell, column, i))
}
maze <- maze |>
  mutate(n_words = map_int(words, length), n_responses = map_int(rt, length))

# With redo (the expt-1 setting) every word gets a response, so the arrays
# line up; a trial cut short by the stop button can have fewer responses.
short_trials <- maze |> filter(n_responses < n_words)
if (nrow(short_trials) > 0) {
  message(nrow(short_trials), " maze trial(s) have fewer responses than words (stopped mid-sentence); ",
          "only the answered words are kept")
}
stopifnot(all(maze$n_responses <= maze$n_words),
          all(map_int(maze$correct, length) == maze$n_responses),
          all(map_int(maze$cumrt, length) == maze$n_responses))

maze_words <- maze |>
  mutate(across(c(words, distractors, order), \(x) map2(x, n_responses, head)),
         word_position = map(n_responses, seq_len)) |>
  select(-n_words, -n_responses) |>
  unnest_longer(c(all_of(MAZE_ARRAY_COLUMNS), word_position), indices_include = FALSE) |>
  rename(word = words, distractor = distractors) |>
  mutate(passage = as.integer(passage), sentence = as.integer(sentence),
         across(c(order, correct), as.integer),
         # RTs can be fractional ms (performance.now), so not as.integer
         across(c(rt, cumrt), as.numeric),
         is_practice = is.na(sentence)) |>
  select(participant, trial_index, is_practice, passage, sentence, word_position, word, distractor,
         order, correct, rt, cumrt)
stopifnot(all(maze_words$correct %in% c(0L, 1L)), all(maze_words$order %in% c(0L, 1L)),
          all(maze_words$passage %in% c(1L, 2L, NA)), !anyNA(maze_words$rt),
          all(is.na(maze_words$sentence) == maze_words$is_practice))

# --- Story of each passage sentence ----------------------------------------------------
# `passage` is the reading order (1 = read first), not the story. As in
# import_data.R for the kids: each sentence's words and distractors must match
# exactly one story in passages.js, which gives its `story` (the kids' `topic`).
passages <- tibble(line = read_lines(PASSAGES_JS_PATH)) |>
  mutate(story = str_match(line, '^\\s*topic: "([a-z]+)"')[, 2]) |>
  fill(story) |>
  filter(str_detect(line, '^\\s*\\{"num"')) |>
  mutate(item = map(line, \(x) fromJSON(str_remove(x, ",\\s*$"))),
         sentence = map_int(item, "num"),
         stim_word = str_split(map_chr(item, "sent"), " "),
         stim_distractor = str_split(map_chr(item, "distractor"), " ")) |>
  mutate(word_position = map(stim_word, seq_along)) |>
  select(story, sentence, word_position, stim_word, stim_distractor) |>
  unnest_longer(c(word_position, stim_word, stim_distractor), indices_include = FALSE)
stopifnot(n_distinct(passages$story) == 2,
          nrow(distinct(passages, story, sentence)) == N_PASSAGE_SENTENCES)
trial_stories <- maze_words |>
  filter(!is_practice) |>
  inner_join(passages, by = c("sentence", "word_position"), relationship = "many-to-many") |>
  summarise(n_matched = n(), all_match = all(word == stim_word & distractor == stim_distractor),
            .by = c(participant, trial_index, story)) |>
  left_join(count(maze_words, participant, trial_index, name = "n_trial_words"),
            by = c("participant", "trial_index")) |>
  filter(all_match, n_matched == n_trial_words)
unmatched <- maze_words |>
  filter(!is_practice) |>
  distinct(participant, trial_index) |>
  anti_join(trial_stories, by = c("participant", "trial_index"))
if (nrow(unmatched) > 0) {
  stop("Maze trials whose words don't match a story in passages.js: ",
       str_flatten_comma(str_c(unmatched$participant, " trial ", unmatched$trial_index)))
}
if (anyDuplicated(select(trial_stories, participant, trial_index))) stop("A maze trial matches both stories")
maze_words <- maze_words |>
  left_join(select(trial_stories, participant, trial_index, story), by = c("participant", "trial_index")) |>
  relocate(story, .after = passage)
stories_per_passage <- maze_words |> filter(!is_practice) |> distinct(participant, passage, story) |>
  count(participant, passage)
stopifnot(all(is.na(maze_words$story) == maze_words$is_practice), all(stories_per_passage$n == 1))

# --- Survey --------------------------------------------------------------------------
survey <- single_run_trials |>
  filter(screen == "adult_survey") |>
  mutate(answers = map2(python_literals_to_json(response), trial_index,
                        \(cell, i) parse_json_cell(cell, "response", i))) |>
  select(participant, answers) |>
  unnest_wider(answers)
if (anyDuplicated(survey$participant)) stop("A participant has more than one adult_survey trial")
unknown_fields <- setdiff(names(survey), c("participant", STRUCTURED_SURVEY_FIELDS, FREE_TEXT_FIELDS))
if (length(unknown_fields) > 0) stop("Unexpected survey field(s): ", str_flatten_comma(unknown_fields))

# --- Per participant -----------------------------------------------------------------
passage_words <- maze_words |> filter(!is_practice)
participants <- single_run_trials |>
  summarise(minutes = max(time_elapsed) / 60000,
            experiment_version = str_flatten_comma(unique(experiment_version)),
            reached_survey = any(screen == "adult_survey", na.rm = TRUE),
            .by = participant) |>
  bind_rows(tibble(participant = repeat_participants)) |>
  left_join(runs, by = "participant") |>
  left_join(passage_words |> summarise(n_sentences = n_distinct(passage, sentence), .by = participant),
            by = "participant") |>
  left_join(passage_words |> rename(session = participant) |> compute_session_accuracy() |>
              rename(participant = session, n_accuracy_words = n_words),
            by = "participant") |>
  left_join(survey |> select(participant, any_of(STRUCTURED_SURVEY_FIELDS)), by = "participant") |>
  mutate(n_sentences = replace_na(n_sentences, 0L),
         finished_passages = n_sentences == N_PASSAGE_SENTENCES,
         kept = n_runs == 1 & finished_passages & !is.na(accuracy) & accuracy >= ACCURACY_THRESHOLD) |>
  arrange(participant)

# --- Write -----------------------------------------------------------------------------
write_csv(key, KEY_PATH)
write_csv(survey |> select(participant, any_of(FREE_TEXT_FIELDS)), FEEDBACK_PATH)
write_csv(maze_words, file.path(ADULT_DATA_DIR, "maze.csv"))
write_csv(participants, file.path(ADULT_DATA_DIR, "participants.csv"))

# --- Summary ---------------------------------------------------------------------------
cat("\nParticipants:", nrow(participants),
    "| did it more than once (left out):", length(repeat_participants),
    "| reached the survey:", sum(participants$reached_survey, na.rm = TRUE),
    "| read all", N_PASSAGE_SENTENCES, "sentences:", sum(participants$finished_passages),
    "| kept (finished, accuracy >=", ACCURACY_THRESHOLD, "):", sum(participants$kept), "\n")
cat("Experiment version(s):", str_flatten_comma(unique(na.omit(participants$experiment_version))), "\n\n")
print(participants |> select(participant, n_runs, n_sentences, accuracy, minutes, kept), n = Inf)
cat("\nMinutes, finishers: median", round(median(participants$minutes[participants$finished_passages]), 1),
    "| range", str_flatten(round(range(participants$minutes[participants$finished_passages]), 1), " - "), "\n")
