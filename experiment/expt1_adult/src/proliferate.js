// Client for Proliferate (https://proliferate.alps.science), which uploads the
// data and sends a Prolific participant to the study's completion URL.
//
// Every caller says what should happen to the data, so a study can't end up
// not uploading by accident:
//   uploadMode "upload"    - post to Proliferate. Proliferate's experiment_id and
//                            participant_id must be in the URL; if they aren't, the
//                            participant is told the data wasn't saved, and it throws.
//   uploadMode "show-only" - show the data on the page and upload nothing (the
//                            public demos, local test runs).
import $ from "jquery";

const UPLOAD_MODES = ["upload", "show-only"];

const CONTACT_RESEARCHER_HTML =
  "<p>Please message the researcher on Prolific so we can sort this out.</p>";

export function checkUploadMode(uploadMode) {
  if (!UPLOAD_MODES.includes(uploadMode)) {
    throw new Error(
      `proliferate: uploadMode must be one of ${UPLOAD_MODES.join(", ")}; got ${JSON.stringify(uploadMode)}.`
    );
  }
}

export function proliferateCompleteUrl(experimentId) {
  return `https://proliferate.alps.science/experiment/${experimentId}/complete`;
}

function proliferatePingUrl(experimentId) {
  return `https://proliferate.alps.science/experiment/${experimentId}/ping`;
}

export function proliferateIds(search) {
  const params = new URLSearchParams(search);
  return {
    experiment_id: params.get("experiment_id"),
    participant_id: params.get("participant_id"),
  };
}

function htmlify(obj) {
  if (obj instanceof Array) {
    return "[" + obj.map((o) => htmlify(o)).join(",") + "]";
  } else if (typeof obj == "object" && obj !== null) {
    const strs = [];
    for (const key in obj) {
      if (Object.prototype.hasOwnProperty.call(obj, key)) {
        strs.push("<li>" + htmlify(key) + ": " + htmlify(obj[key]) + "</li>");
      }
    }
    return "{<ul>" + strs.join("") + "</ul>}";
  } else if (typeof obj == "string") {
    return '"' + obj + '"';
  } else if (typeof obj == "undefined") {
    return "[undefined]";
  } else {
    return String(obj);
  }
}

function showData(expdata) {
  const div = $("<div></div>");
  div.css({
    "font-family": '"HelveticaNeue-Light", "Helvetica Neue Light", "Helvetica Neue", sans-serif',
    "font-size": "14px",
    float: "right",
    padding: "1em",
    background: "#dfdfdf",
  });
  div.html("Here is the data that would have been submitted: <ul>" + htmlify(expdata) + "</ul>");
  $("body").append(div);
}

function showInThanksOrBody(html) {
  if ($("#thanks").length > 0) {
    $("#thanks").html(html);
  } else {
    $("body").append(html);
  }
}

function showCompletionLink(completionURL) {
  $("#uploading-text").hide();
  $("#thanks-text").html(
    "Thanks for your time!<br><br>" +
      "If you are not automatically redirected, please click on the following completion URL:" +
      '<br> <a href="' + completionURL + '">' + completionURL + "</a>"
  );
  $("#thanks-text").show();
  window.setTimeout(function () {
    window.location.href = completionURL;
  }, 2000);
}

function upload(expdata, onSuccess) {
  const { experiment_id, participant_id } = proliferateIds(window.location.search);
  if (!experiment_id || !participant_id) {
    showInThanksOrBody(
      "<p><strong>Sorry, your data could not be saved.</strong></p>" +
        "<p>The study link was missing its study IDs.</p>" + CONTACT_RESEARCHER_HTML
    );
    throw new Error(
      "proliferate.submit: the URL has no " +
        (experiment_id ? "participant_id" : "experiment_id") +
        ", so the data was not uploaded."
    );
  }

  if ($("#thanks").length > 0 && $("#uploading-text").length == 0) {
    $("#thanks").html(
      '<p class="big" id="uploading-text">Uploading data... Please don\'t close this window!</p>' +
        '<p class="big" id="thanks-text">Thanks for your time!</p>'
    );
  }
  $("#uploading-text").show();
  $("#thanks-text").hide();

  $.post(proliferateCompleteUrl(experiment_id), {
    data: JSON.stringify(expdata),
    participant_id: participant_id,
  })
    .done(function (response) {
      if (onSuccess != null) {
        onSuccess(response);
        return;
      }
      if (!response["completion_URL"]) {
        showInThanksOrBody(
          "<p><strong>Your data was saved, but we couldn't get your completion link.</strong></p>" +
            CONTACT_RESEARCHER_HTML
        );
        throw new Error("proliferate.submit: Proliferate's response has no completion_URL.");
      }
      showCompletionLink(response["completion_URL"]);
    })
    .fail(function () {
      showInThanksOrBody(
        "<p><strong>Oooops, an error occurred!</strong></p>" +
          "<p>Please message the researcher to get compensated. " +
          "We apologize for any inconvenience caused.</p>"
      );
    });
}

export const proliferate = {
  // onSuccess (upload mode only): called with Proliferate's response instead of
  // the default redirect to the completion URL.
  submit: function (expdata, { uploadMode, onSuccess = null } = {}) {
    checkUploadMode(uploadMode);
    if (uploadMode === "show-only") {
      showData(expdata);
      return;
    }
    upload(expdata, onSuccess);
  },
};

// Tells Proliferate every minute that the participant is still active.
$(document).ready(function () {
  const { experiment_id, participant_id } = proliferateIds(window.location.search);
  if (experiment_id && participant_id) {
    window.setInterval(function () {
      $.post(proliferatePingUrl(experiment_id), { active: true, participant_id: participant_id });
    }, 60000);
  }
});
