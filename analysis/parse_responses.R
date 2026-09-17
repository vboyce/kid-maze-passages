library(dplyr)
library(purrr)
library(tibble)

# map_dfr() over zero rows returns a columnless 0x0 tibble, which write_csv()
# then writes as a file with no header. Binding these empty, correctly-typed
# prototypes in keeps the CSV's column schema intact even when a response
# contributes no maze trials / no exit-survey answers.
EMPTY_MAZE_TRIALS <- tibble(
  response_id = character(), trial_index = integer(), is_practice = logical(),
  passage = double(), sentence = double(), word_position = integer(),
  word = character(), distractor = character(), order = integer(),
  correct = integer(), rt = integer(), cumrt = integer()
)
EMPTY_EXIT_SURVEY <- tibble(
  response_id = character(), question = character(), answer = character()
)

# One row per word presented in a maze trial. Practice trials (no `passage`/
# `sentence` field in the raw data) are kept but flagged via is_practice.
# Maze trials aborted before any word was shown (no `rt`/`words` etc. in the
# raw data, e.g. the participant left mid-trial) are dropped and reported.
parse_maze_trials <- function(entry) {
  response_id <- entry$response$id
  maze_trials <- keep(entry$exp_data, ~ .x$trial_type == "maze")

  maze_trials <- keep(maze_trials, function(trial) {
    has_words <- !is.null(trial$words) && length(trial$words) > 0
    if (!has_words) {
      message(
        "Skipping maze trial with no word data (response ", response_id,
        ", trial_index ", trial$trial_index, ") -- likely aborted mid-trial."
      )
    }
    has_words
  })

  bind_rows(EMPTY_MAZE_TRIALS, map_dfr(maze_trials, function(trial) {
    is_practice <- is.null(trial$passage)
    tibble(
      response_id = response_id,
      trial_index = trial$trial_index,
      is_practice = is_practice,
      passage = if (is_practice) NA_real_ else trial$passage,
      sentence = if (is_practice) NA_real_ else trial$sentence,
      word_position = seq_along(trial$words),
      word = unlist(trial$words),
      distractor = unlist(trial$distractors),
      order = unlist(trial$order),
      correct = unlist(trial$correct),
      rt = unlist(trial$rt),
      cumrt = unlist(trial$cumrt)
    )
  }))
}

# One row per response, with response-level metadata and child demographics.
# Each field must be present and a single scalar value (not missing, not a
# multi-element array from e.g. a bilingual child's language list) --
# tibble() would otherwise silently drop a missing field from the output, or
# recycle a multi-element field into extra rows for the same response.
parse_demographics <- function(entry) {
  fields <- list(
    response_id = entry$response$id,
    response_uuid = entry$response$uuid,
    date_created = entry$response$date_created,
    completed = entry$response$completed,
    withdrawn = entry$response$withdrawn,
    is_preview = entry$response$is_preview,
    child_hashed_id = entry$child$hashed_id,
    age_rounded = entry$child$age_rounded,
    gender = entry$child$gender,
    age_at_birth = entry$child$age_at_birth,
    language_list = entry$child$language_list
  )
  is_scalar <- map_lgl(fields, ~ is.atomic(.x) && length(.x) == 1L)
  if (!all(is_scalar)) {
    bad_fields <- names(fields)[!is_scalar]
    stop(
      "Demographics field(s) missing or not a single scalar value (response ",
      entry$response$id, "): ", paste(bad_fields, collapse = ", ")
    )
  }
  as_tibble(fields)
}

# One row per exit-survey question, pooling both the survey-text ("exit")
# trial and the CHS survey ("exit") trial, since they carry disjoint sets of
# questions. Returns zero rows if the session ended before either ran.
parse_exit_survey <- function(entry) {
  response_id <- entry$response$id
  exit_trials <- keep(
    entry$exp_data,
    ~ .x$trial_type %in% c("survey-text", "survey")
  )

  bind_rows(EMPTY_EXIT_SURVEY, map_dfr(exit_trials, function(trial) {
    tibble(
      response_id = response_id,
      question = names(trial$response),
      answer = unname(map_chr(trial$response, ~ if (is.null(.x)) NA_character_ else as.character(.x)))
    )
  }))
}
