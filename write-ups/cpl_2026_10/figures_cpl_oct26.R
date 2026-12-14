# Slide figures for the CPL lab meeting talk (Oct 26, 2026), deck "CPL lab meeting Oct 26".
# Each figure answers a "TODO ... plot" note in the draft deck; the slide each is for is in
# the section header. The data steps copy analysis/reports/study1_analysis.Rmd,
# analysis/reports/prereg_models.Rmd and analysis/reports/prereg_goal_d.Rmd (chunk names in comments);
# only the plotting differs: no titles, large Lato text, the deck's purple, slide-sized.
#
# Figures already made elsewhere and not redone here:
#   write-ups/presentation_figures/recruitment_flowchart.R  -> "Who are these children anyway?"
#   write-ups/matter_of_minds_2026_10/figures_oct30.R          -> GAM surprisal curves, kids and adults ("How linear?")
#
# Run from the project root:  Rscript write-ups/cpl_2026_10/figures_cpl_oct26.R
# Writes PNGs to write-ups/cpl_2026_10/figures/.

library(tidyverse)
library(here)
library(posterior)
library(loo)
source(here("analysis", "data_prep", "exclusions.R"))
source(here("analysis", "models", "prereg_bins.R"))

# ---- palettes ----
# Each color has one meaning across all the figures; anything else is black or grey.
# Purple is generic: the data, and the included children (the main sample).
DECK_PURPLE <- "#483D8B"  # the bars in the slide theme
# Adults (NS-Maze).
ADULT_BLUE <- "#2a78d6"   # SERIES_COLOR in the analysis reports
# Stories: ColorBrewer Dark2 green and orange.
STORY_COLORS <- c(dinosaurs = "#1B9E77", whales = "#D95F02")
# Accuracy below 80%: ColorBrewer Dark2 yellow ("not sure") and the dark red of ColorBrewer
# RdBu ("guessing", and all low-accuracy sessions when they aren't split).
NOT_SURE_YELLOW <- "#E6AB02"
LOW_ACCURACY_RED <- "#B2182B"
# Age, younger to older: viridis, stopped at 0.8 so the oldest color isn't a pale yellow.
age_colors <- function(n) viridisLite::viridis(n, end = 0.8)
# Predictability models: ColorBrewer Dark2 magenta (surprisal) and brown (probability).
MODEL_COLORS <- c(surprisal = "#E7298A", probability = "#A6761D")
# Excluded for other reasons, and outside reference results.
EXCLUDED_GREYS <- c("#9a9a9a", "#cfcfcf")
REFERENCE_GREY <- "grey50"
# The content area of a 16:9 slide, below the title, is about 9 x 4.1 in.
FIG_WIDTH <- 9
FIG_HEIGHT <- 4.1
# A narrower figure, for slides with text beside it.
HALF_WIDTH <- 5
FONT <- "Lato"
OUT_DIR <- here("write-ups", "cpl_2026_10", "figures")
dir.create(OUT_DIR, showWarnings = FALSE)

theme_set(theme_minimal(base_size = 18, base_family = FONT) +
            theme(panel.grid.minor = element_blank(), legend.position = "bottom",
                  legend.margin = margin(0, 0, 0, 0), legend.box.spacing = unit(8, "pt"),
                  strip.text = element_text(size = 16)))

save_figure <- function(plot, name, width = FIG_WIDTH, height = FIG_HEIGHT) {
  ggsave(file.path(OUT_DIR, name), plot, width = width, height = height, dpi = 300, bg = "white")
}

# ---- data (study1_analysis.Rmd: setup, accuracy, exclusion-drop-off, analysis-sample) ----
sessions <- read_csv(here("data", "expt1", "sessions.csv"), show_col_types = FALSE)
maze <- read_csv(here("data", "expt1", "maze.csv"), show_col_types = FALSE)
word_predictors <- read_csv(here("analysis", "predictors", "output", "word_predictors.csv"), show_col_types = FALSE)
stopifnot(!anyDuplicated(sessions$session), all(maze$session %in% sessions$session))
# Adults: Natural Stories Maze (Boyce & Levy, 2023), from analysis/data_prep/import_nsmaze.R.
nsmaze <- read_csv(here("data", "nsmaze", "maze.csv"), show_col_types = FALSE)

passage_words <- maze |> filter(!is_practice)
session_accuracy <- compute_session_accuracy(passage_words) |>
  left_join(sessions, by = "session")
exclusion_flags <- compute_exclusion_flags(sessions, session_accuracy)
analysis_sessions <- select_analysis_sessions(exclusion_flags)
analysis_words <- select_analysis_words(passage_words, analysis_sessions)
rt_words <- select_rt_words(analysis_words)

# The first applied reason (in order) that drops each excluded session.
first_reasons <- exclusion_flags |>
  select(session, all_of(names(APPLIED_EXCLUSIONS))) |>
  pivot_longer(-session, names_to = "reason", values_to = "flagged") |>
  filter(flagged) |>
  mutate(reason = factor(reason, levels = names(APPLIED_EXCLUSIONS))) |>
  arrange(reason) |>
  summarize(reason = first(reason), .by = session)
stopifnot(setequal(c(first_reasons$session, analysis_sessions), sessions$session),
          !any(first_reasons$session %in% analysis_sessions))

# Which story each session read first (passage 1).
first_stories <- passage_words |>
  filter(passage == 1) |>
  distinct(session, first_story = topic)
stopifnot(!anyDuplicated(first_stories$session))

# ---- accuracy groups (slides "Did children do the study accurately?") ----
# 0.8 is the pre-registered exclusion threshold. Below it, 0.6-0.8 is "not sure" and
# below 0.6 is "guessing" (the 0.6 cutoff chosen for the talk, 2026-10-23; chance is 0.5).
# Only the colors show the 0.6 cutoff; it gets no line.
GUESSING_BELOW <- 0.6
ACCURACY_GROUP_COLORS <- setNames(
  c(DECK_PURPLE, NOT_SURE_YELLOW, LOW_ACCURACY_RED),
  c(str_c("included (", ACCURACY_THRESHOLD * 100, "%+)"),
    str_c("not sure (", GUESSING_BELOW * 100, "-", ACCURACY_THRESHOLD * 100, "%)"),
    str_c("guessing (under ", GUESSING_BELOW * 100, "%)"))
)
accuracy_group <- function(accuracy) {
  factor(case_when(accuracy >= ACCURACY_THRESHOLD ~ names(ACCURACY_GROUP_COLORS)[1],
                   accuracy >= GUESSING_BELOW ~ names(ACCURACY_GROUP_COLORS)[2],
                   TRUE ~ names(ACCURACY_GROUP_COLORS)[3]),
         levels = names(ACCURACY_GROUP_COLORS))
}

# "All finished": sessions with none of the applied exclusions except low accuracy, i.e.
# they read both stories and aren't repeats (as in figures_oct30.R). So the included
# group is exactly the analysis sample.
NON_ACCURACY_EXCLUSIONS <- setdiff(names(APPLIED_EXCLUSIONS), "low_accuracy")
finished_sessions <- exclusion_flags |>
  filter(if_all(all_of(NON_ACCURACY_EXCLUSIONS), \(flag) !flag)) |>
  pull(session)

# RT is the geometric mean of first selections (correct or not) in the RT range.
session_speed <- passage_words |>
  filter(session %in% finished_sessions, word_position > 1, rt >= MIN_RT, rt <= MAX_RT) |>
  summarize(geometric_mean_rt = exp(mean(log(rt))), .by = session) |>
  inner_join(session_accuracy, by = "session") |>
  mutate(group = accuracy_group(accuracy), age_years = floor(age_months / 12))
stopifnot(setequal(session_speed$session, finished_sessions),
          setequal(session_speed$session[session_speed$accuracy >= ACCURACY_THRESHOLD],
                   analysis_sessions))

# The same for the NS-Maze adults: accuracy and geometric mean RT over all words but the
# first of each sentence (word_num 0, paired with "x-x-x"), first selections in the RT range.
adult_speed <- nsmaze |>
  filter(word_num > 0) |>
  summarize(accuracy = mean(correct),
            geometric_mean_rt = exp(mean(log(rt[rt >= MIN_RT & rt <= MAX_RT]))),
            .by = subject) |>
  mutate(group = accuracy_group(accuracy))
stopifnot(!anyNA(adult_speed))
# One x range for the children's and the adults' plots, so they can be compared.
SPEED_RANGE <- range(c(session_speed$geometric_mean_rt, adult_speed$geometric_mean_rt))

speed_accuracy_base <- function(data, reader = "child") {
  ggplot(data, aes(x = geometric_mean_rt, y = accuracy, color = group)) +
    geom_hline(yintercept = c(0.5, ACCURACY_THRESHOLD), color = "grey50",
               linetype = "dashed") +
    geom_point(size = 2.8, alpha = 0.75) +
    scale_x_log10(limits = SPEED_RANGE, breaks = c(300, 1000, 3000)) +
    scale_y_continuous(limits = c(0.4, 1), labels = scales::label_percent()) +
    scale_color_manual(values = ACCURACY_GROUP_COLORS, drop = FALSE) +
    labs(x = str_c("Per-", reader, " RT (ms, log scale)"), y = "Accuracy") +
    theme(legend.position = "none")
}

speed_accuracy <- speed_accuracy_base(session_speed)
save_figure(speed_accuracy, "speed_accuracy_groups.png", width = 6)
save_figure(speed_accuracy_base(adult_speed, reader = "adult"), "speed_accuracy_adults.png", width = 6)
message("Adult accuracy groups (", nrow(adult_speed), " NS-Maze readers): ",
        str_flatten_comma(str_c(table(adult_speed$group), " ", names(ACCURACY_GROUP_COLORS))))

# Same, one panel per year of age (whole years, e.g. "8" is 8;0-8;11).
speed_accuracy_by_age <- speed_accuracy_base(session_speed) +
  facet_wrap(~ age_years, nrow = 1, labeller = as_labeller(\(y) str_c(y, " years"))) +
  theme(panel.spacing.x = unit(0.8, "lines"))
save_figure(speed_accuracy_by_age, "speed_accuracy_by_age.png")
message("Accuracy groups (", nrow(session_speed), " finished sessions): ",
        str_flatten_comma(str_c(table(session_speed$group), " ", names(ACCURACY_GROUP_COLORS))))

# ---- ages, with exclusions stacked (slide "Who's included?") ----
# One bar segment per session, by its first exclusion reason. 3-month bins, as in age-hist.
AGE_STATUS_COLORS <- setNames(
  c(DECK_PURPLE, LOW_ACCURACY_RED, EXCLUDED_GREYS),
  c(str_c("included (", ACCURACY_THRESHOLD * 100, "%+)"),
    str_c("low accuracy (under ", ACCURACY_THRESHOLD * 100, "%)"),
    "did not finish", "repeat session")
)
age_status <- sessions |>
  select(session, age_months) |>
  left_join(first_reasons, by = "session") |>
  mutate(status = factor(case_when(
    session %in% analysis_sessions ~ names(AGE_STATUS_COLORS)[1],
    reason == "low_accuracy" ~ names(AGE_STATUS_COLORS)[2],
    reason == "did_not_finish" ~ "did not finish",
    reason %in% c("repeat_of_finished", "repeat_of_unfinished") ~ "repeat session"
  ), levels = rev(names(AGE_STATUS_COLORS))))
stopifnot(!anyNA(age_status$status))

AGE_BIN_BREAKS <- seq(96, max(sessions$age_months) + 3, by = 3)
# Included sessions per whole year of age (e.g. "8" is 8;0-8;11), written in one row above
# the bars, centered over the bins that year has sessions in.
age_bins <- age_status |>
  mutate(bin_start = AGE_BIN_BREAKS[findInterval(age_months, AGE_BIN_BREAKS)],
         age_years = floor(age_months / 12))
stopifnot(!anyNA(age_bins$bin_start))
label_y <- max(count(age_bins, bin_start)$n) + 2
included_by_year <- age_bins |>
  summarize(included = sum(status == names(AGE_STATUS_COLORS)[1]),
            x = (min(bin_start) + max(bin_start) + 3) / 2, .by = age_years)
stopifnot(sum(included_by_year$included) == length(analysis_sessions))
# Years with no included sessions get no label (13: one session at exactly 13;0, which
# did not finish); its label would overlap the 12-year one.
labeled_years <- filter(included_by_year, included > 0)

age_exclusions <- ggplot(age_status, aes(x = age_months, fill = status)) +
  geom_histogram(breaks = AGE_BIN_BREAKS, closed = "left", color = "white", linewidth = 0.3) +
  geom_text(data = labeled_years, aes(x = x, y = label_y, label = included),
            inherit.aes = FALSE, color = "black", family = FONT, size = 8) +
  scale_x_continuous(breaks = seq(96, 156, by = 12), labels = \(m) m / 12) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.05))) +
  scale_fill_manual(values = AGE_STATUS_COLORS, breaks = names(AGE_STATUS_COLORS)) +
  labs(x = "Age (years)", y = "Sessions", fill = NULL) +
  guides(fill = guide_legend(ncol = 1)) +
  theme(panel.grid = element_blank(), axis.ticks = element_line(color = "grey40"),
        legend.position = "right")
# wider and shorter than the default figure, with room for the legend at the side
save_figure(age_exclusions, "age_exclusions.png", width = 12, height = 3.6)
message("Sessions by status: ", str_flatten_comma(str_c(table(age_status$status), " ",
                                                         levels(age_status$status))))

# ---- errors (slides "When are the errors?"): analysis sample (80%+) only ----
# study1_analysis.Rmd: error-data, item-errors, errors-by-order
study_words <- analysis_words |>
  mutate(error = 1 - correct) |>
  mutate(sentence_order = dense_rank(trial_index), .by = session) |>
  left_join(first_stories, by = "session")
stopifnot(max(study_words$sentence_order) == N_PASSAGE_SENTENCES,
          !anyNA(study_words$first_story))

item_errors <- study_words |>
  summarize(error_rate = mean(error), .by = c(topic, sentence, word_position, word))
item_error_plot <- ggplot(item_errors, aes(x = error_rate)) +
  geom_histogram(binwidth = 0.02, boundary = 0, fill = DECK_PURPLE, color = "white") +
  scale_x_continuous(labels = scales::label_percent()) +
  labs(x = "Error rate (children who chose the distractor)", y = "Words")
save_figure(item_error_plot, "item_error_rates.png", width = HALF_WIDTH + 1)
message("Words: ", nrow(item_errors), "; median error rate ",
        round(median(item_errors$error_rate), 3), "; highest: ",
        str_flatten_comma(with(slice_max(item_errors, error_rate, n = 5),
                               str_c(word, " (", round(error_rate, 2), ")"))))

# Errors across the session, children vs. NS-Maze adults (session-progress-data), with
# only readers at or above 80% in both groups. For the children, the sentence number
# runs across both stories. Each child line is one story in one order, colored by story,
# so the lines break at the story break (dashed line). Points are means over readers at
# each sentence; lines are linear fits (with 95% CI) to the per-reader, per-sentence error
# rates. The CIs treat each reader x sentence as independent, so they are too narrow.
# One row per reader and sentence position.
reader_sentence_errors <- function(words) {
  words |>
    summarize(error_rate = 1 - mean(correct), .by = c(reader, session_sentence))
}
story_lengths <- passage_words |> distinct(topic, sentence) |> count(topic)
stopifnot(sum(story_lengths$n) == N_PASSAGE_SENTENCES)

kid_reader_errors <- study_words |>
  mutate(reader = session, session_sentence = sentence_order,
         group = str_c(str_to_sentence(first_story), " first")) |>
  group_by(group) |>
  group_modify(\(d, key) reader_sentence_errors(d)) |>
  ungroup() |>
  mutate(sample = "Children (this study)")

adult_accuracy <- nsmaze |>
  filter(word_num > 0) |>
  summarize(accuracy = mean(correct), .by = subject)
adult_kept <- adult_accuracy$subject[adult_accuracy$accuracy >= ACCURACY_THRESHOLD]
# The adults read stories of 33-65 sentences, so late positions come from only the
# longest stories. Cut the adults off at the median story length (over the 10 stories).
nsmaze_story_lengths <- nsmaze |> summarize(n_sentences = max(sentence), .by = story)
stopifnot(nrow(nsmaze_story_lengths) == 10)
ADULT_MAX_SENTENCE <- median(nsmaze_story_lengths$n_sentences)
adult_reader_errors <- nsmaze |>
  filter(subject %in% adult_kept, word_num > 0, sentence <= ADULT_MAX_SENTENCE) |>
  mutate(reader = str_c("nsmaze-", subject), session_sentence = sentence) |>
  reader_sentence_errors() |>
  mutate(group = "Adults (NS-Maze)", sample = "Adults (NS-Maze)")
message("Adults cut off after sentence ", floor(ADULT_MAX_SENTENCE),
        " (median NS-Maze story length ", ADULT_MAX_SENTENCE, " sentences)")

MIN_READERS <- 5
# Children's points and curves are colored by the story they belong to, not by order.
STORY_LINE_COLORS <- c("Dinosaurs" = STORY_COLORS[["dinosaurs"]], "Whales" = STORY_COLORS[["whales"]],
                       "Adults (NS-Maze)" = ADULT_BLUE)
SAMPLE_LEVELS <- c("Children (this study)", "Adults (NS-Maze)")
story_breaks <- tibble(group = c("Dinosaurs first", "Whales first"),
                       sample = factor("Children (this study)", levels = SAMPLE_LEVELS),
                       x = c(story_lengths$n[story_lengths$topic == "dinosaurs"],
                             story_lengths$n[story_lengths$topic == "whales"]) + 0.5)
# Which story each row is in: before or after its order's story break. The adults
# read one story, so they are one line.
kid_reader_errors_by_story <- kid_reader_errors |>
  left_join(select(story_breaks, group, break_x = x), by = "group") |>
  mutate(story_part = if_else(session_sentence < break_x, "first story", "second story"),
         dinosaurs_first = group == "Dinosaurs first",
         story = if_else(dinosaurs_first == (story_part == "first story"), "Dinosaurs", "Whales")) |>
  select(-break_x, -dinosaurs_first)
stopifnot(!anyNA(kid_reader_errors_by_story$story_part), !anyNA(kid_reader_errors_by_story$story))
adult_reader_errors_by_story <- adult_reader_errors |> mutate(story_part = "only story", story = group)

# Sentence positions with too few readers are left out of both the points and the fits.
reader_errors <- bind_rows(kid_reader_errors_by_story, adult_reader_errors_by_story) |>
  mutate(readers = n(), .by = c(sample, group, session_sentence)) |>
  filter(readers >= MIN_READERS) |>
  mutate(sample = factor(sample, levels = SAMPLE_LEVELS))
sentence_errors <- reader_errors |>
  summarize(error_rate = mean(error_rate), .by = c(sample, group, story_part, story, session_sentence))
errors_over_session <- ggplot(reader_errors, aes(x = session_sentence, y = error_rate, color = story,
                                                 fill = story, group = interaction(group, story_part))) +
  geom_vline(data = story_breaks, aes(xintercept = x), color = "grey60", linetype = "dashed") +
  geom_point(data = sentence_errors, alpha = 0.45, size = 1.6) +
  geom_smooth(method = "lm", formula = y ~ x, linewidth = 1.1, alpha = 0.2) +
  facet_wrap(~ sample, scales = "free_x") +
  scale_y_continuous(labels = scales::label_percent()) +
  expand_limits(y = 0) +
  scale_color_manual(values = STORY_LINE_COLORS, breaks = names(STORY_LINE_COLORS),
                     aesthetics = c("color", "fill")) +
  labs(x = "Sentence number in the session", y = "Error rate", color = NULL, fill = NULL)
save_figure(errors_over_session, "errors_over_session.png")

# ---- story order effect (slide "Story order effect") ----
# RT per sentence across the session, by which story came first, for kept children and
# for children excluded for accuracy (finished, not repeats). RT: geometric mean of
# correct first selections in range, first word of each sentence left out.
order_rt <- passage_words |>
  filter(session %in% finished_sessions, word_position > 1, correct == 1,
         rt >= MIN_RT, rt <= MAX_RT) |>
  mutate(session_sentence = dense_rank(passage * 1000 + sentence), .by = session) |>
  left_join(first_stories, by = "session") |>
  mutate(sample = if_else(session %in% analysis_sessions,
                          str_c("Included (", ACCURACY_THRESHOLD * 100, "%+)"),
                          str_c("Excluded for accuracy (under ", ACCURACY_THRESHOLD * 100, "%)"))) |>
  summarize(rt = exp(mean(log(rt))), .by = c(sample, first_story, passage, session, session_sentence)) |>
  summarize(rt = mean(rt), readers = n(), .by = c(sample, first_story, passage, session_sentence)) |>
  filter(readers >= MIN_READERS) |>
  mutate(group = str_c(str_to_sentence(first_story), " first"),
         story = if_else((first_story == "dinosaurs") == (passage == 1), "Dinosaurs", "Whales"),
         sample = fct_rev(factor(sample)))
order_breaks <- story_breaks |> select(group, x) |>
  crossing(sample = factor(levels(order_rt$sample), levels = levels(order_rt$sample)))
# One curve per story in each order (passage 1 or 2), so the curves break at the story break.
story_order_plot <- ggplot(order_rt, aes(x = session_sentence, y = rt, color = story,
                                         group = interaction(group, passage))) +
  geom_vline(data = order_breaks, aes(xintercept = x), color = "grey60", linetype = "dashed") +
  geom_point(alpha = 0.45, size = 1.6) +
  geom_smooth(method = "loess", formula = y ~ x, se = FALSE, linewidth = 1.1) +
  facet_wrap(~ sample) +
  scale_color_manual(values = STORY_LINE_COLORS[1:2]) +
  labs(x = "Sentence number in the session", y = "RT of correct words (ms)", color = NULL)
save_figure(story_order_plot, "story_order_rt.png")

# ---- predictor correlations (slide "Caveat: correlated predictors") ----
# study1_analysis.Rmd: predictor-correlations, one point per word, first words left out.
PREDICTOR_LABELS <- c(length = "Length (characters)", zipf_frequency = "Log10 frequency",
                      surprisal = "Surprisal (bits)")
story_word_predictors <- word_predictors |> filter(word_position > 1)
# One panel per pair, each with its own axis labels, side by side.
plot_predictor_pair <- function(x, y) {
  r <- cor(story_word_predictors[[x]], story_word_predictors[[y]])
  ggplot(story_word_predictors, aes(x = .data[[x]], y = .data[[y]])) +
    geom_point(color = DECK_PURPLE, alpha = 0.3, size = 1.2) +
    geom_smooth(method = "lm", formula = y ~ x, color = "grey30", linewidth = 0.8) +
    annotate("text", label = str_c("r = ", round(r, 2)), x = Inf, y = Inf,
             hjust = 1.1, vjust = 1.5, family = FONT, size = 5.5) +
    labs(x = PREDICTOR_LABELS[[x]], y = PREDICTOR_LABELS[[y]])
}
predictor_plot <- patchwork::wrap_plots(
  plot_predictor_pair("length", "zipf_frequency"),
  plot_predictor_pair("length", "surprisal"),
  plot_predictor_pair("zipf_frequency", "surprisal"),
  nrow = 1
)
save_figure(predictor_plot, "predictor_correlations.png")

# ---- reliability across the two stories (slides "Overall RT", "Word length", ...) ----
# study1_analysis.Rmd: big3-data, split-half, per-child-cors
big3_words <- rt_words |>
  inner_join(word_predictors |> select(-word), by = c("topic", "sentence", "word_position"))
stopifnot(!anyNA(select(big3_words, length, zipf_frequency, surprisal)))

story_rt <- rt_words |>
  summarize(mean_log_rt = mean(log(rt)), .by = c(session, topic)) |>
  pivot_wider(names_from = topic, values_from = mean_log_rt) |>
  left_join(first_stories, by = "session")
stopifnot(!anyNA(story_rt))
rt_r <- cor(story_rt$dinosaurs, story_rt$whales)

rt_reliability <- ggplot(story_rt, aes(x = exp(dinosaurs), y = exp(whales), color = first_story)) +
  geom_abline(color = "grey70") +
  geom_point(alpha = 0.75, size = 2.5) +
  annotate("text", x = max(exp(story_rt$dinosaurs)), y = min(exp(story_rt$whales)),
           label = str_c("r = ", round(rt_r, 2)), hjust = 1, vjust = 0, family = FONT, size = 6) +
  scale_x_log10(breaks = c(700, 1000, 1400, 2000)) +
  scale_y_log10(breaks = c(700, 1000, 1400, 2000)) +
  coord_equal() +
  scale_color_manual(values = STORY_COLORS) +
  labs(x = "Dinosaur story RT (ms)", y = "Whale story RT (ms)", color = "Read first:") +
  theme(legend.position = "right")
save_figure(rt_reliability, "reliability_overall_rt.png", width = HALF_WIDTH + 1.5)

# Per-session, per-story correlation of RT with one predictor at a time; then each
# session's dinosaur correlation against its whale correlation.
per_child_cors <- big3_words |>
  pivot_longer(all_of(names(PREDICTOR_LABELS)), names_to = "predictor", values_to = "value") |>
  summarize(r = cor(value, rt), .by = c(session, topic, predictor)) |>
  pivot_wider(names_from = topic, values_from = r)
stopifnot(!anyNA(per_child_cors))

# Each point is one child: the correlation, over the words of one story, between that
# child's RT and the predictor; dinosaur story on x, whale story on y.
# Titled "cor(<predictor>, RT)": each axis is a Pearson correlation, not a regression slope.
CORRELATION_PREDICTOR_NAMES <- c(length = "length", zipf_frequency = "log10 frequency",
                                 surprisal = "surprisal")
plot_cor_reliability <- function(predictor_name) {
  d <- filter(per_child_cors, predictor == predictor_name)
  r <- cor(d$dinosaurs, d$whales)
  message("Reliability of per-child correlation with ", predictor_name, ": r = ", round(r, 2))
  ggplot(d, aes(x = dinosaurs, y = whales)) +
    geom_hline(yintercept = 0, color = "grey85") +
    geom_vline(xintercept = 0, color = "grey85") +
    geom_abline(color = "grey60", linetype = "dashed") +
    geom_point(color = DECK_PURPLE, alpha = 0.7, size = 2.5) +
    geom_smooth(method = "lm", formula = y ~ x, color = "grey30", linewidth = 0.8) +
    annotate("text", x = Inf, y = -Inf, label = str_c("r = ", round(r, 2)), hjust = 1.1,
             vjust = -0.6, family = FONT, size = 6) +
    coord_equal() +
    labs(title = str_c("cor(", CORRELATION_PREDICTOR_NAMES[[predictor_name]], ", RT)"),
         x = "Dinosaur story", y = "Whale story") +
    theme(plot.title = element_text(hjust = 0.5))
}
save_figure(plot_cor_reliability("length"), "reliability_length.png", width = HALF_WIDTH)
save_figure(plot_cor_reliability("zipf_frequency"), "reliability_frequency.png", width = HALF_WIDTH)
save_figure(plot_cor_reliability("surprisal"), "reliability_surprisal.png", width = HALF_WIDTH)

# ---- model summaries (prereg_models.Rmd and prereg_goal_d.Rmd: load-summaries) ----
DATA_FILE <- here("analysis", "models", "data_for_models", "model_data.csv")
model_data <- read_csv(DATA_FILE, show_col_types = FALSE)
word_bins <- make_word_bins(model_data)

# Reads one fit's summary, and stops if it is stale (made from another version of the
# fit file, the data, or the word bins), as the Rmds do.
read_summary <- function(name, fit_dir, summary_dir, check_bins = TRUE) {
  summary_file <- file.path(summary_dir, str_c(name, ".rds"))
  if (!file.exists(summary_file)) stop(name, ": no summary. Run Rscript analysis/models/summarise_prereg_fits.R")
  s <- readRDS(summary_file)
  stale <- c(fit = s$provenance$fit_md5 != unname(tools::md5sum(file.path(fit_dir, str_c(name, ".rds")))),
             data = s$provenance$data_md5 != unname(tools::md5sum(DATA_FILE)),
             bins = check_bins && s$provenance$bins_hash != rlang::hash(word_bins))
  if (any(stale)) stop(name, ": summary is stale (", str_flatten(names(stale)[stale], ", "), ")")
  s
}
FULL_FIT_DIR <- here("analysis", "models", "model_results", "full")
FULL_SUMMARY_DIR <- here("analysis", "models", "model_results", "full_summaries")
D_FIT_DIR <- here("analysis", "models", "model_results", "goal_d")
D_SUMMARY_DIR <- here("analysis", "models", "model_results", "goal_d_summaries")

# ---- goal B: two-task model reliabilities (slide "Model following Indico") ----
# prereg_models.Rmd: goal-b-reliability-draws, goal-b-reliability
goal_b <- read_summary("b_two_task", FULL_FIT_DIR, FULL_SUMMARY_DIR)
RELIABILITY_TERMS <- c(`overall RT` = "", length = ":length_z",
                       frequency = ":zipf_frequency_z", surprisal = ":surprisal_z")
reliability_variables <- str_c("cor_child__storydinosaurs", RELIABILITY_TERMS,
                               "__storywhales", RELIABILITY_TERMS)
stopifnot(all(reliability_variables %in% variables(goal_b$draws)))
goal_b_reliability <- goal_b$draws |>
  subset_draws(variable = reliability_variables) |>
  summarise_draws(estimate = mean, \(x) quantile2(x, probs = c(0.025, 0.975))) |>
  mutate(term = factor(names(RELIABILITY_TERMS), levels = names(RELIABILITY_TERMS)))
# For comparison: adults in InDiCo, two sessions about a week apart. Haller et al. (2026,
# Cognitive Science), Table 6: posterior mean [95% CrI], for self-paced reading (SPR) and
# eye-tracking total fixation time (TFT). Both are outside references, so both are grey,
# told apart by line type and shape.
INDICO_RELIABILITY <- tribble(
  ~measure, ~term,        ~estimate, ~q2.5, ~q97.5,
  "SPR",    "overall RT",      0.78,  0.67,   0.86,
  "SPR",    "length",          0.74,  0.56,   0.87,
  "SPR",    "frequency",       0.04, -0.32,   0.39,
  "SPR",    "surprisal",       0.28, -0.09,   0.61,
  "TFT",    "overall RT",      0.72,  0.63,   0.79,
  "TFT",    "length",          0.71,  0.59,   0.80,
  "TFT",    "frequency",       0.51,  0.26,   0.74,
  "TFT",    "surprisal",       0.30,  0.01,   0.57
)
RELIABILITY_SOURCES <- c("Children: two stories (this study)",
                         "Adults: two sessions, SPR (Haller et al., 2026)",
                         "Adults: two sessions, eye-tracking TFT (Haller et al., 2026)")
reliability_comparison <- bind_rows(
  goal_b_reliability |> select(term, estimate, q2.5, q97.5) |>
    mutate(source = RELIABILITY_SOURCES[1]),
  INDICO_RELIABILITY |>
    mutate(source = if_else(measure == "SPR", RELIABILITY_SOURCES[2], RELIABILITY_SOURCES[3])) |>
    select(-measure)
) |>
  mutate(term = factor(term, levels = names(RELIABILITY_TERMS)),
         source = factor(source, levels = RELIABILITY_SOURCES))
stopifnot(!anyNA(reliability_comparison$term), nrow(reliability_comparison) == 12)
reliability_plot <- ggplot(reliability_comparison,
                           aes(x = estimate, xmin = q2.5, xmax = q97.5, y = fct_rev(term),
                               color = source, linetype = source, shape = source)) +
  geom_vline(xintercept = 0, color = "grey70") +
  # dodged so that, within each term, the children are on top
  geom_pointrange(size = 0.6, linewidth = 1.2,
                  position = position_dodge(width = -0.7, orientation = "y")) +
  scale_x_continuous(limits = c(-0.4, 1)) +
  scale_color_manual(values = set_names(c(DECK_PURPLE, REFERENCE_GREY, REFERENCE_GREY),
                                        RELIABILITY_SOURCES)) +
  scale_linetype_manual(values = set_names(c("solid", "dotted", "dashed"), RELIABILITY_SOURCES)) +
  scale_shape_manual(values = set_names(c(16, 16, 17), RELIABILITY_SOURCES)) +
  labs(x = "Correlation between the two stories / sessions\n(posterior mean, 95% interval)", y = NULL,
       color = NULL, linetype = NULL, shape = NULL) +
  guides(color = guide_legend(ncol = 1), linetype = guide_legend(ncol = 1),
         shape = guide_legend(ncol = 1))
save_figure(reliability_plot, "reliability_two_task_model.png", width = 8, height = 5)
message("Goal B reliabilities: ", str_flatten_comma(str_c(goal_b_reliability$term, " ",
                                                         round(goal_b_reliability$estimate, 2))))

# ---- goal C: model comparison (slides "What shape model fits best?") ----
# prereg_models.Rmd: model-names, loo-setup, loo-within-rt, goal-c-binned-setup
PRED_LABELS <- c(linear = "probability", log = "surprisal")
FREQ_LABELS <- c(linear = "freq. per billion", log = "log10 freq.")
LEN_LABELS <- c(linear = "length", log = "log length")
RT_LABELS <- c(linear = "RT (normal)", log = "log RT (lognormal)")
goal_c_specs <- tibble(name = str_remove(list.files(FULL_FIT_DIR, pattern = "^c_.*\\.rds$"), "\\.rds$")) |>
  extract(name, into = c("rt_scale", "pred_scale", "freq_scale", "len_scale"),
          regex = "^c_rt-(linear|log)_pred-(linear|log)_freq-(linear|log)_len-(linear|log)$",
          remove = FALSE) |>
  mutate(rt_label = factor(RT_LABELS[rt_scale], levels = RT_LABELS),
         predictors_label = str_c(PRED_LABELS[pred_scale], ", ", FREQ_LABELS[freq_scale], ", ",
                                  LEN_LABELS[len_scale]))
stopifnot(nrow(goal_c_specs) == 16, !anyNA(goal_c_specs))
goal_c <- map(set_names(goal_c_specs$name), read_summary, FULL_FIT_DIR, FULL_SUMMARY_DIR)
goal_c_loos <- map(goal_c, "loo")
best_model <- rownames(loo_compare(goal_c_loos))[1]
message("Best goal C model (PSIS-LOO): ", best_model)

# Mean RT by surprisal decile, styled like the goal B posterior-prediction plot
# (prereg_models.Rmd: goal-b-binned): observed means (purple points, the data) against the
# models' expected RT (posterior mean and 95% interval). Panels are the two RT scales, lines
# the two predictability scales (solid lines in MODEL_COLORS); frequency and length are on
# the scales of the best model.
best_spec <- goal_c_specs |> filter(name == best_model)
stopifnot(best_spec$rt_scale == "log", best_spec$pred_scale == "log")
comparison_models <- goal_c_specs |>
  filter(freq_scale == best_spec$freq_scale, len_scale == best_spec$len_scale)
stopifnot(nrow(comparison_models) == 4)
observed_bins <- word_bins |>
  filter(role == "predictability") |>
  summarise(x = mean(x), observed = mean(rt), .by = bin)
predictability_bins <- map_dfr(set_names(comparison_models$name), \(n) goal_c[[n]]$binned, .id = "name") |>
  filter(role == "predictability") |>
  left_join(select(comparison_models, name, pred_scale, rt_label), by = "name") |>
  left_join(observed_bins, by = "bin") |>
  mutate(predictability = PRED_LABELS[pred_scale])
stopifnot(nrow(predictability_bins) == 4 * 10)
predictability_plot <- ggplot(predictability_bins, aes(x = x)) +
  geom_ribbon(aes(ymin = lower, ymax = upper, fill = predictability), alpha = 0.2) +
  geom_line(aes(y = estimate, color = predictability), linewidth = 1.1) +
  geom_point(data = distinct(predictability_bins, rt_label, x, observed), aes(y = observed),
             color = DECK_PURPLE, size = 2.8) +
  facet_wrap(~ rt_label) +
  scale_x_continuous(breaks = c(0, 4, 8, 12)) +
  scale_color_manual(values = MODEL_COLORS, aesthetics = c("color", "fill")) +
  theme(panel.spacing.x = unit(1.5, "lines")) +
  labs(x = "Surprisal (bits; deciles of words)", y = "Mean RT (ms)",
       color = "Model predictability as:", fill = "Model predictability as:")
save_figure(predictability_plot, "predictability_binned_fit.png")

# The same four models, one panel each: observed means (purple points) and the model's
# expected RT (solid black line, with 95% interval). One model per panel, so no line colors.
four_model_plot <- ggplot(predictability_bins, aes(x = x)) +
  geom_ribbon(aes(ymin = lower, ymax = upper), fill = "black", alpha = 0.2) +
  geom_line(aes(y = estimate), color = "black", linewidth = 1.1) +
  geom_point(aes(y = observed), color = DECK_PURPLE, size = 2.2) +
  facet_wrap(~ rt_label + predictability, nrow = 1,
             labeller = \(labels) label_value(labels, multi_line = TRUE)) +
  scale_x_continuous(breaks = c(0, 4, 8, 12)) +
  theme(panel.spacing.x = unit(1.2, "lines"), strip.text = element_text(size = 13)) +
  labs(x = "Surprisal (bits; deciles of words)", y = "Mean RT (ms)")
save_figure(four_model_plot, "model_comparison_loo.png")

# Why lognormal (prereg_models.Rmd: goal-c-density): a histogram of the observed RTs
# (purple, on the density scale) with the RT densities simulated from the normal and
# lognormal models on top (thin black lines, one per simulated data set). Both models use
# surprisal and the best model's frequency and length scales. The x range is the one the
# simulated densities were computed on (summarise_prereg_fits.R: rt_density), so the normal
# model's negative RTs show.
density_settings <- goal_c[[best_model]]$provenance$settings
distribution_models <- comparison_models |> filter(pred_scale == "log")
stopifnot(nrow(distribution_models) == 2, setequal(distribution_models$rt_scale, c("linear", "log")))
simulated_densities <- map_dfr(set_names(distribution_models$name),
                               \(n) goal_c[[n]]$yrep_density, .id = "name") |>
  left_join(select(distribution_models, name, rt_label), by = "name")
negative_labels <- distribution_models |>
  mutate(prop_negative = map_dbl(name, \(n) goal_c[[n]]$prop_negative))
rt_distribution_plot <- ggplot(simulated_densities, aes(x = rt)) +
  # model_data has no rt_label column, so every observed RT is drawn in both panels
  geom_histogram(data = select(model_data, rt), aes(y = after_stat(density)), binwidth = 50,
                 boundary = 0, fill = DECK_PURPLE, alpha = 0.6) +
  geom_vline(xintercept = 0, color = "grey70") +
  geom_line(aes(y = density, group = draw), color = "black", alpha = 0.3, linewidth = 0.5) +
  facet_wrap(~ rt_label) +
  coord_cartesian(xlim = density_settings$density_range) +
  theme(panel.spacing.x = unit(1.5, "lines"), axis.text.y = element_blank()) +
  labs(x = "RT (ms)", y = "Density")
save_figure(rt_distribution_plot, "rt_distribution_normal_vs_lognormal.png")
message("Simulated RTs below 0: ", str_flatten_comma(str_c(negative_labels$rt_label, " ",
                                                          scales::percent(negative_labels$prop_negative, accuracy = 0.1))))

# ---- goal D: age (slides "How does RT change by age?") ----
# prereg_goal_d.Rmd: half-slopes. The age-half fits are compared on their own data, so
# their summaries are checked against the fit and data only, not the full-data word bins.
AGE_HALF_COLORS <- set_names(age_colors(2), c("younger", "older"))
SLOPE_LABELS <- c(surprisal_z = "surprisal", zipf_frequency_z = "log10 frequency", length_z = "length")
half_names <- str_c("d_", names(AGE_HALF_COLORS), "_", best_model)
half_slopes <- map_dfr(set_names(half_names, names(AGE_HALF_COLORS)),
                       \(n) read_summary(n, D_FIT_DIR, D_SUMMARY_DIR, check_bins = FALSE)$population,
                       .id = "age_half") |>
  filter(term %in% names(SLOPE_LABELS)) |>
  mutate(term = factor(SLOPE_LABELS[term], levels = SLOPE_LABELS),
         age_half = factor(age_half, levels = names(AGE_HALF_COLORS)))
stopifnot(nrow(half_slopes) == 6)
half_labels <- model_data |>
  distinct(child, age_half) |>
  count(age_half) |>
  mutate(label = str_c(age_half, " (", n, " children)"))
half_slopes_plot <- ggplot(half_slopes, aes(x = Estimate, xmin = Q2.5, xmax = Q97.5, y = fct_rev(term),
                                            color = age_half)) +
  geom_vline(xintercept = 0, color = "grey70") +
  geom_pointrange(size = 0.5, linewidth = 1.1, position = position_dodge(width = 0.5)) +
  scale_color_manual(values = AGE_HALF_COLORS,
                     labels = set_names(half_labels$label, half_labels$age_half)) +
  labs(x = "Slope (log ms per SD;\nposterior mean, 95% interval)", y = NULL, color = NULL)
save_figure(half_slopes_plot, "age_half_slopes.png", width = 7)

# Age as a continuous interaction: predicted RT at 8.5, 10.5 and 12.5 years, for a word
# 1 SD below the mean, at the mean, and 1 SD above on one predictor (the other two at
# their means). Population-level (by-child effects at 0), from the posterior draws in the
# summary. Lognormal, so the expected RT is exp(mu + sigma^2 / 2), for each draw.
PREDICTION_AGES <- c(8.5, 10.5, 12.5)
AGE_COLORS <- set_names(age_colors(length(PREDICTION_AGES)), str_c(PREDICTION_AGES, " years"))
age_summary <- read_summary("d_age_interaction", D_FIT_DIR, D_SUMMARY_DIR, check_bins = FALSE)
age_draws <- age_summary$draws
stopifnot(!is.null(age_draws),
          all(c("b_Intercept", "b_age_c", "sigma", str_c("b_", names(SLOPE_LABELS)),
                str_c("b_", names(SLOPE_LABELS), ":age_c")) %in% names(age_draws)))
# The age centering in fit_prereg_models.R: mean age over children, in years.
mean_child_age_years <- mean(distinct(model_data, child, age_months)$age_months) / 12

predicted_rt <- function(term, predictor_sd, age) {
  age_c <- age - mean_child_age_years
  mu <- age_draws$b_Intercept + age_draws$b_age_c * age_c +
    (age_draws[[str_c("b_", term)]] + age_draws[[str_c("b_", term, ":age_c")]] * age_c) * predictor_sd
  exp(mu + age_draws$sigma^2 / 2)
}
age_predictions <- crossing(term = names(SLOPE_LABELS), predictor_sd = c(-1, 0, 1),
                            age = PREDICTION_AGES) |>
  mutate(rt = pmap(list(term, predictor_sd, age), predicted_rt),
         estimate = map_dbl(rt, mean),
         lower = map_dbl(rt, \(r) quantile(r, 0.025)),
         upper = map_dbl(rt, \(r) quantile(r, 0.975)),
         predictor = factor(SLOPE_LABELS[term], levels = SLOPE_LABELS),
         age_label = factor(str_c(age, " years"), levels = names(AGE_COLORS))) |>
  select(-rt)
stopifnot(nrow(age_predictions) == 27)
age_prediction_plot <- ggplot(age_predictions, aes(x = predictor_sd, y = estimate, ymin = lower,
                                                   ymax = upper, color = age_label)) +
  geom_line(linewidth = 1, position = position_dodge(width = 0.3)) +
  geom_pointrange(size = 0.5, linewidth = 1.1, position = position_dodge(width = 0.3)) +
  facet_wrap(~ predictor, nrow = 1) +
  scale_x_continuous(breaks = c(-1, 0, 1), labels = c("\u22121 SD", "mean", "+1 SD"),
                     expand = expansion(mult = 0.15)) +
  scale_color_manual(values = AGE_COLORS) +
  labs(x = NULL, y = "Predicted RT (ms)", color = NULL) +
  theme(panel.spacing.x = unit(1.2, "lines"))
save_figure(age_prediction_plot, "age_model_predictions.png")
age_predictions |>
  mutate(text = str_c(predictor, " at ", predictor_sd, " SD, age ", age, ": ", round(estimate),
                      " ms [", round(lower), ", ", round(upper), "]")) |>
  pull(text) |>
  walk(message)

# ---- surprisal GAMs: current and previous word, children and adults (slides "How linear?") ----
# The data steps and the GAM copy write-ups/matter_of_minds_2026_10/figures_oct30.R (from study1_analysis.Rmd:
# gam-data, gam-curves; adult_child_comparison.Rmd: gam), which drew the current word
# only. Here each group gets the current-word and the previous-word surprisal curve.
# Children: mean RT per word over the analysis sample, correct first selections before
# any mistake in the sentence, in the RT range.
gam_predictors <- word_predictors |>
  arrange(topic, sentence, word_position) |>
  mutate(across(c(length, zipf_frequency, surprisal), lag, .names = "prev_{.col}"), .by = topic)
GAM_PREDICTORS <- c("surprisal", "length", "zipf_frequency",
                    "prev_surprisal", "prev_length", "prev_zipf_frequency")
# Keeps each surprisal in bits, then centers every predictor, so the curves are drawn
# with the other predictors at their means (0).
center_gam_predictors <- function(word_means) {
  word_means |>
    mutate(surprisal_bits = surprisal, prev_surprisal_bits = prev_surprisal,
           across(all_of(GAM_PREDICTORS), \(x) x - mean(x)))
}
child_gam_words <- analysis_words |>
  arrange(session, passage, sentence, word_position) |>
  mutate(after_mistake = lag(cumsum(correct == 0), default = 0) > 0,
         .by = c(session, passage, sentence)) |>
  filter(correct == 1, !after_mistake, rt >= MIN_RT, rt <= MAX_RT) |>
  summarize(rt = mean(rt), readers = n(), .by = c(topic, sentence, word_position)) |>
  left_join(gam_predictors |> select(-word, -n_tokens), by = c("topic", "sentence", "word_position")) |>
  center_gam_predictors()
stopifnot(!anyNA(child_gam_words),
          !anyDuplicated(select(child_gam_words, topic, sentence, word_position)))

# Adults (NS-Maze): the same, over readers at or above ACCURACY_THRESHOLD (adult_kept, from
# the errors section), and only words where the word and the previous word have a frequency.
nsmaze_predictors <- read_csv(here("analysis", "predictors", "output", "nsmaze_word_predictors.csv"),
                              show_col_types = FALSE) |>
  arrange(topic, sentence, word_position) |>
  mutate(across(c(length, zipf_frequency, surprisal), lag, .names = "prev_{.col}"), .by = topic)
adult_gam_words <- nsmaze |>
  filter(subject %in% adult_kept) |>
  arrange(subject, sentence, word_num) |>
  mutate(after_mistake = lag(cumsum(correct == 0), default = 0) > 0,
         .by = c(subject, story, sentence)) |>
  mutate(word_position = word_num + 1L) |>
  filter(word_position > 1, correct == 1, !after_mistake, rt >= MIN_RT, rt <= MAX_RT) |>
  left_join(nsmaze_predictors |> select(-word, -n_tokens),
            by = c("story" = "topic", "sentence", "word_position")) |>
  filter(!is.na(zipf_frequency), !is.na(prev_zipf_frequency)) |>
  summarize(rt = mean(rt), readers = n(), across(all_of(GAM_PREDICTORS), first),
            .by = c(story, sentence, word_position)) |>
  center_gam_predictors()
stopifnot(!anyNA(adult_gam_words),
          !anyDuplicated(select(adult_gam_words, story, sentence, word_position)))

# The GAM, and for each surprisal term the same model with that term linear, so only the
# shape of that one effect differs.
SMOOTH_GAM <- rt ~ s(surprisal) + s(prev_surprisal) + te(zipf_frequency, length) +
  te(prev_zipf_frequency, prev_length)
LINEAR_GAMS <- list(
  surprisal = rt ~ surprisal + s(prev_surprisal) + te(zipf_frequency, length) +
    te(prev_zipf_frequency, prev_length),
  prev_surprisal = rt ~ s(surprisal) + prev_surprisal + te(zipf_frequency, length) +
    te(prev_zipf_frequency, prev_length)
)
SURPRISAL_TERMS <- c(surprisal = "Current word", prev_surprisal = "Previous word")

# Predicted RT across one surprisal term (its minimum to its 99th percentile), all other
# predictors at their means: the GAM (with 95% band) and the model with that term linear.
surprisal_term_curves <- function(word_means, smooth, term) {
  linear <- mgcv::gam(LINEAR_GAMS[[term]], data = word_means, method = "REML")
  grid <- tibble(surprisal = 0, prev_surprisal = 0, zipf_frequency = 0, length = 0,
                 prev_zipf_frequency = 0, prev_length = 0)[rep(1, 200), ]
  grid[[term]] <- seq(min(word_means[[term]]), quantile(word_means[[term]], 0.99), length.out = 200)
  pred <- predict(smooth, grid, se.fit = TRUE)
  message("  ", term, ": edf ", round(summary(smooth)$s.table[str_c("s(", term, ")"), "edf"], 1),
          "; linear slope ", round(coef(linear)[[term]], 1), " ms/bit; AIC smooth ",
          round(AIC(smooth)), ", linear ", round(AIC(linear)))
  tibble(term = term,
         bits = grid[[term]] + mean(word_means[[str_c(term, "_bits")]]),
         fit = pred$fit, lower = fit - 1.96 * pred$se.fit, upper = fit + 1.96 * pred$se.fit,
         linear_fit = predict(linear, grid))
}

# The GAM's curves for both surprisal terms, and the words' surprisals for the rug.
fit_surprisal_gams <- function(word_means, group) {
  smooth <- mgcv::gam(SMOOTH_GAM, data = word_means, method = "REML")
  message(group, ": ", nrow(word_means), " words")
  curves <- map_dfr(names(SURPRISAL_TERMS), \(term) surprisal_term_curves(word_means, smooth, term)) |>
    mutate(term = factor(SURPRISAL_TERMS[term], levels = SURPRISAL_TERMS))
  rug <- word_means |>
    select(surprisal_bits, prev_surprisal_bits) |>
    pivot_longer(everything(), names_to = "term", values_to = "bits") |>
    mutate(term = factor(SURPRISAL_TERMS[str_remove(term, "_bits$")], levels = SURPRISAL_TERMS))
  list(curves = curves, rug = rug)
}

plot_surprisal_gams <- function(fits, color, xlim, ylim) {
  ggplot(fits$curves, aes(x = bits)) +
    geom_ribbon(aes(ymin = lower, ymax = upper), fill = color, alpha = 0.2) +
    geom_line(aes(y = fit), color = color, linewidth = 1.3) +
    # the linear fit on top: where the GAM is straight (previous word) the two coincide,
    # and drawn underneath it would be hidden
    geom_line(aes(y = linear_fit), color = "grey40", linewidth = 1, linetype = "dashed") +
    geom_rug(data = fits$rug, aes(x = bits), inherit.aes = FALSE, alpha = 0.1,
             length = unit(0.03, "npc")) +
    facet_wrap(~ term) +
    # the rug runs past the curves (to the most surprising words); show the curves' range
    coord_cartesian(xlim = xlim, ylim = ylim) +
    theme(panel.spacing.x = unit(1.5, "lines")) +
    labs(x = "Surprisal (bits)", y = "RT (ms)")
}
child_gam_fits <- fit_surprisal_gams(child_gam_words, "Children")
adult_gam_fits <- fit_surprisal_gams(adult_gam_words, "Adults (NS-Maze)")
# The same axes for children and adults, covering both groups' curves and bands.
all_gam_curves <- bind_rows(child_gam_fits$curves, adult_gam_fits$curves)
GAM_XLIM <- range(all_gam_curves$bits)
GAM_YLIM <- range(c(all_gam_curves$lower, all_gam_curves$upper, all_gam_curves$linear_fit))
save_figure(plot_surprisal_gams(child_gam_fits, DECK_PURPLE, GAM_XLIM, GAM_YLIM),
            "gam_surprisal_children.png")
save_figure(plot_surprisal_gams(adult_gam_fits, ADULT_BLUE, GAM_XLIM, GAM_YLIM),
            "gam_surprisal_adults.png")

# ---- RT by age, from the data (slides "How does RT change by age?") ----
# As in write-ups/matter_of_minds_2026_10/figures_oct30.R (study1_analysis.Rmd: rt-by-age): one point per
# session in the analysis sample, its geometric mean RT over the RT-analysis words, with a
# linear fit (95% band) on the log scale.
session_rt <- rt_words |>
  summarize(geometric_mean_rt = exp(mean(log(rt))), .by = session) |>
  left_join(select(sessions, session, age_months), by = "session")
stopifnot(!anyNA(session_rt$age_months), setequal(session_rt$session, analysis_sessions))
rt_by_age_plot <- ggplot(session_rt, aes(x = age_months / 12, y = geometric_mean_rt)) +
  geom_point(color = DECK_PURPLE, size = 2.8, alpha = 0.7) +
  geom_smooth(method = "lm", formula = y ~ x, color = "grey30", linewidth = 0.9) +
  scale_y_log10(breaks = scales::breaks_log(n = 6)) +
  labs(x = "Age (years)", y = "Time per word\n(ms, log scale)")
save_figure(rt_by_age_plot, "rt_by_age.png")
rt_age_fit <- lm(log(geometric_mean_rt) ~ I(age_months / 12), data = session_rt)
message("RT by age: ", nrow(session_rt), " sessions; ",
        round(100 * (exp(coef(rt_age_fit)[[2]]) - 1), 1), "% change in RT per year of age")

# ---- the two-task model as a graphical model (slide "Model following Indico") ----
# A version of Haller et al. (2026) Fig. 3 for our goal B model (analysis/models/fit_prereg_models.R:
# goal_b_formula; fit analysis/models/model_results/full/b_two_task.rds). Their two sessions u and v are
# our two stories, D (dinosaurs) and W (whales); their predictors are ours. Purple notes say
# what each part is in our study. Population-level effects are left out, as in their figure.
diagram_words <- model_data |> count(child, story)
stopifnot(n_distinct(diagram_words$child) == 167)
words_per_story <- round(median(diagram_words$n), -1)

DIAGRAM_TERMS <- c("0", "1", "2", "3")  # intercept (overall speed), length, frequency, surprisal
diagram_nodes <- bind_rows(
  tibble(x = c(3.4, 5.9, 8.4, 10.9), y = 9.4, label = str_c("Sigma[", DIAGRAM_TERMS, "]"),
         type = "latent"),
  tibble(x = c(1.4, 2.8, 4.2, 5.6), y = 6.6, label = str_c("b[", DIAGRAM_TERMS, "*i]^D"),
         type = "latent"),
  tibble(x = c(8.6, 10.0, 11.4, 12.8), y = 6.6, label = str_c("b[", DIAGRAM_TERMS, "*i]^W"),
         type = "latent"),
  tibble(x = c(2.2, 4.8, 9.4, 12.0), y = 4.0,
         label = c("y[i*1]^D", "y[i*K]^D", "y[i*1]^W", "y[i*L]^W"), type = "observed"),
  tibble(x = 7.1, y = 1.7, label = "sigma^2", type = "latent")
)
node_at <- \(label) filter(diagram_nodes, .data$label == !!label) |> select(x, y)
edge <- \(from, to) bind_cols(rename(node_at(from), x = x, y = y), rename(node_at(to), xend = x, yend = y))
diagram_edges <- bind_rows(
  # each reliability matrix generates that predictor's effect in both stories
  map_dfr(DIAGRAM_TERMS, \(m) bind_rows(
    edge(str_c("Sigma[", m, "]"), str_c("b[", m, "*i]^D")),
    edge(str_c("Sigma[", m, "]"), str_c("b[", m, "*i]^W")))),
  # a child's effects in one story generate their RTs in that story
  cross_join(tibble(from = str_c("b[", DIAGRAM_TERMS, "*i]^D")), tibble(to = c("y[i*1]^D", "y[i*K]^D"))) |>
    pmap_dfr(edge),
  cross_join(tibble(from = str_c("b[", DIAGRAM_TERMS, "*i]^W")), tibble(to = c("y[i*1]^W", "y[i*L]^W"))) |>
    pmap_dfr(edge),
  map_dfr(c("y[i*1]^D", "y[i*K]^D", "y[i*1]^W", "y[i*L]^W"), \(to) edge("sigma^2", to))
)
NODE_RADIUS <- 0.48
# Shorten each edge to run from circle edge to circle edge.
diagram_edges <- diagram_edges |>
  mutate(length = sqrt((xend - x)^2 + (yend - y)^2),
         x = x + (xend - x) / length * NODE_RADIUS, y = y + (yend - y) / length * NODE_RADIUS,
         xend = xend - (xend - x) / length * NODE_RADIUS * 1.15,
         yend = yend - (yend - y) / length * NODE_RADIUS * 1.15)

NOTE_SIZE <- 4.6
diagram_notes <- tribble(
  ~x,    ~y,    ~hjust, ~label,
  3.4,  10.45,  0.5,  "overall\nspeed",
  5.9,  10.45,  0.5,  "length",
  8.4,  10.45,  0.5,  "log10\nfrequency",
  10.9, 10.45,  0.5,  "surprisal",
  3.5,   7.45,  0.5,  "child i's effects, dinosaur story",
  10.7,  7.45,  0.5,  "child i's effects, whale story",
  3.5,   3.05,  0.5,  str_c("RTs on the dinosaur story's words (~", words_per_story, ")"),
  10.7,  3.05,  0.5,  str_c("RTs on the whale story's words (~", words_per_story, ")"),
  7.75,  1.7,   0,    "word-to-word noise (lognormal)"
)
diagram_key <- c(
  "D, W: the two stories (their sessions u, v); each\nchild read both, in either order, in one session",
  "0: each child's overall speed in that story\n1-3: their length, log10 frequency, surprisal slopes",
  "i: one child (167); K, L: words they read per story",
  "reliability: does a child's effect in one story\npredict their effect in the other?"
)
model_diagram <- ggplot() +
  # plates: the population, and one child (repeated for each child)
  annotate("rect", xmin = 0.3, xmax = 14.1, ymin = 0.7, ymax = 11.2, fill = NA,
           color = "grey40", linewidth = 0.6) +
  annotate("rect", xmin = 0.6, xmax = 13.8, ymin = 2.7, ymax = 7.8, fill = NA,
           color = "grey40", linewidth = 0.6) +
  # under the child plate's bottom-right corner, clear of the RT notes inside it
  annotate("text", x = 13.8, y = 2.6, label = "each child (\u00d7167)", hjust = 1, vjust = 1,
           family = FONT, size = 4.2, color = "grey30") +
  annotate("text", x = 14.0, y = 0.85, label = "population", hjust = 1, vjust = 0,
           family = FONT, size = 4.2, color = "grey30") +
  geom_segment(data = diagram_edges, aes(x = x, y = y, xend = xend, yend = yend),
               arrow = arrow(length = unit(0.08, "in"), type = "closed"), color = "grey35",
               linewidth = 0.35) +
  geom_point(data = diagram_nodes, aes(x = x, y = y, fill = type), shape = 21, size = 17,
             stroke = 0.7, color = "black") +
  scale_fill_manual(values = c(latent = "white", observed = "grey80"), guide = "none") +
  geom_text(data = diagram_nodes, aes(x = x, y = y, label = label), parse = TRUE,
            family = FONT, size = 5.5) +
  annotate("text", x = c(3.5, 10.7), y = 4.0, label = "\u2026", family = FONT, size = 7) +
  # on a white background, so the notes stay readable where arrows cross them
  geom_label(data = diagram_notes, aes(x = x, y = y, label = label, hjust = hjust),
             family = FONT, size = NOTE_SIZE, color = DECK_PURPLE, lineheight = 0.85,
             vjust = 0.5, fill = "white", label.size = 0, label.padding = unit(0.08, "lines")) +
  # the covariance matrix of one predictor's effects across the two stories
  annotate("text", x = 14.6, y = 9.6, hjust = 0, parse = TRUE, family = FONT, size = 5.5,
           label = "Sigma[m] == bgroup('(', atop(sigma[D]^2 ~~~~ rho[m]*sigma[D]*sigma[W], rho[m]*sigma[D]*sigma[W] ~~~~ sigma[W]^2), ')')") +
  annotate("text", x = 14.6, y = 8.3, hjust = 0, parse = TRUE, family = FONT, size = 5.5,
           label = "bgroup('(', atop(b[m*i]^D, b[m*i]^W), ')') %~% N(0, Sigma[m])") +
  annotate("text", x = 14.6, y = 7.3, hjust = 0, family = FONT, size = NOTE_SIZE,
           color = DECK_PURPLE, parse = TRUE,
           label = "rho[m]:~'reliability of effect'~m") +
  annotate("text", x = 14.6, y = c(5.9, 4.6, 3.5, 2.3), hjust = 0, vjust = 0.5,
           label = diagram_key, family = FONT, size = 3.9, color = "grey20", lineheight = 0.9) +
  coord_equal(xlim = c(0.2, 21.2), ylim = c(0.6, 11.3), expand = FALSE) +
  theme_void()
save_figure(model_diagram, "two_task_model_diagram.png", width = 12, height = 6.3)

# ---- slopes of the best goal C model (no age term) ----
# prereg_models.Rmd: goal-c-slopes, for the best model by LOO only. Population-level
# slopes in log ms per SD of the predictor, with 95% intervals.
best_slopes <- goal_c[[best_model]]$population |>
  filter(term %in% names(SLOPE_LABELS)) |>
  mutate(term = factor(SLOPE_LABELS[term], levels = SLOPE_LABELS))
stopifnot(nrow(best_slopes) == 3)
best_slopes_plot <- ggplot(best_slopes, aes(x = Estimate, xmin = Q2.5, xmax = Q97.5, y = fct_rev(term))) +
  geom_vline(xintercept = 0, color = "grey70") +
  geom_pointrange(color = DECK_PURPLE, size = 0.6, linewidth = 1.2) +
  labs(x = "Slope (log ms per SD;\nposterior mean, 95% interval)", y = NULL)
save_figure(best_slopes_plot, "best_model_slopes.png", width = 7)
# In real units: the SD of each predictor (over the modeled words, as z-scored in
# fit_prereg_models.R), and the slope as a percent change in RT per SD.
predictor_sds <- c(surprisal_z = sd(model_data$surprisal), zipf_frequency_z = sd(model_data$zipf_frequency),
                   length_z = sd(model_data$length))
goal_c[[best_model]]$population |>
  filter(term %in% names(SLOPE_LABELS)) |>
  mutate(text = str_c(SLOPE_LABELS[term], ": ", round(Estimate, 4), " log ms per SD (1 SD = ",
                      round(predictor_sds[term], 2), "); ", round(100 * (exp(Estimate) - 1), 1),
                      "% slower per SD")) |>
  pull(text) |>
  walk(message)

# The same slopes on the ms scale, for an average word (every predictor at its mean) and an
# average child (by-child effects at 0), per posterior draw: expected RT is
# exp(b0 + sigma^2 / 2), the lognormal mean; a slope b per SD is b / SD per raw unit, and
# one more unit adds expected RT * (exp(b / SD) - 1) ms to the average word.
# Frequency is put in bits too, as unigram surprisal: Zipf is log10 frequency per billion
# words, so -log2(f / 1e9) = (9 - Zipf) * log2(10); one bit is -1 / log2(10) Zipf units.
RAW_UNITS <- c(surprisal_z = "surprisal\n(ms per bit)",
               zipf_frequency_z = "frequency as unigram\nsurprisal (ms per bit)",
               length_z = "length\n(ms per character)")
# predictor units per raw unit shown
UNIT_SCALES <- c(surprisal_z = 1, zipf_frequency_z = -1 / log2(10), length_z = 1)
best_draws <- goal_c[[best_model]]$draws
stopifnot(all(c("b_Intercept", "sigma", str_c("b_", names(RAW_UNITS))) %in% names(best_draws)))
average_word_rt <- exp(best_draws$b_Intercept + best_draws$sigma^2 / 2)
summarize_draws_ms <- \(x) tibble(estimate = mean(x), lower = quantile(x, 0.025),
                                  upper = quantile(x, 0.975))
best_slopes_ms <- map_dfr(names(RAW_UNITS), \(term) {
  per_unit <- best_draws[[str_c("b_", term)]] / predictor_sds[[term]] * UNIT_SCALES[[term]]
  summarize_draws_ms(average_word_rt * (exp(per_unit) - 1)) |>
    mutate(term = RAW_UNITS[[term]])
}) |>
  mutate(term = fct_inorder(term))
average_rt_summary <- summarize_draws_ms(average_word_rt)
best_slopes_ms_plot <- ggplot(best_slopes_ms, aes(x = estimate, xmin = lower, xmax = upper,
                                                  y = fct_rev(term))) +
  geom_vline(xintercept = 0, color = "grey70") +
  geom_pointrange(color = DECK_PURPLE, size = 0.6, linewidth = 1.2) +
  labs(x = str_c("ms added to an average word (", round(average_rt_summary$estimate), " ms)\n",
                 "by one more unit (posterior mean, 95% interval)"), y = NULL)
save_figure(best_slopes_ms_plot, "best_model_slopes_ms.png", width = 7.5)
message("Average word: ", round(average_rt_summary$estimate), " ms [",
        round(average_rt_summary$lower), ", ", round(average_rt_summary$upper), "]")
best_slopes_ms |>
  mutate(text = str_c(str_replace(term, "\n", " "), ": ", round(estimate, 1), " [",
                      round(lower, 1), ", ", round(upper, 1), "]")) |>
  pull(text) |>
  walk(message)

# Children and adults on one plot: the same curves as gam_surprisal_children.png and
# gam_surprisal_adults.png, each group's linear fit dashed in dark grey (in the group's own
# color it vanishes into the curve where the GAM is straight). No rugs:
# two overlaid rugs would hide each other.
GAM_GROUP_COLORS <- c("Children" = DECK_PURPLE, "Adults (NS-Maze)" = ADULT_BLUE)
both_gam_curves <- bind_rows(Children = child_gam_fits$curves,
                             `Adults (NS-Maze)` = adult_gam_fits$curves, .id = "group") |>
  mutate(group = factor(group, levels = names(GAM_GROUP_COLORS)))
both_gam_plot <- ggplot(both_gam_curves, aes(x = bits, color = group, fill = group)) +
  geom_ribbon(aes(ymin = lower, ymax = upper), color = NA, alpha = 0.2) +
  geom_line(aes(y = fit), linewidth = 1.3) +
  geom_line(aes(y = linear_fit, group = group), color = "grey30", linewidth = 0.8,
            linetype = "dashed") +
  facet_wrap(~ term) +
  coord_cartesian(xlim = GAM_XLIM, ylim = GAM_YLIM) +
  scale_color_manual(values = GAM_GROUP_COLORS, aesthetics = c("color", "fill")) +
  theme(panel.spacing.x = unit(1.5, "lines")) +
  labs(x = "Surprisal (bits)", y = "RT (ms)", color = NULL, fill = NULL)
save_figure(both_gam_plot, "gam_surprisal_children_adults.png")

# ---- poster (write-ups/matter_of_minds_2026_10/poster/): accuracy groups and story-to-story RT ----
# Drawn at the size they are shown on the poster, with poster-sized text, so they are not
# scaled down in LaTeX. Results-column figures beside text are 6.4 in wide (must match
# \resultfigwidth in poster.tex), about 45% of the column.
POSTER_FIG_WIDTH <- 6.4
poster_theme <- theme_minimal(base_size = 22, base_family = FONT) +
  theme(panel.grid.minor = element_blank(), legend.position = "none")
save_poster_figure <- function(plot, name, height) {
  # PDF (vector), with cairo so the Lato text is embedded: sharp at any size on screen
  ggsave(file.path(OUT_DIR, name), plot, width = POSTER_FIG_WIDTH, height = height,
         device = cairo_pdf, bg = "white")
}

# Children's speed and accuracy, each accuracy group labeled beside its points, as the
# callouts on the "Did children do the study accurately?" slide. 9:5. The y axis starts
# at chance (50%), so first check that no session is below it, which would be dropped.
stopifnot(min(session_speed$accuracy) >= 0.5)
ACCURACY_GROUP_LABELS <- tibble(
  group = factor(names(ACCURACY_GROUP_COLORS), levels = names(ACCURACY_GROUP_COLORS)),
  label = c("doing the\ntask well", "???", "button\nmashing"),
  geometric_mean_rt = c(330, 330, 200),
  accuracy = c(0.93, 0.72, 0.6)
)
speed_accuracy_poster <- speed_accuracy_base(session_speed) +
  geom_text(data = ACCURACY_GROUP_LABELS, aes(label = label), family = FONT, size = 6,
            lineheight = 0.85, fontface = "bold") +
  annotate("text", x = max(session_speed$geometric_mean_rt), y = 0.5, label = "chance",
           hjust = 1, vjust = -0.4, family = FONT, size = 5.5, color = "grey30") +
  # replaces the base plot's y scale (40% to 100%)
  scale_y_continuous(limits = c(0.5, 1), labels = scales::label_percent(),
                     expand = expansion(mult = c(0, 0.05))) +
  poster_theme
save_poster_figure(speed_accuracy_poster, "poster_speed_accuracy.pdf",
                   height = POSTER_FIG_WIDTH * 5 / 9)

# Overall RT on the whale vs. the dinosaur story, one point per child (as on the "Overall RT"
# slide; r is rt_r from there). The whale story's RTs span the wider range, so it goes on
# the (longer) x axis. Each axis covers its own story's range; the grey diagonal is equal
# RT on both stories. Colored by the story read first, labeled directly instead of with a
# legend: whichever story came first is the slower one, so each color sits on the side of
# the diagonal where its first story is slower (whales first: below; dinosaurs first:
# above). r goes in the bottom-right corner. 9:5, like the accuracy plot.
whale_rt_range <- exp(range(story_rt$whales))
dinosaur_rt_range <- exp(range(story_rt$dinosaurs))
stopifnot(diff(log(whale_rt_range)) > diff(log(dinosaur_rt_range)))
FIRST_STORY_LABELS <- tibble(
  first_story = c("dinosaurs", "whales"),
  label = c("dinosaurs\nread first", "whales\nread first"),
  x = c(whale_rt_range[1], whale_rt_range[2]), y = c(1400, 1000), hjust = c(0, 1)
)
message("Poster: whale vs. dinosaur story log RT, r = ", round(rt_r, 2), "; ",
        sum(if_else(story_rt$first_story == "dinosaurs", story_rt$dinosaurs > story_rt$whales,
                    story_rt$whales > story_rt$dinosaurs)),
        " of ", nrow(story_rt), " children slower on the story they read first")
story_reliability_poster <- ggplot(story_rt, aes(x = exp(whales), y = exp(dinosaurs),
                                                 color = first_story)) +
  geom_abline(color = "grey60") +
  geom_point(alpha = 0.75, size = 2.2) +
  geom_text(data = FIRST_STORY_LABELS, aes(x = x, y = y, label = label, hjust = hjust),
            family = FONT, size = 6, lineheight = 0.85, fontface = "bold") +
  annotate("text", x = whale_rt_range[2], y = dinosaur_rt_range[1],
           label = str_c("r = ", round(rt_r, 2)), hjust = 1, vjust = 0, family = FONT,
           size = 7) +
  scale_x_log10(limits = whale_rt_range, breaks = c(700, 1000, 1400, 2000)) +
  scale_y_log10(limits = dinosaur_rt_range, breaks = c(700, 1000, 1400)) +
  scale_color_manual(values = STORY_COLORS) +
  labs(x = "Whale story RT (ms)", y = "Dinosaur story\nRT (ms)") +
  poster_theme +
  # room at the right for the last x tick label ("2000"), which sits at the panel's edge
  theme(plot.margin = margin(5.5, 18, 5.5, 5.5))
save_poster_figure(story_reliability_poster, "poster_story_reliability.pdf",
                   height = POSTER_FIG_WIDTH * 5 / 9)
