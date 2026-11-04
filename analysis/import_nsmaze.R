# Imports the adult Natural Stories Maze data (Boyce & Levy 2023, "A-maze of
# Natural Stories", Glossa Psycholinguistics, doi:10.5070/G6011190) for
# comparison with the kids, and writes data_clean/nsmaze_maze.csv.
#
#   Rscript analysis/import_nsmaze.R
#
# Source: Data/cleaned.rds in github.com/vboyce/natural-stories-maze, at the
# pinned commit below. It has one row per Maze selection, in presentation order
# within each participant. Each of the 100 participants read one of the 10
# Natural Stories, after a practice passage. Unlike the kids' task, a mistake
# didn't have to be corrected: the participant moved on to the next word.
#
# Output: one row per passage word (practice dropped), with
#   subject, story, sentence (number of the sentence within the story as that
#   participant read it, from 1), word_num (position in the sentence; 0 is the
#   first word, which was paired with "x-x-x"), correct (1 if selected
#   correctly), rt (ms).

library(tidyverse)
library(here)

NSMAZE_COMMIT <- "3e7120d1a8859fe540aae1002fdb6867ca8fdb1d"
NSMAZE_URL <- str_c("https://raw.githubusercontent.com/vboyce/natural-stories-maze/",
                    NSMAZE_COMMIT, "/Data/cleaned.rds")
N_SUBJECTS <- 100

download_path <- tempfile(fileext = ".rds")
download.file(NSMAZE_URL, download_path, mode = "wb", quiet = TRUE)
raw <- readRDS(download_path)

nsmaze <- raw |>
  filter(type != "practice") |>
  mutate(subject = as.integer(as.character(subject)),
         story = as.integer(str_remove(type, "^critical")),
         # rows are in presentation order, so a new sentence starts where the text changes
         sentence = cumsum(sentence != lag(sentence, default = "")),
         .by = subject) |>
  transmute(subject, story, sentence, word_num, word,
            correct = as.integer(correct == "yes"), rt)

stopifnot(
  n_distinct(nsmaze$subject) == N_SUBJECTS,
  !anyNA(select(nsmaze, -word)),
  all(raw$correct %in% c("yes", "no")),
  # one story per participant
  nrow(distinct(nsmaze, subject, story)) == N_SUBJECTS,
  # each sentence is one contiguous run that starts at word_num 0
  all(nsmaze |> filter(sentence != lag(sentence, default = 0L), .by = subject) |> pull(word_num) == 0),
  nsmaze |> summarise(ok = n_distinct(word_num) == n(), .by = c(subject, sentence)) |> pull(ok) |> all()
)

write_csv(nsmaze, here("data_clean", "nsmaze_maze.csv"))
message("Wrote ", nrow(nsmaze), " words from ", n_distinct(nsmaze$subject),
        " participants to data_clean/nsmaze_maze.csv")

# The story texts, in the format of data_clean/passages.csv, for
# analysis/gpt2_word_predictors.py. Every reader of a story saw the same words.
nsmaze_passages <- nsmaze |>
  distinct(topic = story, sentence, word_position = word_num + 1L, word) |>
  arrange(topic, sentence, word_position)
stopifnot(!anyDuplicated(select(nsmaze_passages, topic, sentence, word_position)))
write_csv(nsmaze_passages, here("data_clean", "nsmaze_passages.csv"))
message("Wrote ", nrow(nsmaze_passages), " words of ", n_distinct(nsmaze_passages$topic),
        " stories to data_clean/nsmaze_passages.csv")
