# Coefficient plot of the exploratory full-predictors model
# (x_full_predictors_linear_lognormal in analysis/models/fit_prereg_models.R).
# Reads the coefficients from brms's printed summary in the fit's SLURM log,
# copied back from Engaging to analysis/cluster/logs/: loading the 350 MB fit
# needs rstan, which doesn't load on Engaging, and more memory than the laptop has.
# The log rounds to two decimals.
#
# Run from the project root:  Rscript analysis/deprecated/full_model_fixed_effects.R
# Writes analysis/deprecated/full_model_fixed_effects.png.

library(tidyverse)
library(here)

FIT_LOG <- here("analysis", "cluster", "logs", "fit_kid-maze-fit_27890660.out")
OUTPUT_PATH <- here("analysis", "deprecated", "full_model_fixed_effects.png")

log_lines <- read_lines(FIT_LOG)
# brms prints the coefficients table once (estimates block, then a Rhat/ESS block)
start <- which(log_lines == "Regression Coefficients:")
stopifnot(length(start) == 1)
block <- log_lines[(start + 2):(start + 14)]
fixed <- tibble(line = block) |>
  mutate(term = str_extract(line, "^\\S+"),
         numbers = str_extract_all(str_remove(line, "^\\S+"), "-?[0-9.]+")) |>
  mutate(estimate = map_dbl(numbers, \(x) as.numeric(x[1])), se = map_dbl(numbers, \(x) as.numeric(x[2])),
         lower = map_dbl(numbers, \(x) as.numeric(x[3])), upper = map_dbl(numbers, \(x) as.numeric(x[4]))) |>
  select(-line, -numbers)
stopifnot(nrow(fixed) == 13, fixed$term[1] == "eta_Intercept", !anyNA(fixed),
          all(str_starts(fixed$term, "eta_")))

labels <- c(
  eta_surprisal_z = "Surprisal", eta_probability_z = "Probability", eta_zipf_frequency_z = "Frequency",
  eta_length_z = "Length", `eta_zipf_frequency_z:length_z` = "Frequency × length",
  eta_prev_surprisal_z = "Surprisal", eta_prev_zipf_frequency_z = "Frequency", eta_prev_length_z = "Length",
  `eta_prev_zipf_frequency_z:prev_length_z` = "Frequency × length",
  eta_word_in_story_z = "Word in story", eta_story_order_c = "Read second",
  `eta_word_in_story_z:story_order_c` = "Word in story × read second")
groups <- c(rep("Current word", 5), rep("Previous word (spillover)", 4), rep("Position in task", 3))
plot_data <- fixed |> filter(term != "eta_Intercept") |>
  mutate(label = labels[term], group = groups[match(term, names(labels))]) |>
  mutate(group = factor(group, levels = unique(groups)),
         label = fct_rev(factor(label, levels = unique(labels[names(labels)]))))
stopifnot(!anyNA(plot_data$label), !anyNA(plot_data$group))

intercept <- fixed |> filter(term == "eta_Intercept")
p <- ggplot(plot_data, aes(x = estimate, y = label)) +
  geom_vline(xintercept = 0, color = "grey55", linewidth = 0.4) +
  geom_linerange(aes(xmin = lower, xmax = upper), color = "#3b6fb6", linewidth = 0.5) +
  geom_linerange(aes(xmin = estimate - se, xmax = estimate + se), color = "#3b6fb6", linewidth = 1.6) +
  geom_point(color = "#3b6fb6", size = 2.4) +
  facet_grid(group ~ ., scales = "free_y", space = "free_y") +
  labs(x = "Effect on RT (ms per SD; story order: read second vs. first)", y = NULL,
       title = "Full-predictors linear-lognormal model: fixed effects",
       subtitle = str_c("Point = posterior mean, thick bar = ±1 SE, thin bar = 95% CI.\n",
                        "Intercept ", round(intercept$estimate), " ms (SE ", round(intercept$se), "), not shown. ",
                        "85,763 words, 167 children.")) +
  theme_minimal(base_size = 12) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.y = element_blank(),
        strip.text.y = element_text(angle = 0, hjust = 0, face = "bold"),
        plot.title.position = "plot", plot.subtitle = element_text(color = "grey30"),
        plot.background = element_rect(fill = "white", color = NA))
ggsave(OUTPUT_PATH, p, width = 9, height = 5.5, dpi = 150)
message("Wrote ", OUTPUT_PATH)
