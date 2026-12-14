// Pooled version of the per-session guessing HMM in analysis/deprecated/guessing_hmm.R
// (same states, constraints and parameters; see that file's header). Each
// session's 12 parameters come from a normal population distribution per
// parameter, so a session with little guessing borrows its guessing
// parameters from the others. Driven by analysis/deprecated/guessing_hmm_pooled.R,
// which documents the parameter order and passes the priors.
functions {
  // States: 1 is reading, 2..(min_guessing_run + 1) are the guessing
  // sub-states; as guessing_transition() in guessing_hmm.R.
  matrix guessing_transition(real stay_reading, real stay_guessing, int min_guessing_run) {
    int n_states = min_guessing_run + 1;
    matrix[n_states, n_states] transition = rep_matrix(0, n_states, n_states);
    transition[1, 1] = stay_reading;
    transition[1, 2] = 1 - stay_reading;
    for (state in 2:(n_states - 1)) transition[state, state + 1] = 1;
    transition[n_states, 1] = 1 - stay_guessing;
    transition[n_states, n_states] = stay_guessing;
    return transition;
  }

  // Log density of each word in each state: rows are states, columns words.
  matrix state_log_densities(vector theta, array[] int correct, vector log_rt, vector position,
                             vector read_second, vector difficulty, int min_guessing_run) {
    int n = num_elements(log_rt);
    vector[n] read_mean = theta[3] + theta[4] * position + theta[5] * read_second
                          + theta[6] * (position .* read_second);
    vector[n] p_read = 0.5 + 0.5 * inv_logit(theta[1] + theta[2] * difficulty);
    real read_sd = exp(theta[7]);
    real guess_mean = min(read_mean) - exp(theta[8]);
    real guess_sd = exp(theta[9]);
    vector[n] is_correct = to_vector(correct);
    row_vector[n] read_lp = (is_correct .* log(p_read) + (1 - is_correct) .* log1m(p_read)
                             - 0.5 * square((log_rt - read_mean) / read_sd) - log(read_sd))';
    row_vector[n] guess_lp = (log(0.5) - 0.5 * square((log_rt - guess_mean) / guess_sd) - log(guess_sd))';
    matrix[min_guessing_run + 1, n] log_densities;
    log_densities[1] = read_lp;
    for (state in 2:(min_guessing_run + 1)) log_densities[state] = guess_lp;
    // the normal's -0.5 log(2 pi), the same for every state, is left out
    return log_densities;
  }

  vector start_probabilities(real start_guessing, int min_guessing_run) {
    vector[min_guessing_run + 1] start = rep_vector(0, min_guessing_run + 1);
    start[1] = 1 - start_guessing;
    start[2] = start_guessing;
    return start;
  }

  real session_slice_log_likelihood(array[] int session_slice, int slice_start, int slice_end,
                                    matrix session_parameters, array[] int first_word,
                                    array[] int n_session_words, array[] int correct, vector log_rt,
                                    vector position, vector read_second, vector difficulty,
                                    int min_guessing_run) {
    real total = 0;
    for (session in session_slice) {
      int first = first_word[session];
      int last = first + n_session_words[session] - 1;
      vector[12] theta = session_parameters[, session];
      matrix[min_guessing_run + 1, n_session_words[session]] log_densities = state_log_densities(
        theta, correct[first:last], log_rt[first:last], position[first:last],
        read_second[first:last], difficulty[first:last], min_guessing_run);
      total += hmm_marginal(log_densities,
                            guessing_transition(inv_logit(theta[10]), inv_logit(theta[11]), min_guessing_run),
                            start_probabilities(inv_logit(theta[12]), min_guessing_run));
    }
    return total;
  }
}
data {
  int<lower=1> n_sessions;
  int<lower=1> n_words;
  // each session's words are contiguous, in reading order
  array[n_sessions] int<lower=1, upper=n_words> first_word;
  array[n_sessions] int<lower=1> n_session_words;
  array[n_words] int<lower=0, upper=1> correct;
  vector[n_words] log_rt;
  vector[n_words] position;
  vector[n_words] read_second;
  vector[n_words] difficulty;
  int<lower=1> min_guessing_run;
  real<lower=1> stay_prior_strength;
  real<lower=1> read_accuracy_prior_strength;
  // priors on the population means and SDs, in the parameter order of guessing_hmm_pooled.R
  vector[12] population_mean_prior_mean;
  vector<lower=0>[12] population_mean_prior_sd;
  vector<lower=0>[12] population_sd_prior_sd;
  int<lower=1> grainsize;
}
transformed data {
  array[n_sessions] int sessions = linspaced_int_array(n_sessions, 1, n_sessions);
}
parameters {
  vector[12] population_mean;
  vector<lower=0>[12] population_sd;
  matrix[12, n_sessions] session_z;
}
transformed parameters {
  // non-centered: session parameter = population mean + population SD * z
  matrix[12, n_sessions] session_parameters = rep_matrix(population_mean, n_sessions)
                                              + diag_pre_multiply(population_sd, session_z);
}
model {
  population_mean ~ normal(population_mean_prior_mean, population_mean_prior_sd);
  population_sd ~ normal(0, population_sd_prior_sd);
  to_vector(session_z) ~ std_normal();
  // The stay penalty of guessing_hmm.R, for every session: the Beta(stay_prior_strength, 1) log
  // density of both stay probabilities, added on the logit scale without a Jacobian, as there.
  target += (stay_prior_strength - 1)
            * (sum(log_inv_logit(session_parameters[10])) + sum(log_inv_logit(session_parameters[11])));
  // The reading-accuracy penalty of guessing_hmm.R, likewise: Beta(read_accuracy_prior_strength, 1)
  // on q, where reading accuracy on an average word is 0.5 + 0.5 q.
  target += (read_accuracy_prior_strength - 1) * sum(log_inv_logit(session_parameters[1]));
  target += reduce_sum(session_slice_log_likelihood, sessions, grainsize, session_parameters, first_word,
                       n_session_words, correct, log_rt, position, read_second, difficulty, min_guessing_run);
}
