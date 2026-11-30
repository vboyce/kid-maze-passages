import { describe, it, expect } from "vitest";
import { readUrlOptions } from "../url_options.js";

describe("readUrlOptions", () => {
  it("uploads and runs everything with no options (a real Prolific run)", () => {
    expect(readUrlOptions("?PROLIFIC_PID=abc")).toEqual({ uploadMode: "upload", skipStories: false });
  });

  it("shows the data instead of uploading with ?debug", () => {
    expect(readUrlOptions("?debug")).toEqual({ uploadMode: "show-only", skipStories: false });
  });

  it("skips the stories with ?debug&skip_stories", () => {
    expect(readUrlOptions("?debug&skip_stories")).toEqual({ uploadMode: "show-only", skipStories: true });
  });

  it("refuses skip_stories without debug, so a real run can never skip the stories", () => {
    expect(() => readUrlOptions("?skip_stories")).toThrow(/skip_stories.*debug/);
  });
});
