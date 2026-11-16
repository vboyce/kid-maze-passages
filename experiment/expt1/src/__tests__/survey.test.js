import { describe, it, expect } from "vitest";
import SurveyTextPlugin from "@jspsych/plugin-survey-text";
import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import { buildThanksTrial, buildExitSurvey } from "../survey.js";

// ---------------------------------------------------------------------------
// buildThanksTrial
// ---------------------------------------------------------------------------

describe("buildThanksTrial", () => {
  it("returns an HtmlButtonResponse trial", () => {
    const trial = buildThanksTrial();
    expect(trial.type).toBe(HtmlButtonResponsePlugin);
  });

  it("has at least one choice", () => {
    const trial = buildThanksTrial();
    expect(trial.choices.length).toBeGreaterThan(0);
  });

  it("stimulus contains the heading", () => {
    const trial = buildThanksTrial();
    expect(trial.stimulus).toContain("Thanks for reading!");
  });
});

// ---------------------------------------------------------------------------
// buildExitSurvey
// ---------------------------------------------------------------------------

describe("buildExitSurvey", () => {
  it("returns a single survey-text trial", () => {
    const trial = buildExitSurvey();
    expect(trial.type).toBe(SurveyTextPlugin);
  });

  it("has five questions", () => {
    const trial = buildExitSurvey();
    expect(trial.questions).toHaveLength(5);
  });

  it("no question is required", () => {
    const trial = buildExitSurvey();
    for (const q of trial.questions) {
      expect(q.required).toBeFalsy();
    }
  });

  it("tags trial data with survey: 'exit'", () => {
    const trial = buildExitSurvey();
    expect(trial.data).toMatchObject({ survey: "exit" });
  });
});
