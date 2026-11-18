import { describe, it, expect, vi, beforeEach, afterEach } from "vitest";
import $ from "jquery";
import { proliferate, proliferateCompleteUrl, proliferateIds } from "../proliferate.js";

const PAYLOAD = { trials: [{ trial_type: "maze" }], control_events: [] };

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
    expect(proliferateIds("?experiment_id=e1&participant_id=p1&PROLIFIC_PID=x")).toEqual({
      experiment_id: "e1",
      participant_id: "p1",
    });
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

describe("proliferate.submit", () => {
  it("posts the payload and participant ID to the experiment's completion endpoint", () => {
    setUrl("?experiment_id=e1&participant_id=p1");
    const post = fakePost({ succeeds: true, response: { completion_URL: "https://done.example" } });
    proliferate.submit(PAYLOAD, null);
    const [url, body] = post.mock.calls[0];
    expect(url).toBe("https://proliferate.alps.science/experiment/e1/complete");
    expect(JSON.parse(body.data)).toEqual(PAYLOAD);
    expect(body.participant_id).toBe("p1");
  });

  it("without a success handler, shows the completion link once the upload succeeds", () => {
    setUrl("?experiment_id=e1&participant_id=p1");
    fakePost({ succeeds: true, response: { completion_URL: "https://done.example" } });
    proliferate.submit(PAYLOAD, null);
    expect(document.querySelector("#thanks-text a").href).toBe("https://done.example/");
  });

  it("with a success handler (a stopped participant), calls it instead of showing the completion link", () => {
    setUrl("?experiment_id=e1&participant_id=p1");
    fakePost({ succeeds: true, response: { completion_URL: "https://done.example" } });
    const onSuccess = vi.fn();
    proliferate.submit(PAYLOAD, onSuccess);
    expect(onSuccess).toHaveBeenCalledWith({ completion_URL: "https://done.example" });
    expect(document.querySelector("#thanks-text a")).toBeNull();
  });

  it("when the upload fails, asks the participant to message the researcher", () => {
    setUrl("?experiment_id=e1&participant_id=p1");
    fakePost({ succeeds: false });
    proliferate.submit(PAYLOAD, null);
    expect(document.querySelector("#thanks").textContent).toContain("message the researcher");
  });

  it("without the study IDs in the URL, tells the participant the data wasn't saved and throws", () => {
    setUrl("?experiment_id=e1");
    const post = fakePost({ succeeds: true });
    expect(() => proliferate.submit(PAYLOAD, null)).toThrow(/participant_id/);
    expect(post).not.toHaveBeenCalled();
    const shown = document.body.textContent;
    expect(shown).toContain("could not be saved");
    expect(shown).toContain("message the researcher");
    expect(shown).not.toContain("Debug mode");
  });

  it("with ?debug, shows the data on the page instead of uploading", () => {
    setUrl("?debug");
    const post = fakePost({ succeeds: true });
    proliferate.submit(PAYLOAD, null);
    expect(post).not.toHaveBeenCalled();
    expect(document.body.textContent).toContain("Debug mode");
  });
});
