import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import { IMAGE_BASE_URL } from "./images.js";

const MIT_LOGO = IMAGE_BASE_URL + "mit_logo.png";
export const CONSENT_IMAGES = [MIT_LOGO];

// Prolific consent language from the CPL lab protocol (COUHES #1605559077, PI Roger Levy),
// file "11_1605559077 prolific_consent (002).pdf". Before launch: confirm the protocol's
// renewal and that this is still the approved text (~/notes/claude/Kid-maze adult IRB check.md).
const CONSENT_TEXT =
  "This study is part of a MIT scientific research project. Your decision to complete this study " +
  "is voluntary. There is no way for us to identify you. The only information we will have, in " +
  "addition to your responses, is the demographic information you provided to Prolific and the " +
  "time at which you completed the survey. The results of the research may be presented at " +
  "scientific meetings or published in scientific journals. <b>Clicking on the link below indicates " +
  "that you are at least 18 years of age and agree to complete this study voluntarily.</b>";

// Adults see the children's materials unchanged, so they are told why it feels aimed at kids.
const DESIGNED_FOR_CHILDREN_TEXT =
  "<h2>Heads up!</h2><p>This study was designed for children. " +
  "You'll see the same instructions and pictures that children will see.</p>";

function textPage(html) {
  return `<div style="max-width:620px;margin:0 auto;text-align:left;line-height:1.6">${html}</div>`;
}

export function buildConsentTimeline() {
  return [
    {
      type: HtmlButtonResponsePlugin,
      stimulus: textPage(
        `<img src="${MIT_LOGO}" alt="MIT" style="height:60px;display:block;margin:0 auto 12px">` +
          `<h2>Consent</h2><p>${CONSENT_TEXT}</p>`,
      ),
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
