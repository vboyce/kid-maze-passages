/**
 * @title kid-maze-adult
 * @description Maze reading task: expt 1's children's materials, run with adults on Prolific
 * @version 0.1.0
 *
 * @assets assets/
 */

import "../styles/main.scss";
import { initJsPsych } from "jspsych";

import { passages } from "./stimuli.js";
import { buildAdultTimeline } from "./adult_timeline.js";
import { createPauseButton, createStopButton } from "./controls.js";
import { createProgressBar } from "./progress.js";
import { makeSubmitHandlers, prolificIds } from "./submit.js";
import { proliferate } from "./proliferate.js";

const RETURN_STUDY_HTML =
  "<div style='max-width:620px;margin:40px auto;text-align:left;line-height:1.6'>" +
  "<h2>Your responses have been saved.</h2>" +
  "<p>Because you stopped before the end of the study, please <b>return</b> this study on Prolific " +
  "instead of submitting it.</p></div>";

export async function run({ version }) {
  createProgressBar();

  // jsPsych gets its own container so it doesn't clear document.body, which
  // would remove the progress bar.
  const jsPsychContainer = document.createElement("div");
  document.body.appendChild(jsPsychContainer);

  const stopFlag = { stopped: false };
  const controlEvents = [];

  const submitHandlers = makeSubmitHandlers({
    getPayload: () => ({ trials: jsPsych.data.get().values(), control_events: controlEvents }),
    submit: proliferate.submit,
    // ?debug is for local test runs: the data is shown on the page, not uploaded.
    uploadMode: new URLSearchParams(window.location.search).has("debug") ? "show-only" : "upload",
    sendBeacon: (url, form) => navigator.sendBeacon(url, form),
    search: window.location.search,
    wasStopped: () => stopFlag.stopped,
    showReturnMessage: () => { jsPsychContainer.innerHTML = RETURN_STUDY_HTML; },
  });

  const jsPsych = initJsPsych({
    display_element: jsPsychContainer,
    on_finish: () => {
      document.querySelector("#progress-bar").style.display = "none";
      // proliferate.submit writes its "Uploading data..." message into #thanks.
      jsPsychContainer.innerHTML = "<div id='thanks'></div>";
      submitHandlers.on_finish();
    },
    on_close: submitHandlers.on_close,
  });

  jsPsych.data.addProperties({
    experiment_version: version,
    ...prolificIds(window.location.search),
  });

  const progressBar = document.querySelector("#progress-bar");
  const pauseControl = createPauseButton(jsPsych, progressBar, controlEvents);
  const stopControl = createStopButton(jsPsych, progressBar, stopFlag, controlEvents);

  const timeline = buildAdultTimeline({
    passages,
    stopFlag,
    onEnterWrapUp: () => {
      pauseControl.hide();
      stopControl.hide();
    },
  });

  await jsPsych.run(timeline);
}
