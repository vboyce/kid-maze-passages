/**
 * @title kid-maze
 * @description Maze reading task for children (8-12)
 * @version 0.1.0
 *
 * @assets assets/
 */

import "../styles/main.scss";
import { initJsPsych } from "jspsych";
import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import PreloadPlugin from "@jspsych/plugin-preload";

import { passages, PRACTICE_SENTENCES, PRACTICE_IMAGES } from "./stimuli.js";
import { shuffle, capitalize } from "./helper.js";
import {
  INSTRUCTIONS,
  preStoriesHtml,
  betweenPassagesHtml,
  INSTRUCTION_IMAGES,
} from "./instructions.js";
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

export async function run({ assetPaths, input = {}, environment, title, version }) {
  createProgressBar();

  // Give jsPsych its own container so it doesn't clear document.body (which
  // would remove the progress bar nav — jsPsych sets display_element.innerHTML
  // on init, wiping everything in the element it receives).
  const jsPsychContainer = document.createElement("div");
  document.body.appendChild(jsPsychContainer);

  const jsPsych = initJsPsych({
    display_element: jsPsychContainer,
    on_finish: function () {
      jsPsych.data.displayData();
    },
    on_close: function () {
      // TODO: sendBeacon partial data to CHS
    },
  });

  const progressBar = document.querySelector("#progress-bar");
  const pauseControl = createPauseButton(jsPsych, progressBar);
  const stopFlag = { stopped: false };
  const stopControl = createStopButton(jsPsych, progressBar, stopFlag);

  const timeline = [];

  if (new URLSearchParams(window.location.search).get("dev") === "debrief") {
    setSection("wrap-up");
    timeline.push(buildThanksTrial());
    timeline.push(buildExitSurvey());
    timeline.push(buildParentDebrief());
    await jsPsych.run(timeline);
    return;
  }

  // Consent through the last passage are all guarded by stopFlag (applyStopGuard),
  // so Stop Study can skip the rest of it from anywhere inside and fall
  // through to the wrap-up trials pushed after it.
  const mainTimeline = [];

  const BASE = "https://raw.githubusercontent.com/vboyce/kid-maze-passages/main/experiment/expt1_adult/assets/images/";
  const passageImages = passages.flatMap((p) =>
    p.sentences.map((s) => s.img).filter(Boolean).map((f) => BASE + f)
  );
  const miscImages = [
    BASE + "115176-703930484_tiny-ezgif.com-video-to-gif-converter.gif",
    BASE + "330px-Wikipedia20_animated_Confetti.gif",
  ];
  mainTimeline.push({
    type: PreloadPlugin,
    images: [...CONSENT_IMAGES, ...INSTRUCTION_IMAGES, ...PRACTICE_IMAGES, ...passageImages, ...miscImages],
  });

  const skipConsent = new URLSearchParams(window.location.search).get("dev") === "skip-consent";
  // In CHS, window.chsRecord is pre-loaded. Pass null for dev-mode placeholder screens.
  const chsRecord = skipConsent ? null : (window.chsRecord ?? null);

  // Learn-how section: consent, instructions, practice — page-by-page progress
  // fill across all of it (progress bar already shows "learn-how" as active
  // from createProgressBar()).
  const learnHowTrials = [
    ...buildConsentTimeline(chsRecord),
    {
      type: HtmlButtonResponsePlugin,
      stimulus: `<div class="instruction-slide">${INSTRUCTIONS}</div>`,
      choices: ["Continue"],
    },
    ...buildPracticeTimeline(PRACTICE_SENTENCES),
  ];
  mainTimeline.push(...withSectionProgress(learnHowTrials, "learn-how"));

  // Main passages — order randomized per child
  const orderedPassages = [...passages];
  shuffle(orderedPassages);
  setSectionLabel("story-1", capitalize(orderedPassages[0].topic));
  setSectionLabel("story-2", capitalize(orderedPassages[1].topic));

  // Buffer screen before first story
  mainTimeline.push({
    type: HtmlButtonResponsePlugin,
    stimulus: `<div class="instruction-slide">${preStoriesHtml(orderedPassages[0].topic, orderedPassages[1].topic)}</div>`,
    choices: ["Let's go!"],
    on_start: () => setSection("story-1"),
  });

  for (let p = 0; p < orderedPassages.length; p++) {
    if (p > 0) {
      mainTimeline.push({
        type: HtmlButtonResponsePlugin,
        stimulus: betweenPassagesHtml(orderedPassages[p].topic),
        choices: ["Start reading!"],
        on_start: () => setSection(`story-${p + 1}`),
      });
    }
    mainTimeline.push(
      ...buildPassageTimeline(orderedPassages[p], p, orderedPassages.length, (passageNum, sentenceNum, total) =>
        setSectionProgress(`story-${passageNum}`, progressFraction(sentenceNum, total))
      )
    );
  }

  timeline.push(...applyStopGuard(mainTimeline, stopFlag));

  // Wrap-up: thanks screen, exit survey, then parent debrief (shown after CHS's
  // video-permission step in production; here it follows directly since there's
  // no such step locally). Page-by-page progress fill across all of it.
  // Stopping early skips the thanks screen and exit survey but always still
  // shows the parent debrief — enterWrapUp is attached to every wrap-up trial
  // (it's idempotent) so the progress bar and pause/stop buttons update
  // correctly whichever of them ends up running first.
  const enterWrapUp = () => {
    setSection("wrap-up");
    pauseControl.hide();
    stopControl.hide();
  };

  const thanksTrial = buildThanksTrial();
  thanksTrial.on_start = enterWrapUp;

  const exitSurveyTrial = buildExitSurvey();
  exitSurveyTrial.on_start = enterWrapUp;

  const parentDebriefTrial = buildParentDebrief();
  parentDebriefTrial.on_start = enterWrapUp;

  const wrapUpTrials = [thanksTrial, exitSurveyTrial, parentDebriefTrial];
  withSectionProgress(wrapUpTrials, "wrap-up");

  timeline.push(...applyStopGuard([thanksTrial, exitSurveyTrial], stopFlag));
  timeline.push(parentDebriefTrial);

  await jsPsych.run(timeline);
}
