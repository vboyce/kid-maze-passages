// Data submission to Proliferate (https://proliferate.alps.science), adapted
// from jspsych-maze's source/src/submit.js. Changes for the adult study:
//   - the payload also carries control_events (pause/resume/stop, see controls.js);
//   - a participant who used Stop study is not paid, so after a successful
//     upload they see a "return the study" message instead of being redirected
//     to Prolific's completion URL.
//
// Returns on_finish / on_close handlers for initJsPsych that submit at most once:
//   - on_finish submits with `submit` (proliferate.submit), passing uploadMode
//     on ("upload" or "show-only", see proliferate.js).
//   - on_close (the page is closed early) sends the partial data by beacon,
//     but only in upload mode and only when the page has experiment_id and
//     participant_id: the page is closing, so there is no one to show an error to.
//
// Dependencies are passed in so the handlers can be tested without a browser:
//   getPayload()          -> { trials, control_events }
//   submit(data, { uploadMode, onSuccess }) -> proliferate.submit; onSuccess null = its default redirect
//   sendBeacon(url, form) -> navigator.sendBeacon
//   search                -> window.location.search
//   wasStopped()          -> true if the participant used Stop study
//   showReturnMessage()   -> tells a stopped participant to return the study on Prolific
//   uploadMode            -> "upload" on Prolific, "show-only" for a local test run
import { checkUploadMode, proliferateCompleteUrl, proliferateIds } from "./proliferate.js";

export function makeSubmitHandlers({ getPayload, submit, sendBeacon, search, wasStopped, showReturnMessage, uploadMode }) {
  checkUploadMode(uploadMode);
  let submitted = false;

  function on_finish() {
    if (submitted) return;
    submitted = true;
    const onSuccess = wasStopped() ? () => showReturnMessage() : null;
    submit(getPayload(), { uploadMode, onSuccess });
  }

  function on_close() {
    if (submitted || uploadMode !== "upload") return;
    const { experiment_id, participant_id } = proliferateIds(search);
    if (!experiment_id || !participant_id) return;
    submitted = true;
    const formData = new FormData();
    formData.append("data", JSON.stringify(getPayload()));
    formData.append("participant_id", participant_id);
    sendBeacon(proliferateCompleteUrl(experiment_id), formData);
  }

  return { on_finish, on_close };
}

// Prolific appends these to the study URL; recorded so the data can be
// cross-checked against Prolific's records.
export function prolificIds(search) {
  const params = new URLSearchParams(search);
  return {
    prolific_pid: params.get("PROLIFIC_PID"),
    prolific_study_id: params.get("STUDY_ID"),
    prolific_session_id: params.get("SESSION_ID"),
  };
}
