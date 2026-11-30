@~/.claude/project-types/experiment.md

Adult version of expt 1, for Prolific (plan: `~/notes/claude/Kid-maze adult control plan.md`).
Started on 2026-11-16 as a copy of `experiment/expt1/`. Same practice, passages,
distractors, pictures, progress bar and pause/stop; what differs:
- text consent (CPL Prolific consent) and a "designed for children" note instead of
  CHS video consent/assent; the "Parents:" lines are removed from the instructions;
- adult survey (`survey.js`) and debrief instead of the kid exit survey and parent debrief;
- pause/resume/stop are logged (`controls.js`) and submitted as `control_events`;
- data go to Proliferate (`submit.js`, `proliferate.js`); a stopped participant is
  told to return the study instead of being redirected to the completion URL.
  Without Proliferate's `experiment_id`/`participant_id` in the URL the upload
  fails loudly (message to the participant, thrown error); for a local run that
  shows the data instead of uploading, add `?debug` to the URL (`experiment.js`
  turns it into `uploadMode: "show-only"`). `?debug&skip_stories` also leaves out
  both stories (`url_options.js`; `skip_stories` without `debug` throws). `proliferate.js` and its test are
  copies of jspsych-maze's `source/src/` (commit 2fead98);
- images are bundled with the build (`images.js`), not loaded from GitHub;
- `maze.js`, `maze_helper.js` and their tests are copies of jspsych-maze's
  `source/src/` (commit a104656, which ignores keypresses made before a word's
  listener was installed). Fix task code there and copy it here.

`src/passages.js` and `src/practice_distractors.js` are generated: don't edit
them by hand. For now they are expt 1's copies; regenerate them for this
experiment with `stimuli-build/build_stimuli.py --output experiment/expt1_adult/src/passages.js`.
