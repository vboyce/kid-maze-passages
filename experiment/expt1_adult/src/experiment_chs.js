// CHS production entry point — build with stimuli-build/build_chs.sh, not npm start.
// Differences from experiment.js:
//   - No SCSS import (CSS compiled separately by build_chs.sh)
//   - No PreloadPlugin (all images served from GitHub URLs)
//   - Runs as an IIFE; no jspsych-builder export async function run() wrapper
//   - Uses window.initJsPsych (chsInitJsPsych) for auto-save and exit redirect
//   - on_finish hides chrome

import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";

import { passages, PRACTICE_SENTENCES, PRACTICE_IMAGES, PASSAGE_IMAGES } from "./stimuli.js";
import { shuffle, capitalize } from "./helper.js";
import { INSTRUCTIONS, preStoriesHtml, betweenPassagesHtml } from "./instructions.js";
import { buildPassageTimeline, buildPracticeTimeline } from "./timeline.js";
import { buildThanksTrial, buildExitSurvey, buildParentDebrief } from "./survey.js";
import { createPauseButton, createStopButton, applyStopGuard } from "./controls.js";
import { buildConsentTimeline, CONSENT_IMAGES } from "./consent.js";
import {
  createProgressBar,
  setSection,
  setSectionProgress,
  setSectionLabel,
  progressFraction,
  withSectionProgress,
} from "./progress.js";

// Preload all study images immediately so they're cached before each section renders.
[...CONSENT_IMAGES, ...PRACTICE_IMAGES, ...PASSAGE_IMAGES].forEach((src) => { new Image().src = src; });

function hideChrome() {
  const bar = document.querySelector("#progress-bar");
  if (bar) bar.style.display = "none";
  const container = document.querySelector("#jspsych-container");
  if (container) container.style.display = "none";
}

(async function () {
  createProgressBar().style.display = "none";

  const jsPsychContainer = document.createElement("div");
  jsPsychContainer.id = "jspsych-container";
  document.body.appendChild(jsPsychContainer);

  const jsPsych = window.initJsPsych({
    display_element: jsPsychContainer,
    on_finish: hideChrome,
  });

  const progressBar = document.querySelector("#progress-bar");
  const pauseControl = createPauseButton(jsPsych, progressBar);
  const stopFlag = { stopped: false };
  const stopControl = createStopButton(jsPsych, progressBar, stopFlag);

  const chsExitSurveyTrial = () => {
    const chsSurvey = window.chsSurvey ?? null;
    if (!chsSurvey) return null;
    return {
      type: chsSurvey.ExitSurveyPlugin,
      show_databrary_options: false,
      include_withdrawal_example: true,
      private_level_only: true,
      on_start: () => {
        document.body.classList.remove("study-active");
        document.querySelector("#progress-bar").style.display = "none";
        document.querySelector("#jspsych-container").style.display = "";
      },
    };
  };

  const chsRecord = window.chsRecord ?? null;
  const timeline = [];

  // Consent through the last passage are all guarded by stopFlag (applyStopGuard),
  // so Stop Study can skip the rest of it from anywhere inside and fall
  // through to the wrap-up trials pushed after it.
  const mainTimeline = [];

  // Learn-how section: consent, instructions, practice — page-by-page progress
  // fill across all of it.
  const learnHowTrials = [
    ...buildConsentTimeline(chsRecord, jsPsych),
    {
      type: HtmlButtonResponsePlugin,
      stimulus: `<div class="instruction-slide">${INSTRUCTIONS}</div>`,
      choices: ["Continue"],
      button_html: ['<button class="jspsych-btn">%choice%</button>'],
      on_start: () => {
        document.body.classList.add("study-active");
        document.querySelector("#progress-bar").style.display = "";
      },
    },
    ...buildPracticeTimeline(PRACTICE_SENTENCES),
  ];
  mainTimeline.push(...withSectionProgress(learnHowTrials, "learn-how"));

  // SHORT_BUILD is substituted by esbuild (--define:SHORT_BUILD=true/false).
  // When true, the passage stories are omitted so the end-to-end flow can be tested on CHS.
  if (!SHORT_BUILD) {
    const orderedPassages = [...passages];
    shuffle(orderedPassages);
    setSectionLabel("story-1", capitalize(orderedPassages[0].topic));
    setSectionLabel("story-2", capitalize(orderedPassages[1].topic));

    mainTimeline.push({
      type: HtmlButtonResponsePlugin,
      stimulus: `<div class="instruction-slide">${preStoriesHtml(orderedPassages[0].topic, orderedPassages[1].topic)}</div>`,
      choices: ["Let's go!"],
      button_html: ['<button class="jspsych-btn">%choice%</button>'],
      on_start: () => setSection("story-1"),
    });

    for (let p = 0; p < orderedPassages.length; p++) {
      if (p > 0) {
        mainTimeline.push({
          type: HtmlButtonResponsePlugin,
          stimulus: betweenPassagesHtml(orderedPassages[p].topic),
          choices: ["Start reading!"],
          button_html: ['<button class="jspsych-btn">%choice%</button>'],
          on_start: () => setSection(`story-${p + 1}`),
        });
      }
      mainTimeline.push(
        ...buildPassageTimeline(orderedPassages[p], p, orderedPassages.length, (passageNum, sentenceNum, total) =>
          setSectionProgress(`story-${passageNum}`, progressFraction(sentenceNum, total))
        )
      );
    }
  }

  timeline.push(...applyStopGuard(mainTimeline, stopFlag));

  // Wrap-up: thanks screen, exit survey, CHS's video-permission step, then
  // parent debrief — page-by-page progress fill across all of it. Stopping
  // early skips the thanks screen and exit survey (not required once someone
  // wants to leave) but CHS's video-permission step and the parent debrief
  // always run — enterWrapUp is attached to every one of these trials (it's
  // idempotent) so the progress bar and pause/stop buttons update correctly
  // whichever of them ends up running first.
  const enterWrapUp = () => {
    setSection("wrap-up");
    pauseControl.hide();
    stopControl.hide();
  };

  const thanksTrial = buildThanksTrial();
  thanksTrial.on_start = enterWrapUp;

  const exitSurveyTrial = buildExitSurvey();
  exitSurveyTrial.on_start = enterWrapUp;

  const chsExitTrial = chsExitSurveyTrial();
  if (chsExitTrial) {
    const chsExitOnStart = chsExitTrial.on_start;
    chsExitTrial.on_start = () => {
      enterWrapUp();
      chsExitOnStart();
    };
  }

  const parentDebriefTrial = buildParentDebrief();
  parentDebriefTrial.on_start = enterWrapUp;

  const wrapUpTrials = [thanksTrial, exitSurveyTrial, chsExitTrial, parentDebriefTrial].filter(Boolean);
  withSectionProgress(wrapUpTrials, "wrap-up");

  timeline.push(...applyStopGuard([thanksTrial, exitSurveyTrial], stopFlag));
  if (chsExitTrial) timeline.push(chsExitTrial);
  timeline.push(parentDebriefTrial);

  await jsPsych.run(timeline);
})();
