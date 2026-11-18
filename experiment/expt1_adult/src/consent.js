import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";

// Prolific consent language from the CPL lab protocol (COUHES #1605559077, PI Roger Levy),
// file "11_1605559077 prolific_consent (002).pdf". Before launch: confirm the protocol's
// renewal and that this is still the approved text (~/notes/claude/Kid-maze adult IRB check.md).
const CONSENT_TEXT =
  "This study is part of a MIT scientific research project. Your decision to complete this study " +
  "is voluntary. There is no way for us to identify you. The only information we will have, in " +
  "addition to your responses, is the demographic information you provided to Prolific and the " +
  "time at which you completed the survey. The results of the research may be presented at " +
  "scientific meetings or published in scientific journals. Clicking on the link below indicates " +
  "that you are at least 18 years of age and agree to complete this study voluntarily.";

// Adults see the children's materials unchanged, so they are told why it feels aimed at kids.
const DESIGNED_FOR_CHILDREN_TEXT =
  "<h2>This study was designed for children.</h2>" +
  "<p>You'll see the same instructions, stories and pictures that 8&ndash;12-year-olds saw, " +
  "so some of it will feel aimed at kids.</p>" +
  "<p>Please do it the way it is, as carefully as you can. " +
  "We're comparing how adults and children read.</p>";

function textPage(html) {
  return `<div style="max-width:620px;margin:0 auto;text-align:left;line-height:1.6">${html}</div>`;
}

export function buildConsentTimeline() {
  return [
    {
      type: HtmlButtonResponsePlugin,
      stimulus: textPage(`<h2>Consent</h2><p>${CONSENT_TEXT}</p>`),
      choices: ["I consent"],
      data: { screen: "consent" },
    },
    {
      type: HtmlButtonResponsePlugin,
      stimulus: textPage(DESIGNED_FOR_CHILDREN_TEXT),
      choices: ["Continue"],
      data: { screen: "designed_for_children" },
    },
  ];
}
