import SurveyHtmlFormPlugin from "@jspsych/plugin-survey-html-form";
import HtmlButtonResponsePlugin from "@jspsych/plugin-html-button-response";
import { IMAGE_BASE_URL } from "./images.js";

const THANKS_GIF = "115176-703930484_tiny-ezgif.com-video-to-gif-converter.gif";
export const THANKS_IMAGES = [IMAGE_BASE_URL + THANKS_GIF];

export function buildThanksTrial() {
  return {
    type: HtmlButtonResponsePlugin,
    stimulus:
      `<h2>Thanks for reading!</h2>` +
      `<img src="${IMAGE_BASE_URL}${THANKS_GIF}"` +
      ` alt="Penguins celebrating" style="width:40%;max-height:25vh;object-fit:contain;display:block;margin:8px auto;">`,
    choices: ["Continue"],
    button_html: ['<button class="jspsych-btn">%choice%</button>'],
  };
}

const GENDER_OPTIONS = ["Male", "Female", "Non-binary", "Prefer to self-describe", "Decline to state"];

const EDUCATION_OPTIONS = [
  "Less than high school",
  "High school diploma or equivalent",
  "Some college",
  "Bachelor's degree",
  "Graduate degree",
  "Prefer not to say",
];

function question(label, inputHtml) {
  return `<div style="margin-bottom:18px"><p style="margin-bottom:6px"><b>${label}</b></p>${inputHtml}</div>`;
}

function radioButtons(name, options) {
  return options
    .map((o) => `<label style="display:block"><input type="radio" name="${name}" value="${o}"> ${o}</label>`)
    .join("");
}

function dropdown(name, options) {
  const optionTags = options.map((o) => `<option value="${o}">${o}</option>`).join("");
  return `<select name="${name}"><option value="" selected></option>${optionTags}</select>`;
}

// One page; all questions optional. Field names become the response columns.
export function buildAdultSurvey() {
  const html =
    `<div style="max-width:620px;margin:0 auto;text-align:left">` +
    question("How old are you?", `<input type="number" name="age" min="18" max="120">`) +
    question(
      "Please select your gender.",
      radioButtons("gender", GENDER_OPTIONS) +
        `<input type="text" name="gender_self_describe" placeholder="Self-describe (optional)" style="margin-top:4px">`
    ) +
    question("What is the highest level of education you have completed?", dropdown("education", EDUCATION_OPTIONS)) +
    question(
      "What is your native language? If you have more than one, list them all.",
      `<input type="text" name="native_languages" size="40">`
    ) +
    question(
      "Were there any problems or anything confusing? Any other comments?",
      `<textarea name="comments" rows="4" cols="50"></textarea>`
    ) +
    `</div>`;
  return {
    type: SurveyHtmlFormPlugin,
    preamble: "<h2>A few questions before you go</h2><p>All questions are optional.</p>",
    html,
    button_label: "Continue",
    data: { screen: "adult_survey" },
  };
}

export function buildDebrief() {
  const body =
    "<h2>Thanks for participating in our study!</h2>" +
    "<p><b>Purpose: </b>This study is about when words are harder or easier to read, and how that changes as children grow up. " +
    "Adults take longer to read words that are less common (like porcupine) or that don't fit the context (like barked in 'The cat barked'). " +
    "These patterns suggest that adults build expectations about what the next word is as they read. " +
    "We ran this study with 8&ndash;12-year-olds, and we're running the same materials with adults so we can compare how children's and adults' reading times vary with how common or predictable words are.</p>" +
    "<p><b>What happened in the study: </b>You read sentences two words at a time, picking the word that continues the sentence. " +
    "This slows reading down so we can measure how long you spent on each word.</p>" +
    "<p>To learn more about what happens moment by moment as people read, see " +
    "<a href='https://blog.donders.ru.nl/word-forecasts-how-your-brain-reads-into-the-future/?lang=en' target='_blank'>this blogpost from Donders University</a>.</p>" +
    "<p>If you have questions, you can contact Veronica Boyce at vboyce@mit.edu.</p>";
  return {
    type: HtmlButtonResponsePlugin,
    stimulus: `<div style="max-width:620px;margin:0 auto;padding:0 24px;font-size:1.05em;line-height:1.7;text-align:left">${body}</div>`,
    choices: ["Finish"],
    button_html: ['<button style="padding:12px 36px;font-size:1.1em;border-radius:8px;background:#4a7fcb;color:white;border:none;cursor:pointer;margin-top:8px">%choice%</button>'],
    data: { screen: "debrief" },
  };
}
