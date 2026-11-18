import { describe, it, expect, vi, beforeEach, afterEach } from "vitest";
import $ from "jquery";
import { proliferate, proliferateCompleteUrl, proliferateIds, checkUploadMode } from "../proliferate.js";

const PAYLOAD = { trials: [{ trial_type: "maze" }] };
const STUDY_URL = "?experiment_id=e1&participant_id=p1";

// Stands in for the jqXHR that $.post returns: runs the .done or .fail callback.
function fakePost({ succeeds, response = {} }) {
  return vi.spyOn($, "post").mockImplementation(() => {
    const jqXHR = {
      done: (callback) => { if (succeeds) callback(response); return jqXHR; },
      fail: (callback) => { if (!succeeds) callback(response); return jqXHR; },
    };
    return jqXHR;
  });
}

function setUrl(search) {
  window.history.replaceState({}, "", "/" + search);
}

beforeEach(() => {
  document.body.innerHTML = "<div id='thanks'></div>";
  vi.useFakeTimers();
});

afterEach(() => {
  vi.restoreAllMocks();
  vi.useRealTimers();
  setUrl("");
});

describe("proliferateIds", () => {
  it("reads experiment_id and participant_id from the URL", () => {
    expect(proliferateIds(STUDY_URL + "&PROLIFIC_PID=x")).toEqual({ experiment_id: "e1", participant_id: "p1" });
  });

  it("gives null for a missing ID", () => {
    expect(proliferateIds("?experiment_id=e1")).toEqual({ experiment_id: "e1", participant_id: null });
  });
});

describe("proliferateCompleteUrl", () => {
  it("is the experiment's Proliferate completion endpoint", () => {
    expect(proliferateCompleteUrl("e1")).toBe("https://proliferate.alps.science/experiment/e1/complete");
  });
});

describe("checkUploadMode", () => {
  it("accepts upload and show-only", () => {
    expect(() => checkUploadMode("upload")).not.toThrow();
    expect(() => checkUploadMode("show-only")).not.toThrow();
  });

  it("throws on anything else, including a missing mode", () => {
    expect(() => checkUploadMode(undefined)).toThrow(/uploadMode/);
    expect(() => checkUploadMode("debug")).toThrow(/uploadMode/);
  });
});

describe("proliferate.submit, upload mode", () => {
  it("posts the payload and participant ID to the experiment's completion endpoint", () => {
    setUrl(STUDY_URL);
    const post = fakePost({ succeeds: true, response: { completion_URL: "https://done.example" } });
    proliferate.submit(PAYLOAD, { uploadMode: "upload" });
    const [url, body] = post.mock.calls[0];
    expect(url).toBe("https://proliferate.alps.science/experiment/e1/complete");
    expect(JSON.parse(body.data)).toEqual(PAYLOAD);
    expect(body.participant_id).toBe("p1");
  });

  it("without onSuccess, shows the completion link once the upload succeeds", () => {
    setUrl(STUDY_URL);
    fakePost({ succeeds: true, response: { completion_URL: "https://done.example" } });
    proliferate.submit(PAYLOAD, { uploadMode: "upload" });
    expect(document.querySelector("#thanks-text a").href).toBe("https://done.example/");
  });

  it("with onSuccess, calls it with Proliferate's response instead of showing the completion link", () => {
    setUrl(STUDY_URL);
    fakePost({ succeeds: true, response: { completion_URL: "https://done.example" } });
    const onSuccess = vi.fn();
    proliferate.submit(PAYLOAD, { uploadMode: "upload", onSuccess });
    expect(onSuccess).toHaveBeenCalledWith({ completion_URL: "https://done.example" });
    expect(document.querySelector("#thanks-text a")).toBeNull();
  });

  it("when Proliferate's response has no completion URL, asks the participant to message the researcher and throws", () => {
    setUrl(STUDY_URL);
    fakePost({ succeeds: true, response: {} });
    expect(() => proliferate.submit(PAYLOAD, { uploadMode: "upload" })).toThrow(/completion_URL/);
    expect(document.querySelector("#thanks").textContent).toContain("message the researcher");
    expect(document.querySelector("#thanks a")).toBeNull();
  });

  it("when the upload fails, asks the participant to message the researcher", () => {
    setUrl(STUDY_URL);
    fakePost({ succeeds: false });
    proliferate.submit(PAYLOAD, { uploadMode: "upload" });
    expect(document.querySelector("#thanks").textContent).toContain("message the researcher");
  });

  it("without the study IDs in the URL, tells the participant the data wasn't saved and throws", () => {
    setUrl("?experiment_id=e1");
    const post = fakePost({ succeeds: true });
    expect(() => proliferate.submit(PAYLOAD, { uploadMode: "upload" })).toThrow(/participant_id/);
    expect(post).not.toHaveBeenCalled();
    expect(document.body.textContent).toContain("could not be saved");
    expect(document.body.textContent).not.toContain("would have been submitted");
  });
});

describe("proliferate.submit, show-only mode", () => {
  it("shows the data on the page and uploads nothing, even with study IDs in the URL", () => {
    setUrl(STUDY_URL);
    const post = fakePost({ succeeds: true });
    proliferate.submit(PAYLOAD, { uploadMode: "show-only" });
    expect(post).not.toHaveBeenCalled();
    expect(document.body.textContent).toContain("would have been submitted");
  });
});

describe("proliferate.submit, bad mode", () => {
  it("throws before doing anything", () => {
    setUrl(STUDY_URL);
    const post = fakePost({ succeeds: true });
    expect(() => proliferate.submit(PAYLOAD, {})).toThrow(/uploadMode/);
    expect(post).not.toHaveBeenCalled();
  });
});
