import { describe, it, expect, beforeEach } from "vitest";
import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import SurveyHtmlFormPlugin from "@jspsych/plugin-survey-html-form";
import MazePlugin from "../maze.js";
import { buildAdultTimeline } from "../adult_timeline.js";
import { passages, PRACTICE_SENTENCES } from "../stimuli.js";
import { createProgressBar } from "../progress.js";

// The whole adult session, built as experiment.js builds it. Guarded trials
// (skipped after Stop study) are one-item nested timelines; unwrap them.
function buildFlat({ skipStories = false } = {}) {
  const stopFlag = { stopped: false };
  const timeline = buildAdultTimeline({ passages, stopFlag, onEnterWrapUp: () => {}, skipStories });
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

  describe("skipStories (debug runs only)", () => {
    it("leaves out both stories but keeps the practice", () => {
      const { flat } = buildFlat({ skipStories: true });
      const mazeTrials = flat.filter((t) => t.type === MazePlugin);
      expect(mazeTrials).toHaveLength(PRACTICE_SENTENCES.length);
      const buttons = flat.filter((t) => t.type === HtmlButtonResponsePlugin).flatMap((t) => t.choices);
      expect(buttons).not.toContain("Let's go!");
      expect(buttons).not.toContain("Start reading!");
    });

    it("still ends with the thanks page, survey and debrief", () => {
      const { flat } = buildFlat({ skipStories: true });
      // The thanks page has no data.screen, so it is identified by its stimulus.
      const wrapUpIds = (trials) => trials.slice(-3).map((t) => t.data?.screen ?? t.stimulus);
      expect(wrapUpIds(flat)).toEqual(wrapUpIds(buildFlat().flat));
    });

    it("must be given as true or false", () => {
      expect(() =>
        buildAdultTimeline({ passages, stopFlag: { stopped: false }, onEnterWrapUp: () => {} })
      ).toThrow(/skipStories/);
    });
  });
});
