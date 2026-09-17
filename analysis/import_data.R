library(jsonlite)
library(purrr)
library(readr)
library(tools)

# Parses a CHS/Lookit "all-responses" JSON export into three analysis-ready
# CSVs -- word-level maze data, participant demographics, and exit-survey
# answers -- written to out_dir, and returns them as a list of tibbles.
# Uses parse_maze_trials()/parse_demographics()/parse_exit_survey() from
# parse_responses.R, so source that first. Call from an R session or script,
# from the project root:
#   source("analysis/parse_responses.R")
#   source("analysis/import_data.R")
#   result <- import_data("data/08-14-2026_all-responses.json")
import_data <- function(input_path, out_dir = "data") {
  if (!file.exists(input_path)) {
    stop("Input file not found: ", input_path)
  }

  responses <- fromJSON(input_path, simplifyVector = FALSE)
  stopifnot(
    "Expected the JSON export to be a list of per-participant response objects, each with response/child/exp_data fields" =
      is.list(responses) && length(responses) > 0 &&
        all(map_lgl(responses, function(entry) {
          is.list(entry) && all(c("response", "child", "exp_data") %in% names(entry))
        }))
  )

  maze_data <- map_dfr(responses, parse_maze_trials)
  demographics <- map_dfr(responses, parse_demographics)
  exit_survey <- map_dfr(responses, parse_exit_survey)

  stopifnot(
    "Parsed zero demographics rows from a non-empty export -- check the input shape" =
      nrow(demographics) > 0
  )

  stem <- file_path_sans_ext(basename(input_path))
  write_csv(maze_data, file.path(out_dir, paste0(stem, "_maze-data.csv")))
  write_csv(demographics, file.path(out_dir, paste0(stem, "_demographics.csv")))
  write_csv(exit_survey, file.path(out_dir, paste0(stem, "_exit-survey.csv")))

  message(
    "Wrote ", nrow(maze_data), " maze-data rows, ",
    nrow(demographics), " demographics rows, ",
    nrow(exit_survey), " exit-survey rows from ",
    length(responses), " responses."
  )

  invisible(list(maze_data = maze_data, demographics = demographics, exit_survey = exit_survey))
}
