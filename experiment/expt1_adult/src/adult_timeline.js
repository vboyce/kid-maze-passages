import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import PreloadPlugin from "@jspsych/plugin-preload";

import { PRACTICE_SENTENCES, PRACTICE_IMAGES, PASSAGE_IMAGES } from "./stimuli.js";
import { shuffle, capitalize } from "./helper.js";
import { INSTRUCTIONS, preStoriesHtml, betweenPassagesHtml, INSTRUCTION_IMAGES } from "./instructions.js";
import { buildPassageTimeline, buildPracticeTimeline } from "./timeline.js";
import { buildThanksTrial, buildAdultSurvey, buildDebrief, THANKS_IMAGES } from "./survey.js";
import { applyStopGuard } from "./controls.js";
import { buildConsentTimeline, CONSENT_IMAGES } from "./consent.js";
import { setSection, setSectionProgress, setSectionLabel, progressFraction, withSectionProgress } from "./progress.js";

// The whole adult session: the kid expt-1 flow with adult consent, survey and
// debrief. Passage order is shuffled per participant, as for the kids.
//
// Everything up to the survey is guarded by stopFlag (applyStopGuard), so Stop
// study skips straight to the debrief. onEnterWrapUp runs when the wrap-up
// starts, whichever wrap-up trial comes first (e.g. to hide pause/stop).
// skipStories leaves out both stories, for debug runs (see url_options.js).
export function buildAdultTimeline({ passages, stopFlag, onEnterWrapUp, skipStories }) {
  if (typeof skipStories !== "boolean") {
    throw new Error(`buildAdultTimeline: skipStories must be true or false, got ${skipStories}.`);
  }
  const mainTimeline = [
    {
      type: PreloadPlugin,
      images: [...CONSENT_IMAGES, ...INSTRUCTION_IMAGES, ...PRACTICE_IMAGES, ...PASSAGE_IMAGES, ...THANKS_IMAGES],
    },
  ];

  const learnHowTrials = [
    ...buildConsentTimeline(),
    {
      type: HtmlButtonResponsePlugin,
      stimulus: `<div class="instruction-slide">${INSTRUCTIONS}</div>`,
      choices: ["Continue"],
    },
    ...buildPracticeTimeline(PRACTICE_SENTENCES),
  ];
  mainTimeline.push(...withSectionProgress(learnHowTrials, "learn-how"));
  if (!skipStories) mainTimeline.push(...buildStoryTrials(passages));

  const enterWrapUp = () => {
    setSection("wrap-up");
    onEnterWrapUp();
  };
  const wrapUpTrials = [buildThanksTrial(), buildAdultSurvey(), buildDebrief()];
  for (const trial of wrapUpTrials) trial.on_start = enterWrapUp;
  withSectionProgress(wrapUpTrials, "wrap-up");
  const [thanksTrial, surveyTrial, debriefTrial] = wrapUpTrials;

  return [...applyStopGuard([...mainTimeline, thanksTrial, surveyTrial], stopFlag), debriefTrial];
}

function buildStoryTrials(passages) {
  const orderedPassages = [...passages];
  shuffle(orderedPassages);
  setSectionLabel("story-1", capitalize(orderedPassages[0].topic));
  setSectionLabel("story-2", capitalize(orderedPassages[1].topic));

  const trials = [
    {
      type: HtmlButtonResponsePlugin,
      stimulus: `<div class="instruction-slide">${preStoriesHtml(orderedPassages[0].topic, orderedPassages[1].topic)}</div>`,
      choices: ["Let's go!"],
      on_start: () => setSection("story-1"),
    },
  ];
  orderedPassages.forEach((passage, p) => {
    if (p > 0) {
      trials.push({
        type: HtmlButtonResponsePlugin,
        stimulus: betweenPassagesHtml(passage.topic),
        choices: ["Start reading!"],
        on_start: () => setSection(`story-${p + 1}`),
      });
    }
    trials.push(
      ...buildPassageTimeline(passage, p, orderedPassages.length, (passageNum, sentenceNum, total) =>
        setSectionProgress(`story-${passageNum}`, progressFraction(sentenceNum, total))
      )
    );
  });
  return trials;
}
