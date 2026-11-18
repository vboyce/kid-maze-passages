import { describe, it, expect, beforeEach } from "vitest";
import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import SurveyHtmlFormPlugin from "@jspsych/plugin-survey-html-form";
import MazePlugin from "../maze.js";
import { buildAdultTimeline } from "../adult_timeline.js";
import { passages, PRACTICE_SENTENCES } from "../stimuli.js";
import { createProgressBar } from "../progress.js";

// The whole adult session, built as experiment.js builds it. Guarded trials
// (skipped after Stop study) are one-item nested timelines; unwrap them.
function buildFlat() {
  const stopFlag = { stopped: false };
  const timeline = buildAdultTimeline({ passages, stopFlag, onEnterWrapUp: () => {} });
  const flat = timeline.map((node) => (node.timeline ? node.timeline[0] : node));
  return { stopFlag, timeline, flat };
}

function allText(trial) {
  return [trial.stimulus, trial.preamble, trial.html, trial.prompt]
    .filter((s) => typeof s === "string")
    .join(" ");
}

beforeEach(() => {
  document.body.innerHTML = "";
  createProgressBar();
});

describe("adult timeline", () => {
  it("starts with consent, then the note that the study was made for children", () => {
    const { flat } = buildFlat();
    const screens = flat.filter((t) => t.data?.screen).map((t) => t.data.screen);
    expect(screens.slice(0, 2)).toEqual(["consent", "designed_for_children"]);
  });

  it("has a maze trial for every practice sentence and every passage sentence", () => {
    const { flat } = buildFlat();
    const nPassageSentences = passages.reduce((n, p) => n + p.sentences.length, 0);
    const mazeTrials = flat.filter((t) => t.type === MazePlugin);
    expect(mazeTrials).toHaveLength(PRACTICE_SENTENCES.length + nPassageSentences);
  });

  it("addresses adults only: no parent, CHS or gift-card wording anywhere", () => {
    const { flat } = buildFlat();
    const text = flat.map(allText).join(" ");
    for (const phrase of ["Parents", "your child", "Children Helping Science", "gift card", "CHS"]) {
      expect(text).not.toContain(phrase);
    }
  });

  it("loads every image from the bundled assets folder, not from GitHub", () => {
    const { flat } = buildFlat();
    const inlineSrcs = [...flat.map(allText).join(" ").matchAll(/src=["']([^"']+)["']/g)].map((m) => m[1]);
    const preloaded = flat.flatMap((t) => t.images ?? []);
    const srcs = [...inlineSrcs, ...preloaded];
    expect(srcs.length).toBeGreaterThan(0);
    for (const src of srcs) {
      expect(src).toMatch(/^assets\/images\/[^/]+$/);
    }
  });

  it("ends with the survey and then the debrief", () => {
    const { flat } = buildFlat();
    const [survey, debrief] = flat.slice(-2);
    expect(survey.type).toBe(SurveyHtmlFormPlugin);
    expect(survey.data.screen).toBe("adult_survey");
    expect(debrief.data.screen).toBe("debrief");
  });

  it("after Stop study, skips everything up to the debrief", () => {
    const { stopFlag, timeline } = buildFlat();
    stopFlag.stopped = true;
    const stillRuns = timeline.filter((node) => !node.conditional_function || node.conditional_function());
    expect(stillRuns).toHaveLength(1);
    expect(stillRuns[0].data.screen).toBe("debrief");
  });
});
