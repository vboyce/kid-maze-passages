import { describe, it, expect } from "vitest";
import SurveyHtmlFormPlugin from "@jspsych/plugin-survey-html-form";
import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import { buildThanksTrial, buildAdultSurvey, buildDebrief } from "../survey.js";

function formFields(html) {
  const form = document.createElement("form");
  form.innerHTML = html;
  return [...form.querySelectorAll("input, select, textarea")];
}

describe("buildThanksTrial", () => {
  it("is a one-button screen", () => {
    const trial = buildThanksTrial();
    expect(trial.type).toBe(HtmlButtonResponsePlugin);
    expect(trial.choices).toHaveLength(1);
  });
});

describe("buildAdultSurvey", () => {
  it("is one survey-html-form page tagged adult_survey", () => {
    const trial = buildAdultSurvey();
    expect(trial.type).toBe(SurveyHtmlFormPlugin);
    expect(trial.data).toEqual({ screen: "adult_survey" });
  });

  // These names become the response columns read by the adult import script.
  it("names its fields age, gender, gender_self_describe, education, native_languages, comments", () => {
    const names = [...new Set(formFields(buildAdultSurvey().html).map((f) => f.name))];
    expect(names).toEqual([
      "age",
      "gender",
      "gender_self_describe",
      "education",
      "native_languages",
      "comments",
    ]);
  });

  it("makes every question optional", () => {
    for (const field of formFields(buildAdultSurvey().html)) {
      expect(field.required).toBe(false);
    }
  });
});

describe("buildDebrief", () => {
  it("is a one-button screen tagged debrief", () => {
    const trial = buildDebrief();
    expect(trial.type).toBe(HtmlButtonResponsePlugin);
    expect(trial.choices).toHaveLength(1);
    expect(trial.data).toEqual({ screen: "debrief" });
  });
});
