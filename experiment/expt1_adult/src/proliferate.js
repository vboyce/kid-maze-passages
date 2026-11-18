// Proliferate's client (proliferate.js), as copied into jspsych-maze's source/src/.
// Changes for the adult study:
//   - Without experiment_id/participant_id in the URL, submit() no longer falls
//     back to a debug display: it tells the participant their data could not be
//     saved and throws, so a broken study link can't silently lose data. The
//     debug display (data shown, nothing uploaded) needs an explicit ?debug.
//   - The completion URL and the ID parsing are exported for submit.js.
//   - The unused mmturkey compatibility shim is gone.
import $ from "jquery";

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

function isDebugRun(search) {
  return new URLSearchParams(search).has("debug");
}

const MISSING_IDS_HTML =
  "<p><strong>Sorry, your data could not be saved.</strong></p>" +
  "<p>The study link was missing its study IDs. Please message the researcher on Prolific " +
  "so we can sort this out.</p>";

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

function showDebugDisplay(expdata) {
  const div = $("<div></div>");
  div.css({
    "font-family": '"HelveticaNeue-Light", "Helvetica Neue Light", "Helvetica Neue", sans-serif',
    "font-size": "14px",
    float: "right",
    padding: "1em",
    background: "#dfdfdf",
  });
  div.html(
    "<p><b>Debug mode</b> (?debug in the URL): nothing was uploaded.</p>" +
      "Here is the data that would have been submitted: <ul>" + htmlify(expdata) + "</ul>"
  );
  $("body").append(div);
}

function showInThanksOrBody(html) {
  if ($("#thanks").length > 0) {
    $("#thanks").html(html);
  } else {
    $("body").append(html);
  }
}

export const proliferate = {
  // success_fct: called with Proliferate's response instead of the default
  // redirect to the completion URL. failure_fct: likewise for a failed upload.
  submit: function (expdata, success_fct, failure_fct) {
    const search = window.location.search;
    if (isDebugRun(search)) {
      showDebugDisplay(expdata);
      return;
    }

    const { experiment_id, participant_id } = proliferateIds(search);
    if (!experiment_id || !participant_id) {
      showInThanksOrBody(MISSING_IDS_HTML);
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
      .done(function (data) {
        if (success_fct != null) {
          success_fct(data);
          return;
        }
        const completionURL = data["completion_URL"];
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
      })
      .fail(function (data) {
        if (failure_fct != null) {
          failure_fct(data);
          return;
        }
        if ($("#thanks").length > 0) {
          $("#thanks").html(
            "<p><strong>Oooops, an error occurred!</strong></p>" +
              "<p>Please message the researcher to get compensated. " +
              "We apologize for any inconvenience caused.</p>"
          );
        } else {
          alert(
            "Oooops, an error occurred! \n\n" +
              "Please message the researcher to get compensated. " +
              "We apologize for any inconvenience caused."
          );
        }
      });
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
