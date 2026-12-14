# How words are binned for the posterior-prediction plots of the pre-registered
# models. Used by analysis/models/summarise_prereg_fits.R (predicted means per bin) and
# analysis/reports/prereg_models.Rmd (observed means per bin), so both use one copy.

# Surprisal and frequency are binned into deciles; length into 1, 2, ..., 10+ characters.
N_QUANTILE_BINS <- 10
MAX_LENGTH_BIN <- 10

BINNED_PREDICTORS <- tibble::tibble(
  role = c("predictability", "frequency", "length"),
  x_label = c("surprisal (bits)", "log10 frequency", "length (characters)")
)

# One row per word per binned predictor. `row` is the word's row in model_data
# (and so its column in a brms prediction matrix). The x position of a bin is
# the mean of its words on the predictor's log scale, the same for every model.
make_word_bins <- function(model_data) {
  words <- dplyr::mutate(model_data, row = dplyr::row_number())
  word_bins <- dplyr::bind_rows(
    dplyr::transmute(words, row, story, rt, role = "predictability", x = surprisal,
                     bin = dplyr::ntile(surprisal, N_QUANTILE_BINS)),
    dplyr::transmute(words, row, story, rt, role = "frequency", x = zipf_frequency,
                     bin = dplyr::ntile(zipf_frequency, N_QUANTILE_BINS)),
    dplyr::transmute(words, row, story, rt, role = "length", x = length,
                     bin = pmin(length, MAX_LENGTH_BIN))
  )
  stopifnot(nrow(word_bins) == 3 * nrow(model_data), !anyNA(word_bins$bin))
  word_bins
}
