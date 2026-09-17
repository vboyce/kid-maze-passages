library(testthat)
library(tibble)

source(testthat::test_path("..", "..", "parse_responses.R"))

# A minimal fixture mimicking one element of the CHS/Lookit exp_data export:
# one practice maze trial (no passage/sentence), one real maze trial,
# one incomplete maze trial (aborted mid-trial, no word arrays), and the
# two exit-survey trial types.
make_fixture_entry <- function() {
  list(
    response = list(
      id = "1001",
      uuid = "uuid-1001",
      date_created = "2026-08-11 20:25:27+00:00",
      completed = TRUE,
      withdrawn = FALSE,
      is_preview = FALSE
    ),
    child = list(
      hashed_id = "child1",
      age_rounded = "3990",
      gender = "m",
      age_at_birth = "40 or more weeks",
      language_list = "en"
    ),
    exp_data = list(
      list(
        trial_type = "maze",
        trial_index = 5,
        rt = list(100, 200),
        cumrt = list(100, 300),
        order = list(0, 1),
        words = list("The", "cat."),
        correct = list(1, 1),
        distractors = list("---", "dog.")
      ),
      list(
        trial_type = "maze",
        trial_index = 14,
        passage = 1,
        sentence = 1,
        rt = list(300, 150),
        cumrt = list(300, 450),
        order = list(1, 0),
        words = list("Rex", "roars."),
        correct = list(1, 0),
        distractors = list("---", "jumps.")
      ),
      list(
        trial_type = "maze",
        trial_index = 23,
        passage = 1,
        sentence = 7
        # no rt/words/etc: trial was aborted before any word was shown
      ),
      list(
        trial_type = "survey-text",
        trial_index = 90,
        response = list(Q0 = "no", Q1 = "shorter")
      ),
      list(
        trial_type = "survey",
        trial_index = 91,
        response = list(feedback = "none", birthDate = "2015-09-18", useOfMedia = "private", withdrawal = FALSE)
      )
    )
  )
}

test_that("parse_maze_trials returns one row per word, marking practice trials", {
  entry <- make_fixture_entry()
  out <- parse_maze_trials(entry)

  expect_equal(nrow(out), 4)
  expect_setequal(
    names(out),
    c("response_id", "trial_index", "is_practice", "passage", "sentence",
      "word_position", "word", "distractor", "order", "correct", "rt", "cumrt")
  )

  practice_rows <- out[out$trial_index == 5, ]
  expect_true(all(practice_rows$is_practice))
  expect_true(all(is.na(practice_rows$passage)))

  real_rows <- out[out$trial_index == 14, ]
  expect_false(any(real_rows$is_practice))
  expect_equal(real_rows$passage, c(1, 1))
  expect_equal(real_rows$word, c("Rex", "roars."))
  expect_equal(real_rows$word_position, c(1, 2))
})

test_that("parse_maze_trials skips maze trials aborted before any word was shown", {
  entry <- make_fixture_entry()
  out <- parse_maze_trials(entry)

  expect_false(23 %in% out$trial_index)
})

test_that("parse_maze_trials tags every row with the response id", {
  entry <- make_fixture_entry()
  out <- parse_maze_trials(entry)

  expect_true(all(out$response_id == "1001"))
})

test_that("parse_demographics returns exactly one row with response and child fields", {
  entry <- make_fixture_entry()
  out <- parse_demographics(entry)

  expect_equal(nrow(out), 1)
  expect_equal(out$response_id, "1001")
  expect_equal(out$child_hashed_id, "child1")
  expect_equal(out$age_rounded, "3990")
  expect_equal(out$gender, "m")
  expect_equal(out$completed, TRUE)
  expect_equal(out$withdrawn, FALSE)
  expect_equal(out$is_preview, FALSE)
  expect_setequal(
    names(out),
    c("response_id", "response_uuid", "date_created", "completed", "withdrawn",
      "is_preview", "child_hashed_id", "age_rounded", "gender", "age_at_birth",
      "language_list")
  )
})

test_that("parse_demographics fails loudly when a demographic field is missing", {
  entry <- make_fixture_entry()
  # Assigning NULL via `$<-` would remove the list element; jsonlite instead
  # parses a JSON export missing a field the same way, so rebuild directly.
  entry$child <- list(
    hashed_id = "child1", age_rounded = "3990", gender = "m",
    age_at_birth = "40 or more weeks", language_list = NULL
  )

  expect_error(parse_demographics(entry), "language_list")
})

test_that("parse_demographics fails loudly when a demographic field is not a single value", {
  entry <- make_fixture_entry()
  entry$child$language_list <- list("en", "es")

  expect_error(parse_demographics(entry), "language_list")
})

test_that("parse_demographics fails loudly when a demographic field is a length-one list rather than a scalar", {
  entry <- make_fixture_entry()
  # This is the shape jsonlite produces for `"language_list": ["en"]` under
  # simplifyVector = FALSE -- a length-1 *list*, not a scalar. A length-only
  # check (`length(x) == 1`) would wrongly accept this and silently write it
  # as an empty cell via write_csv's handling of list-columns.
  entry$child$language_list <- list("en")

  expect_error(parse_demographics(entry), "language_list")
})

test_that("parse_exit_survey returns one row per question, across both survey trial types", {
  entry <- make_fixture_entry()
  out <- parse_exit_survey(entry)

  expect_equal(nrow(out), 6)
  expect_true(all(out$response_id == "1001"))
  expect_setequal(out$question, c("Q0", "Q1", "feedback", "birthDate", "useOfMedia", "withdrawal"))

  q1_row <- out[out$question == "Q1", ]
  expect_equal(q1_row$answer, "shorter")
})

test_that("parse_exit_survey keeps a row for questions with a null answer", {
  entry <- make_fixture_entry()
  # Assigning NULL via `$<-` would remove the list element; jsonlite instead
  # parses a JSON `null` into a genuine NULL value that keeps its name, so
  # rebuild the response list directly to reproduce that.
  entry$exp_data[[5]]$response <- list(
    feedback = NULL, birthDate = "2015-09-18", useOfMedia = "private", withdrawal = FALSE
  )

  out <- parse_exit_survey(entry)

  expect_equal(nrow(out), 6)
  feedback_row <- out[out$question == "feedback", ]
  expect_equal(nrow(feedback_row), 1)
  expect_true(is.na(feedback_row$answer))
})

test_that("parse_exit_survey keeps its column schema when the session ended before the exit survey", {
  entry <- make_fixture_entry()
  entry$exp_data <- entry$exp_data[1:3]

  out <- parse_exit_survey(entry)

  expect_equal(nrow(out), 0)
  expect_setequal(names(out), c("response_id", "question", "answer"))
})

test_that("parse_maze_trials keeps its column schema when a response has no maze trials", {
  entry <- make_fixture_entry()
  entry$exp_data <- entry$exp_data[4:5] # the two survey trials only

  out <- parse_maze_trials(entry)

  expect_equal(nrow(out), 0)
  expect_setequal(
    names(out),
    c("response_id", "trial_index", "is_practice", "passage", "sentence",
      "word_position", "word", "distractor", "order", "correct", "rt", "cumrt")
  )
})
