# Import the CHS "all-responses" JSON export and write de-identified CSVs.
#
# Run from anywhere in the project:  Rscript analysis/data_prep/import_data.R
# To import a new export, change EXPORT_FILE below.
#
# Files in data/ (gitignored -- identifiable, never share):
#   raw/EXPORT_FILE            -- the CHS export (input)
#   hand-coded/participant_key.csv -- our session/child/family IDs <-> CHS IDs.
#       Persistent: each run keeps existing IDs and only adds new sessions, so
#       IDs don't change when the export is re-downloaded. Keeps CHS's
#       response_id/uuid so a later export with global IDs can be joined on.
#   hand-coded/demographic_coding.csv -- hand-coded conditions/languages and parent
#       feedback categories (input, maintained by hand; see "Hand-coded
#       demographics and feedback" below)
#   generated/feedback.csv     -- children's exit survey + parent feedback and
#       its hand-coded categories, per session, without study data (output)
# Files in data/expt1/ (de-identified, safe to share):
#   sessions.csv, maze.csv, exit_survey.csv,
#   parent_feedback.csv (hand-coded categories only, no raw parent text),
#   passages.csv (the two stories, one row per word, from
#   experiment/expt1/src/passages.js),
#   collection_date_range.csv (first and last session date, one row)
#
# Identifiable information in the raw export, and what happens to it:
#   - child birthdate (CHS exit survey `birthDate`)       -> dropped
#   - session timestamp (response `date_created`)         -> dropped (with age,
#       it gives the birthdate); used only to order sessions and for the
#       data-collection date range
#   - CHS IDs (response id/uuid, child & family hashed_id) -> replaced by
#       session / child / family IDs via participant_key.csv
#   - parent free-text feedback (`parent_feedback`), child `condition_list`,
#     and the parent's free-text `additional_information` about the child
#       -> raw text only in data/; data/expt1/ gets the hand-coded
#          `conditions` and `languages` columns instead
#   - gestational age (`age_at_birth`)                     -> dropped
#   - consent comment (researcher's note)                 -> only the
#       `no_child_visible` flag is kept
#   - camera/mic device hashes, consent arbiter's name     -> dropped

library(tidyverse)
library(jsonlite)
library(here)

EXPORT_FILE <- "10-13-2026-all-responses.json"

raw_path <- here("data", "identifiable", "expt1", "raw", EXPORT_FILE)
key_path <- here("data", "identifiable", "expt1", "hand-coded", "participant_key.csv")
coding_path <- here("data", "identifiable", "expt1", "hand-coded", "demographic_coding.csv")
coding_todo_path <- here("data", "identifiable", "expt1", "hand-coded", "demographic_coding_TODO.csv")
feedback_path <- here("data", "identifiable", "expt1", "generated", "feedback.csv")
clean_dir <- here("data", "expt1")
passages_js_path <- here("experiment", "expt1", "src", "passages.js")

N_PRACTICE_TRIALS <- 3
N_PASSAGE_TRIALS <- 49 # 25 dino + 24 whale sentences

raw <- read_json(raw_path)
message("Read ", length(raw), " responses from ", EXPORT_FILE)

# ---- Responses --------------------------------------------------------------

responses <- tibble(entry = raw) |>
  hoist(entry,
    response_id = c("response", "id"),
    response_uuid = c("response", "uuid"),
    date_created = c("response", "date_created"),
    completed = c("response", "completed"),
    withdrawn = c("response", "withdrawn"),
    is_preview = c("response", "is_preview"),
    is_tallied = c("response", "is_tallied"),
    parent_feedback = c("response", "parent_feedback"),
    consent_ruling = c("consent", "ruling"),
    consent_comment = c("consent", "comment"),
    family_hashed_id = c("participant", "hashed_id"),
    child_hashed_id = c("child", "hashed_id"),
    age_days = c("child", "age_rounded"),
    gender = c("child", "gender"),
    language_list = c("child", "language_list"),
    condition_list = c("child", "condition_list"),
    additional_information = c("child", "additional_information"),
    exp_data = "exp_data",
    # free-text fields are all-null in some exports; keep them character
    .transform = list(age_days = as.integer, parent_feedback = as.character,
                      consent_comment = as.character)
  ) |>
  select(-entry) |>
  mutate(across(c(parent_feedback, consent_comment), ~ replace_na(.x, "")))

stopifnot(
  !anyNA(responses),
  !anyDuplicated(responses$response_id),
  !any(responses$is_preview)
)

# Researchers note in the consent comment when the child can't be seen in the
# consent video, in varying wordings: "no child visible", "child not visible",
# "child of target age not visible", "no child of correct age obviously
# visible?". Comments saying a child *is* visible ("children visible in
# background", "child mostly visible ...") don't match.
NO_CHILD_VISIBLE_PATTERN <- regex("no child|child(ren)? (of [a-z ]+ )?not visible",
                                  ignore_case = TRUE)
responses <- responses |>
  mutate(no_child_visible = str_detect(consent_comment, NO_CHILD_VISIBLE_PATTERN))
# Other comments (restarts, audio problems, ...) aren't coded yet; list them on
# every run so they aren't forgotten.
other_comments <- responses |> filter(consent_comment != "", !no_child_visible)
if (nrow(other_comments) > 0) {
  warning(nrow(other_comments), " consent comment(s) not about child visibility, not coded:\n",
          paste0("  response ", other_comments$response_id, ": ",
                 other_comments$consent_comment, collapse = "\n"))
}

# ---- Persistent IDs ---------------------------------------------------------

next_ids <- function(prefix, existing, n) {
  start <- if (length(existing) == 0) 0 else max(parse_number(existing))
  sprintf("%s%03d", prefix, start + seq_len(n))
}

old_key <- if (file.exists(key_path)) {
  read_csv(key_path, col_types = cols(.default = col_character()))
} else {
  tibble(session = character(), child = character(), family = character(),
         response_id = character(), response_uuid = character(),
         child_hashed_id = character(), family_hashed_id = character(),
         date_created = character())
}

# Sessions in the key must still be in the export, with the same CHS IDs;
# otherwise the key and the export disagree and IDs could be misassigned.
key_check <- old_key |>
  left_join(responses |> select(response_id, uuid_now = response_uuid,
                                child_now = child_hashed_id, family_now = family_hashed_id),
            by = "response_id")
missing_from_export <- key_check |> filter(is.na(uuid_now))
if (nrow(missing_from_export) > 0) {
  stop("Sessions in participant_key.csv are missing from the export: ",
       paste(missing_from_export$session, collapse = ", "))
}
stopifnot(
  all(key_check$uuid_now == key_check$response_uuid),
  all(key_check$child_now == key_check$child_hashed_id),
  all(key_check$family_now == key_check$family_hashed_id)
)

new_sessions <- responses |>
  anti_join(old_key, by = "response_id") |>
  arrange(date_created) |>
  select(response_id, response_uuid, child_hashed_id, family_hashed_id, date_created)

new_children <- setdiff(unique(new_sessions$child_hashed_id), old_key$child_hashed_id)
new_families <- setdiff(unique(new_sessions$family_hashed_id), old_key$family_hashed_id)
id_lookup_child <- bind_rows(
  distinct(old_key, child_hashed_id, child),
  tibble(child_hashed_id = new_children, child = next_ids("c", old_key$child, length(new_children)))
)
id_lookup_family <- bind_rows(
  distinct(old_key, family_hashed_id, family),
  tibble(family_hashed_id = new_families, family = next_ids("f", old_key$family, length(new_families)))
)

participant_key <- bind_rows(
  old_key,
  new_sessions |>
    mutate(session = next_ids("s", old_key$session, n())) |>
    left_join(id_lookup_child, by = "child_hashed_id") |>
    left_join(id_lookup_family, by = "family_hashed_id")
) |>
  select(session, child, family, response_id, response_uuid,
         child_hashed_id, family_hashed_id, date_created)

stopifnot(
  nrow(participant_key) == nrow(responses),
  !anyNA(participant_key),
  !anyDuplicated(participant_key$session),
  # each child belongs to exactly one family
  nrow(distinct(participant_key, child, family)) == n_distinct(participant_key$child)
)
message("Assigned IDs to ", nrow(new_sessions), " new session(s); ",
        nrow(old_key), " session(s) kept their existing IDs.")

responses <- responses |>
  left_join(participant_key |> select(response_id, session, child, family), by = "response_id")

# ---- Trials (all exp_data entries, one row per trial) -----------------------

trials <- responses |>
  select(session, exp_data) |>
  unnest_longer(exp_data) |>
  hoist(exp_data, "trial_type", "trial_index", "time_elapsed",
        .transform = list(trial_index = as.integer, time_elapsed = as.numeric))
stopifnot(!anyNA(trials$time_elapsed))

# ---- Maze: one row per word -------------------------------------------------

maze_trials <- trials |>
  filter(trial_type == "maze") |>
  hoist(exp_data, "passage", "sentence", "words", "distractors", "order", "correct", "rt", "cumrt") |>
  select(-exp_data, -trial_type)

# A maze trial with no words was aborted before the first word was shown
# (the participant left mid-trial).
aborted <- maze_trials |> filter(map_lgl(words, is.null))
message("Dropping ", nrow(aborted), " aborted maze trial(s) with no word data: ",
        paste(aborted$session, aborted$trial_index, sep = " trial ", collapse = "; "))

maze <- maze_trials |>
  filter(!map_lgl(words, is.null)) |>
  # Practice trials have no passage/sentence field (hoist() makes these NA).
  mutate(is_practice = is.na(passage)) |>
  # unnest_longer() on several columns errors if their lengths differ.
  unnest_longer(c(words, distractors, order, correct, rt, cumrt), indices_include = FALSE) |>
  mutate(across(c(passage, sentence, order, correct, rt, cumrt), as.integer)) |>
  group_by(session, trial_index) |>
  mutate(word_position = row_number()) |>
  ungroup() |>
  select(session, trial_index, is_practice, passage, sentence, word_position,
         word = words, distractor = distractors, order, correct, rt, cumrt)

stopifnot(
  !anyNA(select(maze, -passage, -sentence)),
  all(is.na(maze$sentence) == maze$is_practice),
  all(maze$passage %in% c(1L, 2L, NA)),
  all(maze$correct %in% c(0L, 1L)),
  all(maze$order %in% c(0L, 1L)),
  all(maze$cumrt >= maze$rt)
)

# ---- Passages: the two stories, one row per word ----------------------------

# passages.js is generated by build_stimuli.py: a `topic: "..."` line per
# story, then one JSON object per sentence on its own line.
passages <- tibble(line = read_lines(passages_js_path)) |>
  mutate(topic = str_match(line, '^\\s*topic: "([a-z]+)"')[, 2]) |>
  fill(topic) |>
  filter(str_detect(line, '^\\s*\\{"num"')) |>
  mutate(item = map(line, ~ fromJSON(str_remove(.x, ",\\s*$"))),
         sentence = map_int(item, "num"),
         word = str_split(map_chr(item, "sent"), " "),
         distractor = str_split(map_chr(item, "distractor"), " ")) |>
  select(topic, sentence, word, distractor)
stopifnot(
  "passages.js: expected 2 stories" = n_distinct(passages$topic) == 2,
  "passages.js: expected N_PASSAGE_TRIALS sentences" = nrow(passages) == N_PASSAGE_TRIALS,
  "passages.js: word and distractor counts differ" =
    all(lengths(passages$word) == lengths(passages$distractor))
)
passages <- passages |>
  unnest_longer(c(word, distractor), indices_include = FALSE) |>
  mutate(word_position = row_number(), .by = c(topic, sentence)) |>
  relocate(word_position, .after = sentence)

# `passage` is the presentation position (1 or 2), not the story; recover the
# story by matching each trial's words and distractors against passages.js.
trial_topics <- maze |>
  filter(!is_practice) |>
  inner_join(passages, by = c("sentence", "word_position"), suffix = c("", "_stim"),
             relationship = "many-to-many") |>
  summarize(n_words = n(), all_match = all(word == word_stim & distractor == distractor_stim),
            .by = c(session, trial_index, topic)) |>
  left_join(maze |> count(session, trial_index, name = "n_trial_words"),
            by = c("session", "trial_index")) |>
  filter(all_match, n_words == n_trial_words)
unmatched <- maze |>
  filter(!is_practice) |>
  distinct(session, trial_index) |>
  anti_join(trial_topics, by = c("session", "trial_index"))
if (nrow(unmatched) > 0) {
  stop("Maze trials whose words don't match a story in passages.js: ",
       paste(unmatched$session, unmatched$trial_index, sep = " trial ", collapse = "; "))
}
stopifnot("a maze trial matches both stories" =
            !anyDuplicated(select(trial_topics, session, trial_index)))
maze <- maze |>
  left_join(trial_topics |> select(session, trial_index, topic), by = c("session", "trial_index")) |>
  relocate(topic, .after = passage)
positions_per_story <- maze |>
  filter(!is_practice) |>
  distinct(session, passage, topic) |>
  count(session, passage)
stopifnot(
  all(is.na(maze$topic) == maze$is_practice),
  "a presentation position holds more than one story in a session" =
    all(positions_per_story$n == 1)
)

trial_counts <- maze |>
  distinct(session, trial_index, is_practice) |>
  summarize(n_practice = sum(is_practice), n_passage = sum(!is_practice), .by = session)
stopifnot(
  all(trial_counts$n_practice <= N_PRACTICE_TRIALS),
  all(trial_counts$n_passage <= N_PASSAGE_TRIALS)
)

# ---- Hand-coded demographics and feedback -----------------------------------
#
# parent_feedback, condition_list, and additional_information are free text /
# sensitive, so they are hand-coded into short `conditions` and `languages`
# columns, and parent_feedback into the categories below. Every session with any
# of them needs a row in demographic_coding.csv. If some are missing, this
# writes them (pre-filled from CHS's fields) to demographic_coding_TODO.csv and
# stops: check/edit those rows, append them to demographic_coding.csv, and
# re-run. Sessions without such text use CHS's language_list and no conditions.

# Parent feedback categories: "x" if the feedback says so, else blank.
FEEDBACK_FLAGS <- c("study_notes_positive", "confusing", "boring", "too_long", "too_cheap")
# Plus `technical`: a short free-text note on any technical problem or
# suggestion about the controls, blank if none.
CODING_COLUMNS <- c("response_id", "parent_feedback", "condition_list", "additional_information",
                    "language_list", "conditions", "languages", FEEDBACK_FLAGS, "technical")

needs_coding <- responses |>
  filter(parent_feedback != "" | condition_list != "" | additional_information != "") |>
  select(response_id, parent_feedback, condition_list, additional_information, language_list)

coding <- if (file.exists(coding_path)) {
  # trim_ws = FALSE: the raw text is compared verbatim to the export below
  read_csv(coding_path, col_types = cols(.default = col_character()), na = character(),
           trim_ws = FALSE)
} else {
  as_tibble(set_names(rep(list(character()), length(CODING_COLUMNS)), CODING_COLUMNS))
}

stopifnot(
  "demographic_coding.csv has unexpected columns" = identical(names(coding), CODING_COLUMNS),
  !anyDuplicated(coding$response_id),
  "feedback category columns must be \"x\" or blank" =
    all(as.matrix(coding[FEEDBACK_FLAGS]) %in% c("x", ""))
)
bad_conditions <- coding |> filter(conditions != str_to_lower(conditions))
if (nrow(bad_conditions) > 0) {
  stop("Conditions must be lowercase codes; not for response(s) ",
       paste(bad_conditions$response_id, collapse = ", "))
}

uncoded <- needs_coding |> anti_join(coding, by = "response_id")
if (nrow(uncoded) > 0) {
  uncoded |>
    mutate(conditions = condition_list, languages = language_list,
           across(all_of(c(FEEDBACK_FLAGS, "technical")), ~ "")) |>
    write_csv(coding_todo_path, na = "")
  stop(nrow(uncoded), " session(s) need hand-coding. Pre-filled rows written to ",
       coding_todo_path, " -- check them, append to ", coding_path, ", and re-run.")
}

# The raw text in the coding file must match the export, so a coded row can't
# silently refer to the wrong session or to text that has since changed.
coding_check <- coding |>
  inner_join(responses, by = "response_id", suffix = c("_coded", "_export"))
stopifnot("demographic_coding.csv has response_ids not in the export" =
            nrow(coding_check) == nrow(coding))
coding_mismatch <- coding_check |>
  filter(parent_feedback_coded != parent_feedback_export |
           condition_list_coded != condition_list_export |
           additional_information_coded != additional_information_export |
           language_list_coded != language_list_export)
if (nrow(coding_mismatch) > 0) {
  stop("Raw text in demographic_coding.csv no longer matches the export for response(s) ",
       paste(coding_mismatch$response_id, collapse = ", "), " -- re-check their coding.")
}

# ---- Sessions: one row per session, with history flags ----------------------

# Time from the start of the experiment to the last recorded trial (including
# breaks and pauses; up to where the child stopped if they didn't finish).
session_durations <- trials |>
  summarize(session_minutes = max(time_elapsed) / 60000, .by = session)

sessions <- responses |>
  left_join(session_durations, by = "session") |>
  left_join(coding |> select(response_id, conditions, languages), by = "response_id") |>
  left_join(trial_counts |> select(session, n_passage), by = "session") |>
  mutate(
    languages = coalesce(languages, language_list),
    conditions = replace_na(conditions, ""),
    n_passage = replace_na(n_passage, 0L),
    finished_reading = n_passage == N_PASSAGE_TRIALS,
    # age_days is CHS's age_rounded, in steps of 30 days, so age_months is
    # accurate to about +-1 month
    age_months = round(age_days / (365.25 / 12))
  ) |>
  arrange(child, date_created) |>
  mutate(
    session_number = row_number(),
    is_first_session = session_number == 1,
    # "previously" = in an earlier session of this study
    completed_previously = lag(cumsum(completed) > 0, default = FALSE),
    finished_reading_previously = lag(cumsum(finished_reading) > 0, default = FALSE),
    .by = child
  ) |>
  arrange(session)

# CHS computes the child's exact age in whole years at assent; check age_months
# is within it, allowing 1 month for the rounding of age_rounded.
# (child_age_years is missing if the session ended during assent.)
assent_ages <- trials |>
  filter(trial_type == "assent-video") |>
  hoist(exp_data, "child_age_years") |>
  filter(!is.na(child_age_years)) |>
  inner_join(sessions, by = "session")
stopifnot(
  "age_months disagrees with CHS's child_age_years by more than 1 month" =
    all(assent_ages$age_months >= 12 * assent_ages$child_age_years - 1 &
          assent_ages$age_months <= 12 * (assent_ages$child_age_years + 1))
)

sessions_clean <- sessions |>
  select(session, child, family, session_number, is_first_session,
         completed, completed_previously, finished_reading, finished_reading_previously,
         n_passage_sentences = n_passage, withdrawn, is_tallied, consent_ruling, no_child_visible,
         session_minutes, age_days, age_months, gender, languages, conditions)

stopifnot(nrow(sessions_clean) == nrow(responses), !anyNA(sessions_clean))

# ---- Exit survey (children's answers; one row per session) ------------------

# Question order is from experiment/expt1/src/survey.js.
EXIT_QUESTIONS <- c(
  Q0 = "confusing",      # Was there anything confusing or tricky?
  Q1 = "length",         # How was the length of the study? One longer topic or more shorter topics?
  Q2 = "future_topics",  # What topics would you like to read about in a future study?
  Q3 = "improvements",   # Is there anything that would make this study better or more fun?
  Q4 = "other_comments"  # Any other comments?
)

exit_survey <- trials |>
  filter(trial_type == "survey-text") |>
  hoist(exp_data, "response") |>
  unnest_wider(response) |>
  select(session, all_of(names(EXIT_QUESTIONS))) |>
  rename_with(~ EXIT_QUESTIONS[.x], all_of(names(EXIT_QUESTIONS)))

stopifnot(!anyDuplicated(exit_survey$session))

# Families' feedback, separate from the study data: every session that left
# either kind of feedback, with the hand-coded parent feedback categories
# (parent_* columns: TRUE/FALSE flags and the `technical` note; blank if there
# was no parent feedback). Contains raw
# parent text, so it stays in data/.
parent_feedback_coded <- sessions |>
  filter(parent_feedback != "") |>
  select(session, response_id, parent_feedback) |>
  inner_join(coding |> select(response_id, all_of(FEEDBACK_FLAGS), technical), by = "response_id") |>
  mutate(across(all_of(FEEDBACK_FLAGS), ~ .x == "x")) |>
  select(-response_id) |>
  # prefix, since the exit survey also has e.g. a `confusing` column
  rename_with(~ paste0("parent_", .x), all_of(c(FEEDBACK_FLAGS, "technical")))
stopifnot(nrow(parent_feedback_coded) == sum(sessions$parent_feedback != ""))
parent_feedback_clean <- parent_feedback_coded |> select(-parent_feedback)

feedback <- parent_feedback_coded |>
  full_join(exit_survey, by = "session") |>
  mutate(parent_feedback = replace_na(parent_feedback, "")) |>
  filter(parent_feedback != "" | if_any(all_of(unname(EXIT_QUESTIONS)), ~ !is.na(.x) & .x != "")) |>
  arrange(session)

# Session dates are identifying (with age, they give a birthdate), so only the
# range goes to data/expt1/, for reports to cite.
session_dates <- as_date(ymd_hms(participant_key$date_created))
stopifnot(!anyNA(session_dates))
collection_date_range <- tibble(first_session_date = min(session_dates),
                                last_session_date = max(session_dates),
                                sessions = length(session_dates))

# ---- Write ------------------------------------------------------------------

dir.create(clean_dir, showWarnings = FALSE)
write_csv(participant_key, key_path)
write_csv(feedback, feedback_path, na = "")
write_csv(sessions_clean, file.path(clean_dir, "sessions.csv"))
write_csv(maze, file.path(clean_dir, "maze.csv"))
write_csv(passages, file.path(clean_dir, "passages.csv"))
write_csv(exit_survey, file.path(clean_dir, "exit_survey.csv"), na = "")
write_csv(parent_feedback_clean, file.path(clean_dir, "parent_feedback.csv"), na = "")
write_csv(collection_date_range, file.path(clean_dir, "collection_date_range.csv"))

message("Wrote ", nrow(sessions_clean), " sessions (", n_distinct(sessions_clean$child),
        " children), ", nrow(maze), " maze words, ", nrow(exit_survey), " exit surveys, ",
        nrow(parent_feedback_clean), " coded parent feedbacks to ",
        clean_dir, "; ", nrow(feedback), " feedback rows to ", feedback_path)
