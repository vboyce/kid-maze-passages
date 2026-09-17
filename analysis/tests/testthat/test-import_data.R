library(testthat)
library(jsonlite)
library(withr)

source(testthat::test_path("..", "..", "parse_responses.R"))
source(testthat::test_path("..", "..", "import_data.R"))

# One well-formed response object, matching the shape of a real CHS export
# element (response/consent/study/participant/child/exp_data).
make_response <- function(id) {
  list(
    response = list(
      id = id, uuid = paste0("uuid-", id), date_created = "2026-08-11 20:25:27+00:00",
      completed = TRUE, withdrawn = FALSE, is_preview = FALSE
    ),
    consent = list(ruling = "accepted"),
    study = list(uuid = "study-uuid"),
    participant = list(hashed_id = paste0("participant-", id)),
    child = list(
      hashed_id = paste0("child-", id), age_rounded = "3990", gender = "m",
      age_at_birth = "40 or more weeks", language_list = "en"
    ),
    exp_data = list(
      list(
        trial_type = "maze", trial_index = 5,
        rt = list(100, 200), cumrt = list(100, 300), order = list(0, 1),
        words = list("The", "cat."), correct = list(1, 1), distractors = list("---", "dog.")
      ),
      list(
        trial_type = "survey-text", trial_index = 6,
        response = list(Q0 = "no")
      )
    )
  )
}

read_csv_lines <- function(path) {
  readLines(path)
}

test_that("a well-formed export produces three CSVs and returns the parsed tibbles", {
  input_path <- file.path(withr::local_tempdir(), "responses.json")
  out_dir <- withr::local_tempdir()
  write_json(list(make_response("1001"), make_response("1002")), input_path, auto_unbox = TRUE)

  result <- import_data(input_path, out_dir)

  expect_setequal(names(result), c("maze_data", "demographics", "exit_survey"))
  expect_equal(nrow(result$maze_data), 4) # 2 words * 2 responses
  expect_equal(nrow(result$demographics), 2)
  expect_equal(nrow(result$exit_survey), 2) # 1 question * 2 responses

  maze_csv <- read_csv_lines(file.path(out_dir, "responses_maze-data.csv"))
  demographics_csv <- read_csv_lines(file.path(out_dir, "responses_demographics.csv"))
  exit_survey_csv <- read_csv_lines(file.path(out_dir, "responses_exit-survey.csv"))

  expect_equal(length(maze_csv), 1 + 2 * 2) # header + 2 words * 2 responses
  expect_equal(length(demographics_csv), 1 + 2) # header + 2 responses
  expect_equal(length(exit_survey_csv), 1 + 2) # header + 1 question * 2 responses
  expect_equal(
    demographics_csv[1],
    "response_id,response_uuid,date_created,completed,withdrawn,is_preview,child_hashed_id,age_rounded,gender,age_at_birth,language_list"
  )
})

test_that("an export that is a single response object (not a list of them) fails loudly instead of writing empty CSVs", {
  input_path <- file.path(withr::local_tempdir(), "responses.json")
  out_dir <- withr::local_tempdir()
  write_json(make_response("1001"), input_path, auto_unbox = TRUE)

  expect_error(import_data(input_path, out_dir))
  expect_false(file.exists(file.path(out_dir, "responses_maze-data.csv")))
})

test_that("a nonexistent input path fails loudly", {
  out_dir <- withr::local_tempdir()

  expect_error(import_data("/no/such/file.json", out_dir), "not found")
})
