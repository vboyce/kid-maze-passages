# Slide versions of study 1 figures, plus one adult (NS-Maze) figure, for the
# 5-minute Matter of Minds talk (Oct 30, 2026). The children's data steps copy
# analysis/reports/study1_analysis.Rmd (chunks accuracy, speed-accuracy, analysis-sample,
# rt-by-age, gam-data, gam-curves); the adult GAM copies the adult steps of
# analysis/reports/adult_child_comparison.Rmd (chunks before "gam", and "gam").
# Only the plotting differs: no plot titles (the slide title carries the message),
# large Lato text, the deck's purple, and a size that fills a slide's content area.
#
# Sections 6 and 7 are for the poster (write-ups/matter_of_minds_2026_10/poster/): both groups on one chart,
# and the adults alone. Section 8 is a two-step slide reveal: children, then + adults.
#
# Run from the project root:  Rscript write-ups/matter_of_minds_2026_10/figures_oct30.R
# Writes PNGs (slides) and PDFs (poster) to write-ups/matter_of_minds_2026_10/figures/.

library(tidyverse)
library(here)
source(here("analysis", "data_prep", "exclusions.R"))

DECK_PURPLE <- "#483D8B"  # the bars in the slide theme
ADULT_BLUE <- "#2a78d6"   # SERIES_COLOR in analysis/reports/study1_analysis.Rmd
# The content area between the slide's bars is about 9 x 4.1 in.
FIG_WIDTH <- 9
FIG_HEIGHT <- 4.1
OUT_DIR <- here("write-ups", "matter_of_minds_2026_10", "figures")
dir.create(OUT_DIR, showWarnings = FALSE)

theme_set(theme_minimal(base_size = 20, base_family = "Lato") +
            theme(panel.grid.minor = element_blank()))

save_slide_figure <- function(plot, name) {
  ggsave(file.path(OUT_DIR, name), plot, width = FIG_WIDTH, height = FIG_HEIGHT,
         dpi = 300, bg = "white")
}

# ---- data (as in study1_analysis.Rmd) ----
sessions <- read_csv(here("data", "expt1", "sessions.csv"), show_col_types = FALSE)
maze <- read_csv(here("data", "expt1", "maze.csv"), show_col_types = FALSE)
word_predictors <- read_csv(here("analysis", "predictors", "output", "word_predictors.csv"), show_col_types = FALSE)
stopifnot(!anyDuplicated(sessions$session), all(maze$session %in% sessions$session))

passage_words <- maze |> filter(!is_practice)
session_accuracy <- compute_session_accuracy(passage_words) |>
  left_join(sessions, by = "session")
exclusion_flags <- compute_exclusion_flags(sessions, session_accuracy)
analysis_sessions <- select_analysis_sessions(exclusion_flags)
analysis_words <- select_analysis_words(passage_words, analysis_sessions)
rt_words <- select_rt_words(analysis_words)

# ---- 1. speed and accuracy: children can do the task ----
# Sessions with none of the applied exclusions except low accuracy: they finished
# both stories and aren't repeats. So the ones at or above 80% are exactly the
# analysis sample, and the ones below are those excluded only for accuracy.
NON_ACCURACY_EXCLUSIONS <- setdiff(names(APPLIED_EXCLUSIONS), "low_accuracy")
speed_accuracy_sessions <- exclusion_flags |>
  filter(if_all(all_of(NON_ACCURACY_EXCLUSIONS), \(flag) !flag)) |>
  pull(session)

# RT is the geometric mean of first selections (correct or not) in the RT range.
session_speed <- passage_words |>
  filter(session %in% speed_accuracy_sessions,
         word_position > 1, rt >= MIN_RT, rt <= MAX_RT) |>
  summarize(geometric_mean_rt = exp(mean(log(rt))), .by = session) |>
  inner_join(session_accuracy, by = "session")
stopifnot(all(is.finite(session_speed$geometric_mean_rt) & session_speed$geometric_mean_rt > 0),
          setequal(session_speed$session, speed_accuracy_sessions),
          all(session_speed$finished_reading),
          !anyDuplicated(session_speed$child),  # one point per child
          setequal(session_speed$session[session_speed$accuracy >= ACCURACY_THRESHOLD],
                   analysis_sessions))

# Points colored by the pre-registered accuracy exclusion threshold (80%).
ACCURACY_COLORS <- setNames(c(DECK_PURPLE, "#eb6834"),
                            c(str_c(ACCURACY_THRESHOLD * 100, "% or above"),
                              str_c("below ", ACCURACY_THRESHOLD * 100, "%")))
# Squarer than the full-width figures; as tall as a slide's content area.
SPEED_ACCURACY_WIDTH <- 5

session_speed <- session_speed |>
  mutate(accuracy_group = factor(if_else(accuracy >= ACCURACY_THRESHOLD,
                                         names(ACCURACY_COLORS)[1], names(ACCURACY_COLORS)[2]),
                                 levels = names(ACCURACY_COLORS)))

speed_accuracy_plot <- ggplot(session_speed,
                              aes(x = geometric_mean_rt, y = accuracy, color = accuracy_group)) +
  geom_hline(yintercept = c(0.5, ACCURACY_THRESHOLD), color = "grey40", linetype = "dashed") +
  # line labels where there are no points: "chance" at the right, "80%" at the left
  annotate("text", x = max(session_speed$geometric_mean_rt), y = 0.5, label = "chance",
           hjust = 1, vjust = -0.5, family = "Lato", size = 6, color = "grey30") +
  annotate("text", x = min(session_speed$geometric_mean_rt), y = ACCURACY_THRESHOLD,
           label = str_c(ACCURACY_THRESHOLD * 100, "%"), hjust = 0, vjust = -0.5,
           family = "Lato", size = 6, color = "grey30") +
  geom_point(size = 3, alpha = 0.7) +
  scale_y_continuous(limits = c(0.4, 1), labels = scales::label_percent()) +
  scale_color_manual(values = ACCURACY_COLORS) +
  labs(x = "Per-child RT (ms)", y = "Accuracy", color = NULL) +
  theme(legend.position = "top", legend.margin = margin(0, 0, 0, 0),
        legend.box.spacing = unit(0, "pt"))
ggsave(file.path(OUT_DIR, "speed_accuracy.png"), speed_accuracy_plot,
       width = SPEED_ACCURACY_WIDTH, height = FIG_HEIGHT, dpi = 300, bg = "white")
message("Speed-accuracy: ", str_flatten_comma(str_c(table(session_speed$accuracy_group), " ",
                                                    names(ACCURACY_COLORS))))

# ---- 2. RT by age ----
session_rt <- rt_words |>
  summarize(geometric_mean_rt = exp(mean(log(rt))), .by = session) |>
  left_join(sessions |> select(session, age_months), by = "session")
stopifnot(!anyNA(session_rt$age_months))

rt_by_age_plot <- ggplot(session_rt, aes(x = age_months / 12, y = geometric_mean_rt)) +
  geom_point(color = DECK_PURPLE, size = 3, alpha = 0.7) +
  geom_smooth(method = "lm", formula = y ~ x, color = "grey30", linewidth = 0.9) +
  scale_y_log10(breaks = scales::breaks_log(n = 6)) +
  labs(x = "Age (years)", y = "Time per word\n(ms, log scale)")
save_slide_figure(rt_by_age_plot, "rt_by_age.png")

# ---- 3. Children: word means for the surprisal GAM (section 5) ----
gam_predictors <- word_predictors |>
  arrange(topic, sentence, word_position) |>
  mutate(across(c(length, zipf_frequency, surprisal), lag, .names = "prev_{.col}"), .by = topic)

gam_word_means <- analysis_words |>
  arrange(session, passage, sentence, word_position) |>
  mutate(after_mistake = lag(cumsum(correct == 0), default = 0) > 0,
         .by = c(session, passage, sentence)) |>
  filter(correct == 1, !after_mistake, rt >= MIN_RT, rt <= MAX_RT) |>
  summarize(rt = mean(rt), children = n(), .by = c(topic, sentence, word_position)) |>
  left_join(gam_predictors |> select(-word, -n_tokens), by = c("topic", "sentence", "word_position")) |>
  mutate(surprisal_bits = surprisal,
         across(c(surprisal, length, zipf_frequency, prev_surprisal, prev_length, prev_zipf_frequency),
                \(x) x - mean(x)))
stopifnot(!anyNA(gam_word_means),
          !anyDuplicated(select(gam_word_means, topic, sentence, word_position)))

# ---- 4. Adults (NS-Maze): word means for the same GAM ----
# Like NS-Maze (Boyce & Levy 2023) Figure 4, GPT-2 x current word panel, but refit:
# surprisals are from analysis/predictors/gpt2_word_predictors.py (GPT-2 small, sliding window), and
# the word selection is that of adult_child_comparison.Rmd. Readers below
# ACCURACY_THRESHOLD are dropped; RTs are first selections, correct, before any
# mistake in the sentence, in range, with a frequency for the word and previous word.
nsmaze <- read_csv(here("data", "nsmaze", "maze.csv"), show_col_types = FALSE)
nsmaze_predictors <- read_csv(here("analysis", "predictors", "output", "nsmaze_word_predictors.csv"),
                              show_col_types = FALSE) |>
  arrange(topic, sentence, word_position) |>
  mutate(across(c(length, zipf_frequency, surprisal), lag, .names = "prev_{.col}"), .by = topic)

adult_kept <- nsmaze |>
  filter(word_num > 0) |>
  summarize(accuracy = mean(correct), .by = subject) |>
  filter(accuracy >= ACCURACY_THRESHOLD) |>
  pull(subject)

adult_word_means <- nsmaze |>
  filter(subject %in% adult_kept) |>
  arrange(subject, sentence, word_num) |>
  mutate(after_mistake = lag(cumsum(correct == 0), default = 0) > 0,
         .by = c(subject, story, sentence)) |>
  mutate(word_position = word_num + 1L) |>
  filter(word_position > 1, correct == 1, !after_mistake, rt >= MIN_RT, rt <= MAX_RT) |>
  left_join(nsmaze_predictors |> select(-word, -n_tokens),
            by = c("story" = "topic", "sentence", "word_position")) |>
  filter(!is.na(zipf_frequency), !is.na(prev_zipf_frequency)) |>
  summarize(rt = mean(rt), readers = n(),
            across(c(surprisal, length, zipf_frequency, prev_surprisal, prev_length,
                     prev_zipf_frequency), first),
            .by = c(story, sentence, word_position)) |>
  mutate(surprisal_bits = surprisal,
         across(c(surprisal, length, zipf_frequency, prev_surprisal, prev_length, prev_zipf_frequency),
                \(x) x - mean(x)))
stopifnot(!anyNA(adult_word_means),
          !anyDuplicated(select(adult_word_means, story, sentence, word_position)))

# ---- 5. RT by current-word surprisal: GAM curve plus a linear fit, kids and adults ----
# The GAM is that of both Rmds. The linear fit is the same model with a linear
# current-word surprisal term, so only the shape of the surprisal effect differs.
# Kids and adults are drawn by the same function, so the figures match in style.
SMOOTH_GAM <- rt ~ s(surprisal) + s(prev_surprisal) + te(zipf_frequency, length) +
  te(prev_zipf_frequency, prev_length)
LINEAR_GAM <- rt ~ surprisal + s(prev_surprisal) + te(zipf_frequency, length) +
  te(prev_zipf_frequency, prev_length)
LABEL_BITS <- 14  # where the "linear" label goes along the dashed line
# Square, as tall as a slide's content area.
GAM_FIG_SIZE <- FIG_HEIGHT

# Predicted RT across current-word surprisal (from its minimum to its 99th
# percentile), the other predictors at their means (0, since they are centered).
fit_surprisal_curves <- function(word_means) {
  smooth <- mgcv::gam(SMOOTH_GAM, data = word_means, method = "REML")
  linear <- mgcv::gam(LINEAR_GAM, data = word_means, method = "REML")
  bits_to_centered <- \(bits) bits - mean(word_means$surprisal_bits)
  grid_at <- \(centered) tibble(surprisal = centered, prev_surprisal = 0, zipf_frequency = 0,
                                length = 0, prev_zipf_frequency = 0, prev_length = 0)
  grid <- grid_at(seq(min(word_means$surprisal), quantile(word_means$surprisal, 0.99),
                      length.out = 200))
  pred <- predict(smooth, grid, se.fit = TRUE)
  label_grid <- grid_at(bits_to_centered(LABEL_BITS))
  list(smooth = smooth, linear = linear,
       curve = tibble(bits = grid$surprisal + mean(word_means$surprisal_bits),
                      fit = pred$fit,
                      lower = fit - 1.96 * pred$se.fit,
                      upper = fit + 1.96 * pred$se.fit,
                      linear_fit = predict(linear, grid)),
       label = tibble(bits = LABEL_BITS, linear_fit = predict(linear, label_grid),
                      smooth_fit = predict(smooth, label_grid)))
}

plot_surprisal_curves <- function(fits, word_means, xlim, ylim, color = DECK_PURPLE) {
  # Put the "linear" label on the side of the dashed line away from the smooth curve.
  # The line rises, so a label above it extends left and one below it extends right,
  # keeping the text off the line.
  label_below <- fits$label$linear_fit < fits$label$smooth_fit
  ggplot(fits$curve, aes(x = bits)) +
    geom_ribbon(aes(ymin = lower, ymax = upper), fill = color, alpha = 0.2) +
    geom_line(aes(y = linear_fit), color = "grey40", linewidth = 1, linetype = "dashed") +
    annotate("text", x = fits$label$bits, y = fits$label$linear_fit, label = "linear",
             hjust = if (label_below) 0 else 1, vjust = if (label_below) 1.6 else -0.6,
             family = "Lato", size = 6, color = "grey30") +
    geom_line(aes(y = fit), color = color, linewidth = 1.3) +
    geom_rug(data = word_means, aes(x = surprisal_bits), inherit.aes = FALSE,
             alpha = 0.1, length = unit(0.03, "npc")) +
    # the rug runs past the curves (to the most surprising words); show the curves' range
    coord_cartesian(xlim = xlim, ylim = ylim) +
    labs(x = "Surprisal (bits)", y = "RT (ms)")
}

report_fits <- function(group, fits, word_means) {
  message(group, ": ", nrow(word_means), " words; current-word surprisal edf ",
          round(summary(fits$smooth)$s.table["s(surprisal)", "edf"], 1),
          "; linear slope ", round(coef(fits$linear)[["surprisal"]], 1), " ms/bit; ",
          "AIC smooth = ", round(AIC(fits$smooth)), ", linear = ", round(AIC(fits$linear)))
}

child_fits <- fit_surprisal_curves(gam_word_means)
adult_fits <- fit_surprisal_curves(adult_word_means)
# x: the curves' surprisal range; y: the curves, their bands, and the linear fits,
# plus headroom for a "linear" label above a line.
curve_limits <- function(curves) {
  ylim <- range(c(curves$lower, curves$upper, curves$linear_fit))
  list(x = range(curves$bits), y = c(ylim[1], ylim[2] + 0.08 * diff(ylim)))
}
shared_limits <- curve_limits(bind_rows(child_fits$curve, adult_fits$curve))
adult_limits <- curve_limits(adult_fits$curve)

save_gam_figure <- function(plot, name) {
  ggsave(file.path(OUT_DIR, name), plot, width = GAM_FIG_SIZE, height = GAM_FIG_SIZE,
         dpi = 300, bg = "white")
}
# Kids, and adults on the same axes, to compare side by side; adults on their own axes.
save_gam_figure(plot_surprisal_curves(child_fits, gam_word_means,
                                      shared_limits$x, shared_limits$y),
                "child_gam_surprisal.png")
# in blue, so it reads as a different group from the (purple) kids when side by side
save_gam_figure(plot_surprisal_curves(adult_fits, adult_word_means,
                                      shared_limits$x, shared_limits$y, color = ADULT_BLUE),
                "adult_gam_surprisal_shared_axes.png")
save_gam_figure(plot_surprisal_curves(adult_fits, adult_word_means,
                                      adult_limits$x, adult_limits$y),
                "adult_gam_surprisal.png")

# ---- 6. Poster: children and adults on one chart, current-word surprisal ----
# The same fits as above, overlaid: each group's GAM curve (solid, with 95% band) and its
# linear fit (dashed, same color). The children's curve is above the adults' everywhere,
# so each group is labeled at POSTER_LABEL_BITS: children above their band, adults below.
# The curves rise, so the label above extends left and the one below extends right,
# keeping the text off the curves.
# The adults are NS-Maze (Boyce & Levy 2023); the poster cites it below the figure.
POSTER_GROUP_COLORS <- c(Children = DECK_PURPLE, `Adults (prior work)` = ADULT_BLUE)
POSTER_LABEL_BITS <- 8
combined_curves <- bind_rows(child_fits$curve |> mutate(group = "Children"),
                             adult_fits$curve |> mutate(group = "Adults (prior work)")) |>
  mutate(group = factor(group, levels = names(POSTER_GROUP_COLORS)))
combined_labels <- combined_curves |>
  slice_min(abs(bits - POSTER_LABEL_BITS), n = 1, by = group) |>
  mutate(y = if_else(group == "Children", upper, lower),
         vjust = if_else(group == "Children", -0.5, 1.5),
         hjust = if_else(group == "Children", 1, 0))
stopifnot(nrow(combined_labels) == 2,
          all(child_fits$curve$lower > approx(adult_fits$curve$bits, adult_fits$curve$upper,
                                               child_fits$curve$bits, rule = 2)$y))

combined_surprisal_plot <- ggplot(combined_curves, aes(x = bits, color = group, fill = group)) +
  geom_ribbon(aes(ymin = lower, ymax = upper), alpha = 0.2, color = NA) +
  geom_line(aes(y = linear_fit), linewidth = 1, linetype = "dashed") +
  geom_line(aes(y = fit), linewidth = 1.3) +
  geom_text(data = combined_labels, aes(y = y, label = group, vjust = vjust, hjust = hjust),
            family = "Lato", size = 6.5) +
  annotate("text", x = Inf, y = -Inf, label = "dashed: linear fit", hjust = 1.05, vjust = -0.8,
           family = "Lato", size = 5.5, color = "grey30") +
  scale_color_manual(values = POSTER_GROUP_COLORS, aesthetics = c("color", "fill")) +
  labs(x = "Surprisal (bits)", y = "RT (ms)") +
  theme_minimal(base_size = 22, base_family = "Lato") +
  theme(panel.grid.minor = element_blank(), legend.position = "none")
# Poster figures are drawn at the size they are shown, with poster-sized text, so they are
# not scaled down in LaTeX, and are 3:2. They are PDFs (vector, Lato embedded by cairo), so
# they stay sharp at any size on screen. Widths (in) are the poster's: this one sits beside
# its text, as wide as the other results figures (\resultfigwidth in poster.tex).
POSTER_RESULTS_SURPRISAL_WIDTH <- 6.4
ggsave(file.path(OUT_DIR, "surprisal_children_adults.pdf"), combined_surprisal_plot,
       width = POSTER_RESULTS_SURPRISAL_WIDTH, height = POSTER_RESULTS_SURPRISAL_WIDTH * 2 / 3,
       device = cairo_pdf, bg = "white")

# ---- 7. Poster: adults alone (background column) ----
# The adult curve on its own axes, in the adults' blue, as on the Matter of Minds slide
# "Adult sentence processing", but 3:2 to match the results figure. About half the left
# column wide (\backgroundsurprisalwidth in poster.tex).
POSTER_BACKGROUND_SURPRISAL_WIDTH <- 5
adult_poster_plot <- plot_surprisal_curves(adult_fits, adult_word_means,
                                           adult_limits$x, adult_limits$y, color = ADULT_BLUE) +
  theme_minimal(base_size = 22, base_family = "Lato") +
  theme(panel.grid.minor = element_blank())
ggsave(file.path(OUT_DIR, "adult_surprisal_poster.pdf"), adult_poster_plot,
       width = POSTER_BACKGROUND_SURPRISAL_WIDTH,
       height = POSTER_BACKGROUND_SURPRISAL_WIDTH * 2 / 3, device = cairo_pdf, bg = "white")

# ---- 8. Slides: children, then children + adults, for a build-up reveal ----
# Two slide-sized PNGs (Google Slides can't place PDFs) meant to be stacked on one slide:
# the first shows the children only; the second adds the adults. Everything that sets
# the panel's position and scale is the same in both (explicit axis limits from both
# groups' curves, the same breaks, labels and note), so only the curves differ.
plot_reveal <- function(groups) {
  ggplot(filter(combined_curves, group %in% groups),
         aes(x = bits, color = group, fill = group)) +
    geom_ribbon(aes(ymin = lower, ymax = upper), alpha = 0.2, color = NA) +
    geom_line(aes(y = linear_fit), linewidth = 1, linetype = "dashed") +
    geom_line(aes(y = fit), linewidth = 1.3) +
    geom_text(data = filter(combined_labels, group %in% groups),
              aes(y = y, label = group, vjust = vjust, hjust = hjust),
              family = "Lato", size = 6.5) +
    annotate("text", x = Inf, y = -Inf, label = "dashed: linear fit", hjust = 1.05,
             vjust = -0.8, family = "Lato", size = 5.5, color = "grey30") +
    scale_color_manual(values = POSTER_GROUP_COLORS, aesthetics = c("color", "fill")) +
    coord_cartesian(xlim = shared_limits$x, ylim = shared_limits$y) +
    labs(x = "Surprisal (bits)", y = "RT (ms)") +
    theme(legend.position = "none")
}
save_slide_figure(plot_reveal("Children"), "reveal_surprisal_1_children.png")
save_slide_figure(plot_reveal(names(POSTER_GROUP_COLORS)),
                  "reveal_surprisal_2_children_adults.png")

message("Adults: ", length(adult_kept), " of ", n_distinct(nsmaze$subject), " readers kept")
report_fits("Children", child_fits, gam_word_means)
report_fits("Adults", adult_fits, adult_word_means)
