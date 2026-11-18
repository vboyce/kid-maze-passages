import { describe, it, expect, vi } from "vitest";
import { makeSubmitHandlers, prolificIds } from "../submit.js";

const PROLIFERATE_PARAMS = "?experiment_id=e1&participant_id=p1";

function setup({ search = PROLIFERATE_PARAMS, stopped = false, uploadMode = "upload" } = {}) {
  const deps = {
    uploadMode,
    getPayload: () => ({ trials: [{ trial_type: "maze" }], control_events: [{ event: "stop" }] }),
    submit: vi.fn(),
    sendBeacon: vi.fn(),
    search,
    wasStopped: () => stopped,
    showReturnMessage: vi.fn(),
  };
  return { deps, handlers: makeSubmitHandlers(deps) };
}

describe("makeSubmitHandlers", () => {
  it("on_finish submits the trials and the control events", () => {
    const { deps, handlers } = setup();
    handlers.on_finish();
    expect(deps.submit.mock.calls[0][0]).toEqual({
      trials: [{ trial_type: "maze" }],
      control_events: [{ event: "stop" }],
    });
  });

  it("a participant who finished gets Proliferate's completion redirect (no success override)", () => {
    const { deps, handlers } = setup();
    handlers.on_finish();
    expect(deps.submit.mock.calls[0][1]).toEqual({ uploadMode: "upload", onSuccess: null });
  });

  it("passes show-only mode on to submit", () => {
    const { deps, handlers } = setup({ uploadMode: "show-only" });
    handlers.on_finish();
    expect(deps.submit.mock.calls[0][1].uploadMode).toBe("show-only");
  });

  it("rejects a missing or unknown upload mode when the handlers are made", () => {
    const { deps } = setup();
    expect(() => makeSubmitHandlers({ ...deps, uploadMode: undefined })).toThrow(/uploadMode/);
    expect(() => makeSubmitHandlers({ ...deps, uploadMode: "debug" })).toThrow(/uploadMode/);
  });

  it("a participant who stopped early is told to return the study instead of being redirected", () => {
    const { deps, handlers } = setup({ stopped: true });
    handlers.on_finish();
    const { onSuccess } = deps.submit.mock.calls[0][1];
    expect(typeof onSuccess).toBe("function");
    onSuccess({ completion_URL: "https://app.prolific.com/submissions/complete?cc=X" });
    expect(deps.showReturnMessage).toHaveBeenCalledOnce();
  });

  it("closing the page after finishing does not submit again", () => {
    const { deps, handlers } = setup();
    handlers.on_finish();
    handlers.on_close();
    expect(deps.submit).toHaveBeenCalledOnce();
    expect(deps.sendBeacon).not.toHaveBeenCalled();
  });

  it("closing the page early sends the partial data once, by beacon, to Proliferate", () => {
    const { deps, handlers } = setup();
    handlers.on_close();
    handlers.on_close();
    expect(deps.sendBeacon).toHaveBeenCalledOnce();
    const [url, form] = deps.sendBeacon.mock.calls[0];
    expect(url).toBe("https://proliferate.alps.science/experiment/e1/complete");
    expect(JSON.parse(form.get("data")).control_events).toEqual([{ event: "stop" }]);
    expect(form.get("participant_id")).toBe("p1");
  });

  it("closing the page early in show-only mode sends nothing, even with Proliferate URL parameters", () => {
    const { deps, handlers } = setup({ uploadMode: "show-only" });
    handlers.on_close();
    expect(deps.sendBeacon).not.toHaveBeenCalled();
  });

  it("closing the page early without Proliferate URL parameters sends nothing", () => {
    const { deps, handlers } = setup({ search: "" });
    handlers.on_close();
    expect(deps.sendBeacon).not.toHaveBeenCalled();
    expect(deps.submit).not.toHaveBeenCalled();
  });
});

describe("prolificIds", () => {
  it("reads Prolific's PROLIFIC_PID, STUDY_ID and SESSION_ID from the URL", () => {
    expect(prolificIds("?PROLIFIC_PID=a1&STUDY_ID=s2&SESSION_ID=x3&experiment_id=e1")).toEqual({
      prolific_pid: "a1",
      prolific_study_id: "s2",
      prolific_session_id: "x3",
    });
  });

  it("records null for any ID the URL doesn't have", () => {
    expect(prolificIds("")).toEqual({
      prolific_pid: null,
      prolific_study_id: null,
      prolific_session_id: null,
    });
  });
});
