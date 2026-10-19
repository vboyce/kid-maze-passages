# Notes: who CHS families are, and the recruitment pipeline (expt 1)

Written 2026-10-19. Questions: how families end up on Children Helping Science (CHS) in the first place; who is on CHS in general; who our study 1 families are; whether the families we kept (finished, ≥80% accuracy) differ from everyone who started; and how long families had been on CHS.

All numbers about our families are aggregates over the 185 families in the 10-13-2026 export. The demographic file is identifiable and isn't in the repo (see "Data and method" at the end).

## How families get onto CHS

Every study 1 family came through CHS. The open question is how they joined CHS in the first place.

- I found no published data on where CHS families come from. I looked with web searches and by fetching CHS, Lookit and MIT pages.
- Channels that public pages show:
  - CHS's own website and social media (Facebook, X). One CHS post says its website is where "lots of families find studies".
  - Labs' own recruiting. Every lab's study runs on CHS, so a family recruited by any lab makes a CHS account and stays in the pool. This is inferred from how the platform works, not documented.
  - Press coverage, e.g. MIT's "Serious science at home".
  - Recruitment emails to registered families. The 2022 rename notice mentions them. These bring back existing families rather than recruiting new ones.
- I found nothing on whether CHS runs paid ads, or on sign-ups by source.
- CHS does ask. The parent demographic survey has an optional free-text question, "How did you hear about Lookit?" (`lookit_referrer`). I checked this in the CHS source code (`lookit/lookit-api`: `accounts/forms.py` and `accounts/models.py`). Researchers can download it as `demographic__lookit_referrer` (`exp/views/responses_data.py`). It is asked once, in the family's survey, so it records how they first heard about CHS, not how they found our study.

## General CHS population

There are no current figures for the whole pool. The most recent published numbers are for samples drawn from it:

| source | sample | race | income |
|---|---|---|---|
| Scott & Schulz, Lookit Part 1 (2017) | early Lookit accounts | "close to census" | half under \$50k, 73% under \$75k |
| a 2021 Frontiers study recruited on Lookit (doi:10.3389/fpsyg.2021.731404) | one study's participants | 75% White | median \$110k |
| our study 1 | 185 families | 69% White family member | median in the \$100k band |

- I took the 2017 and 2021 figures from search-result summaries and didn't read the papers. Check them before citing.
- The 2017 paper also reported 21 home languages besides English, 9% multilingual families, and that reaching parents without a high-school diploma would need extra outreach.
- A 2023 CHS relaunch announcement gave the pool as about 10,000 families.
- Taken at face value, our families look like the 2021 sample, not the early Lookit one. The pool may have become more affluent as it grew, but that rests on two data points.

## What demographics we have

- **Response export** (`data/10-13-2026-all-responses.json`): child-level fields only. These are gender, age, gestational age at birth, languages, conditions, and free-text "additional information". The cleaned versions are in `data_clean/sessions.csv`.
- **Demographic snapshots**, downloaded 2026-10-19 with a data dictionary. These are family-level fields from the parent survey, as they stood when the family did our study:
  - number of children, children's rounded ages, number of guardians;
  - race/ethnicity (tick all that apply);
  - parent age, gender and education;
  - income in bands;
  - country, US state, urban/suburban/rural;
  - "how did you hear about Lookit?";
  - free-text comments;
  - the date the snapshot was saved.

## Study 1 families (all 185)

Each family counts once, using the snapshot from its first response.

- **Where:** 96% in the US (37 states), plus Canada (5), China, Ecuador and Hong Kong. 62% suburban, 26% urban, 12% rural.
- **Who answered:** 94% of responding parents are women, mostly aged 35–44. 92% are two-guardian households.
- **Education:** 47% graduate or professional degree, 37% 4-year degree, 3% high school only.
- **Income:** median in the \$100k band, 18% over \$200k. 34 families didn't say.
- **Race/ethnicity** (any family member; 177 answered; 37 ticked more than one):

  | category | share of families |
  |---|---|
  | White | 69% |
  | Asian | 29% |
  | Hispanic/Latino | 12% |
  | Black | 10% |
  | Middle Eastern/North African | 2% |
  | Another race, ethnicity, or origin | 2% |
  | American Indian/Alaska Native | 1% |

- **How they heard about CHS** (my hand-coding of the free text):

  | source | share |
  |---|---|
  | Facebook or social media | 27% |
  | another lab or study (NYU, Stanford and others) | 19% |
  | friend or family | 14% |
  | web search | 9% |
  | CHS itself | 4% |
  | unspecified email | 4% |
  | other | 2% |
  | blank or unclear | 23% |

## Kept vs. not kept

Groups are at the family level:
- **Kept (152 families):** at least one child is in the analysis sample.
- **Finished, excluded (20):** read both stories, but no child made the sample, mostly because of accuracy.
- **Did not finish (13).**

The last two groups together are "not kept" (33).

| | kept | not kept | p |
|---|---|---|---|
| Black family member | 6% (9/146) | 26% (8/31) | 0.003 (Fisher) |
| White family member | 73% | 52% | 0.03 (Fisher) |
| parent with graduate/professional degree | 50% | 34% | 0.03 (Wilcoxon, education as ordinal) |
| parent with high school or some college only | 4% | 21% | (same test) |
| income under \$50k | 17% | 29% | 0.34 (Wilcoxon) |
| responding parent is a woman | 97% | 83% | 0.01 (Fisher) |
| heard about CHS via friend or family | 16% | 3% | 0.09 (Fisher, whole referrer table) |

- **No difference in:** country, urban/suburban/rural, number of guardians, parent age, Asian or Hispanic families.
- **The most robust result:** families with a Black family member were dropped at about four times the rate of others. That p stays below 0.05 after a Bonferroni correction for the roughly 15 tests run.
- **Tentative:** the education, gender and income differences point the same way, but the not-kept group is small and the tests weren't planned in advance.
- **Pipeline implication:** dropping out and the 80% accuracy filter take an already advantaged sample and remove less-advantaged families most.
- **Not separated:** accuracy exclusions from non-finishers (20 and 13 families).

## How long families had been on CHS

- **What the data can show:** researcher downloads have no account-creation date and no count of other studies done. The snapshot's save date is the closest proxy. The survey is filled in after joining, and the date changes when it's updated, so:
  - the time from snapshot to our session is a **minimum** for time on CHS;
  - the child's age when the snapshot was saved is a **maximum** for their age at joining.
- **Checks:** all 232 responses have a snapshot; none is dated after its response or before the child's birth.
- **Results, per child at their first session (212 children):**
  - **Time on CHS:** at least 2.7 years at the median. A quarter had been on for 4.4+ years, and snapshot dates go back to 2016.

    | time on CHS (minimum) | share of children |
    |---|---|
    | under 1 month | 3% |
    | 1 month–1 year | 17% |
    | 1–2 years | 19% |
    | 2–4 years | 33% |
    | 4+ years | 28% |

  - **Few newcomers:** only 7 children's families had saved the survey in the month before their session. Study 1 drew almost entirely on families already in the pool, not new sign-ups. That fits recruitment through CHS's emails to registered families.
  - **Child's age at the snapshot:** median 7.6 years, middle half 5.7–9.0, some under 1. So many families probably joined when the child was a preschooler, for studies of younger children, and stayed.
  - **Kept vs. not kept:** no difference in time on CHS (median 2.7 vs. 3.05 years, Wilcoxon p = 0.71). Here "kept" means the child's first session is in the analysis sample.
- **Number of studies done:** not in researcher downloads, as far as I can tell. Within study 1 there are 232 sessions from 212 children in 185 families.

## Open questions and possible next steps

- **Ask the CHS team** for platform-wide figures: `lookit_referrer` for all families, account-creation dates, studies per family, and pool demographics.
- **Split "not kept"** into accuracy exclusions vs. non-finishers, if the Black–White gap becomes something to report. Small numbers.
- **Move the demographic download** into `data/` (gitignored), and add a de-identified family-level summary to the import step. That needs IRB coverage for these fields.

## Data and method

- **Demographic data:** `Development-of-Reading--Read-about-whales-and-dinosaurs-_all-demographic-snapshots(1).csv` and its `-dict.csv`, downloaded from CHS on 2026-10-19 into `~/Downloads`. They are not in the repo.
- **Joining:** joined to sessions with `data/participant_key.csv` (`response_uuid`); all 232 responses matched.
- **Analysis sample:** the sessions in `data_clean/model_data.csv`.
- **Code:** a one-off R script, not in the repo (it was in the session scratchpad).
- **Referrer categories:** coded by keyword. Facebook, "fb" and other social media → social media; friend/sister/brother/family/coworker/word of mouth → friend or family; lab, university or study names → another lab or study; Google/internet search/"online" → web search; the CHS name or website → CHS itself; "email"/"outlook email" → unspecified email; "n/a", "created it", "I don't remember" and blank → blank or unclear.
- **Race/ethnicity:** matched by the full category names, because some contain commas.
- **Income:** coded as the lower bound of each band, with "over \$200k" counted as \$200k and "prefer not to answer" as missing.
- **Data quirk:** one parent-age value is "45-59", which isn't an option in the data dictionary; it was left as is.
- **Tests:** Fisher's exact test (simulated p, 100,000 replicates, for tables bigger than 2×2) and Wilcoxon for income and education. They're exploratory and uncorrected unless stated.

## Sources

- [CHS FAQ](https://childrenhelpingscience.com/faq/), [CHS home](https://childrenhelpingscience.com/), [CHS privacy policy](https://childrenhelpingscience.com/privacy/), [CHS terms of use](https://childrenhelpingscience.com/termsofuse/)
- [CHS on Facebook](https://www.facebook.com/ChildrenHelpingScience/), [CHS on X](https://x.com/helping_science)
- [CHS relaunch announcement (SRCD Commons)](https://commons.srcd.org/discussion/join-the-children-helping-science-relaunch-your-new-improved-hub-for-online-developmental-research)
- [Lookit project overview](https://lookit.readthedocs.io/en/develop/vision-for-lookit.html)
- [2022 lookit-research mailing-list post on the rename](https://mailman.mit.edu/pipermail/lookit-research/2022-March/000024.html)
- [Serious science at home (MIT BCS)](https://bcs.mit.edu/news/serious-science-home), [MIT outreach page for CHS](https://outreach.mit.edu/program/children-helping-science/)
- [APS: recruit online participants with CHS](https://www.psychologicalscience.org/publications/observer/announcements/recruit-online-participants-with-children-helping-science.html)
- Scott & Schulz (2017), Lookit (Part 1): [Open Mind](https://direct.mit.edu/opmi/article/1/1/4/2933/Lookit-Part-1-A-New-Online-Platform-for), [ResearchGate](https://www.researchgate.net/publication/312406915_Lookit_Part_1_A_New_Online_Platform_for_Developmental_Research), [DSpace@MIT](https://dspace.mit.edu/handle/1721.1/127709)
- [Frontiers in Psychology 2021, doi:10.3389/fpsyg.2021.731404](https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2021.731404/full)
- [Bacon, Weaver & Saffran (2021), cites Scott & Schulz](https://pmc.ncbi.nlm.nih.gov/articles/PMC8497712)
- [lookit-api source](https://github.com/lookit/lookit-api): `accounts/models.py`, `accounts/forms.py`, `exp/views/responses_data.py`
