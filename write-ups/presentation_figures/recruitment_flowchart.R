# Slide flowchart: how a child ends up doing study 1.
# Ways families first hear about Children Helping Science (CHS) -> CHS account ->
# child in our age range -> family gets a message about our study -> chooses to take part.
#
# Everything is drawn in ggplot on an inch grid the size of the slide's content
# area (as in figures_oct30.R), so boxes can be moved or relabelled by editing
# the `channels` and `steps` tables below.
#
# Run from the project root:  Rscript write-ups/presentation_figures/recruitment_flowchart.R
# Writes write-ups/presentation_figures/recruitment_flowchart.png

library(tidyverse)
library(here)

DECK_PURPLE <- "#483D8B"  # the bars in the slide theme
FIG_WIDTH <- 9            # slide content area, inches (as in figures_oct30.R)
FIG_HEIGHT <- 4.1
FONT <- "Lato"
OUT_DIR <- here("write-ups", "presentation_figures")
dir.create(OUT_DIR, showWarnings = FALSE)

# ---- entry channels ----
# Shares are of the 185 study 1 families, from the free-text CHS survey question
# "How did you hear about Lookit?", hand-coded in analysis/reports/demographics.Rmd
# (code_referrer()); see analysis/docs/chs_population_notes.md, "How they heard about CHS".
# They are hard-coded because the demographic download is identifiable and not in
# the repo. This records how the family first came to CHS, not how they found our study.
channels <- tribble(
  ~label,                                      ~percent,
  "Facebook / social media",                   27,
  "Another lab or study\n(university pools, e.g. NYU, Stanford)", 19,
  "Friend or family",                          14,
  "Web search",                                 9,
  "CHS site, email, or other",                 10,  # CHS itself 4 + email 4 + other 2
  "Unknown / left blank",                      23
)
stopifnot(sum(channels$percent) == 102)  # notes' rounded shares; 100 +/- rounding

# ---- steps on CHS (left to right) ----
steps <- tribble(
  ~label,
  "Family has\na CHS account",
  "Child is in\nour age range\n(8–12)",
  "Family gets a\nmessage about\nour study",
  "Chooses to\ntake part\n(185 families)"
)

# ---- layout (inches) ----
CHANNEL_X <- c(0.05, 2.6)             # left and right edges of the channel boxes
CHANNEL_TOP <- 3.6
CHANNEL_HEIGHT <- 0.5
CHANNEL_GAP <- 0.1
STEP_WIDTH <- 1.25
STEP_HEIGHT <- 1.3
STEP_Y <- (CHANNEL_TOP - (nrow(channels) * (CHANNEL_HEIGHT + CHANNEL_GAP) - CHANNEL_GAP) / 2)
STEP_LEFT_FIRST <- 3.1
STEP_SPACING <- 1.48                  # left edge to left edge

channel_boxes <- channels |>
  mutate(ymax = CHANNEL_TOP - (row_number() - 1) * (CHANNEL_HEIGHT + CHANNEL_GAP),
         ymin = ymax - CHANNEL_HEIGHT,
         xmin = CHANNEL_X[1], xmax = CHANNEL_X[2],
         text = str_c(label, "  ", percent, "%"))

step_boxes <- steps |>
  mutate(xmin = STEP_LEFT_FIRST + (row_number() - 1) * STEP_SPACING,
         xmax = xmin + STEP_WIDTH,
         ymin = STEP_Y - STEP_HEIGHT / 2, ymax = STEP_Y + STEP_HEIGHT / 2,
         is_last = row_number() == n())
stopifnot(max(step_boxes$xmax) <= FIG_WIDTH, min(channel_boxes$ymin) >= 0)

channel_arrows <- channel_boxes |>
  transmute(x = xmax, y = (ymin + ymax) / 2,
            xend = step_boxes$xmin[1], yend = STEP_Y)
step_arrows <- tibble(x = head(step_boxes$xmax, -1), xend = tail(step_boxes$xmin, -1),
                      y = STEP_Y, yend = STEP_Y)
ARROW <- arrow(length = unit(0.08, "inches"), type = "closed")

flowchart <- ggplot() +
  geom_segment(data = channel_arrows, aes(x, y, xend = xend, yend = yend),
               color = "grey60", linewidth = 0.5, arrow = ARROW) +
  geom_segment(data = step_arrows, aes(x, y, xend = xend, yend = yend),
               color = DECK_PURPLE, linewidth = 0.9, arrow = ARROW) +
  geom_rect(data = channel_boxes, aes(xmin = xmin, xmax = xmax, ymin = ymin, ymax = ymax),
            fill = "grey95", color = "grey60") +
  geom_text(data = channel_boxes, aes(x = (xmin + xmax) / 2, y = (ymin + ymax) / 2, label = text),
            family = FONT, size = 3.4, lineheight = 0.9) +
  geom_rect(data = step_boxes, aes(xmin = xmin, xmax = xmax, ymin = ymin, ymax = ymax,
                                   fill = is_last),
            color = DECK_PURPLE, linewidth = 0.8) +
  geom_text(data = step_boxes, aes(x = (xmin + xmax) / 2, y = STEP_Y, label = label,
                                   color = is_last),
            family = FONT, size = 4.3, lineheight = 0.95) +
  annotate("text", x = CHANNEL_X[1], y = CHANNEL_TOP + 0.25, hjust = 0,
           label = "How families first heard about CHS", family = FONT,
           fontface = "bold", size = 4.4) +
  annotate("text", x = mean(c(step_boxes$xmin[1], max(step_boxes$xmax))), y = CHANNEL_TOP + 0.25,
           label = "On Children Helping Science", family = FONT,
           fontface = "bold", size = 4.4, color = DECK_PURPLE) +
  scale_fill_manual(values = c(`FALSE` = "white", `TRUE` = DECK_PURPLE), guide = "none") +
  scale_color_manual(values = c(`FALSE` = "black", `TRUE` = "white"), guide = "none") +
  coord_fixed(xlim = c(0, FIG_WIDTH), ylim = c(0, FIG_HEIGHT), expand = FALSE) +
  theme_void()

ggsave(file.path(OUT_DIR, "recruitment_flowchart.png"), flowchart,
       width = FIG_WIDTH, height = FIG_HEIGHT, dpi = 300, bg = "white")
