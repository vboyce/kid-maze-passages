import { describe, it, expect } from "vitest";
import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import { buildConsentTimeline, CONSENT_IMAGES } from "../consent.js";
import { buildAdultTimeline } from "../adult_timeline.js";
import { passages } from "../stimuli.js";

describe("buildConsentTimeline", () => {
  it("is the consent screen followed by the designed-for-children note", () => {
    const trials = buildConsentTimeline();
    expect(trials.map((t) => t.data.screen)).toEqual(["consent", "designed_for_children"]);
  });

  it("uses one-button screens, so consent is a single click", () => {
    for (const t of buildConsentTimeline()) {
      expect(t.type).toBe(HtmlButtonResponsePlugin);
      expect(t.choices).toHaveLength(1);
    }
  });

  it("preloads the consent screen's MIT logo", () => {
    expect(CONSENT_IMAGES).toEqual(["assets/images/mit_logo.png"]);
    const timeline = buildAdultTimeline({ passages, stopFlag: { stopped: false }, onEnterWrapUp: () => {}, skipStories: false });
    const preloaded = timeline.flatMap((node) => (node.timeline ? node.timeline : [node])).flatMap((t) => t.images ?? []);
    expect(preloaded).toContain("assets/images/mit_logo.png");
  });
});
