import { describe, it, expect } from "vitest";
import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import { buildConsentTimeline } from "../consent.js";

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
});
