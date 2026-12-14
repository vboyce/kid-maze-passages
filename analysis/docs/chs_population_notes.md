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

There are no published figures for the whole pool, and no published time series of its demographics. That covers year by year, before vs. after COVID, and before vs. after the 2023 CHS relaunch. The sources checked were the NSF award records for Lookit (1429216, 1823919, 2209756), all 35 messages in the lookit-research mailing list, the CHS and Lookit FAQs, and the papers in the comparison section below.

**Pool size:**
- An NSF outcomes report (Dec 2022) says Lookit launched publicly in June 2020. In the year before Nov 2022, it ran over 11,000 sessions with over 2,900 unique children.
- The May 2023 relaunch email said about 10,000 families were on the platform.
- A July 2026 mailing-list message said over 17,000.

**The early "roughly representative" result doesn't describe today's pool.** Scott & Schulz (2017, Lookit Part 1) recruited through Amazon Mechanical Turk and paid \$3–5 per session; I checked this in the paper's text. Their sample:
- 50% had incomes under \$50k and 73% under \$75k (N = 552).
- Child race (N = 550 giving a race): 80% White, 9.2% Hispanic, 7.1% Black, 1.6% Asian, against the 2014 census figures of 77.4%, 17.4%, 13.2% and 5.4%.
- 9% were multilingual.

Recent CHS samples, recruited from the platform's own pool, are much higher-income and much more Asian (see the comparison section below).

**Snapshots on Lookit over time:**
- **Within-study snapshots:** Lapidow et al. (2021), three experiments with 2–5-year-olds, reported White shares and median incomes falling and rising between Nov 2020 and Apr 2021:
  - Nov–Dec 2020: 75% White, median \$110k;
  - Feb–Apr 2021: 66%, \$130k;
  - Apr 2021: 61%, \$100k.

  These are different studies, so this isn't a clean trend.
- **A lab pool through COVID (Cornell's in-person lab, not CHS):** Liu et al. (2021) found the share of parents with a graduate degree went from 66% before COVID to 84% at the April 2020 move online, then back to 69% by April 2021 after community outreach.
- **A real time series** would have to come from the CHS team. Note that the CHS terms restrict publishing demographics that can be linked to video.

## What demographics we have

- **Response export** (`data/identifiable/expt1/raw/10-13-2026-all-responses.json`): child-level fields only. These are gender, age, gestational age at birth, languages, conditions, and free-text "additional information". The cleaned versions are in `data/expt1/sessions.csv`.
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

## Compared with the US, Cambridge, and other child samples

**Our families, in census-style categories.** These are the 175 US families: 174 answered race, 171 education, and 149 income.
- Race/ethnicity is coded as Hispanic (any race), otherwise a single race alone, otherwise "two or more". MENA is counted as White, as the census does.
- Our question asks about anyone in the child's immediate family, not the child, so this is only approximately comparable.

**Population benchmarks:**
- **Sources:** Census population estimates (Vintage 2025), the 2020 Census, the ACS 2020–24 5-year estimates, and NCES Digest tables.
- **How they were computed:** a research agent computed the percentages from Census bulk files. I independently recomputed the US 8–12 race shares from the same Census file and they matched.
- **Universes:** these differ by row, as noted in the table.

| | our US families | US children | Cambridge children | Middlesex County children |
|---|---|---|---|---|
| Hispanic (any race) | 12% | 26.5% (ages 8–12, 2025) | 13.8% (ages 5–14, 2020 Census) | 13.1% (5–14, 2020) |
| White alone, non-Hispanic | 52% | 47.0% | 41.4% | 56.0% |
| Black alone, non-Hispanic | 5% | 13.5% | 19.1% | 5.8% |
| Asian alone, non-Hispanic | 18% | 6.0% | 12.2% | 13.5% |
| Two or more / other, non-Hispanic | 13% | 7.1% | 13.5% | 11.7% |
| Parent education: bachelor's or higher | 89% | 46.2% (children 5–17; highest of any related adult in the household, 2022) | not found (all adults 25+: 80.8%) | not found (adults 25+: 59.5%) |
| Parent education: graduate or professional degree | 47% | 22.3% | not found (adults 25+: 51.2%) | not found (adults 25+: 30.5%) |
| Income: median | \$100k band | \$98,766 (families with own children under 18, ACS 2020–24) | \$177,654 (±\$19,713) | \$184,940 |
| Income under \$50k | 18% | 25.2% | 20.1% | 13.2% |
| Income \$200k or more | 18% | 18.5% | 45.2% | 46.3% |
| Single parent/guardian | 8% | 24.7% (female or male householder, no spouse or partner; under 18, ACS 2020–24); 25.0% one parent (students 5–17, NCES 2019) | 20.9% (female or male householder, no spouse or partner; under 18) | 16.5% (same) |
| Area: urban / suburban / rural | 24 / 64 / 12% | city 29.7 / suburb 38.9 / town 10.8 / rural 20.3% (public-school enrollment by school locale, 2022) | — | — |

**Against US children,** our families are:
- much more educated (89% vs. 46% bachelor's or higher);
- more Asian (18% vs. 6%);
- less Black (5% vs. 13.5%) and less Hispanic (12% vs. 26.5%);
- about the same on median income and on the share over \$200k, with somewhat fewer under \$50k.

**Against Cambridge,** our families have similar Hispanic and Asian shares, far fewer Black families (5% vs. 19%), and much lower incomes. So the sample doesn't look local; it's a national, online, highly educated sample.

**Caveats on the benchmarks:**
- "Two or more races" isn't comparable across census sources. The ACS counts many Hispanic and "some other race" respondents as two or more races (18.9% of US children in the ACS, vs. 6.1% in the population estimates). The mutually exclusive figures above are from the population estimates (US) and the 2020 Census (Cambridge and Middlesex).
- The age ranges vary by row (8–12, 5–14, 5–17, under 18).
- Cambridge ACS estimates have large margins of error.
- No parent-education figure was found for Cambridge or Middlesex; the adults-25+ figures stand in for it and overstate parents' education.
- Income is per family, not per child.
- Locale is public-school enrollment, not where children live.

**Other samples of children.** A research agent opened about 33 papers in full text. All figures below were read in the source, and I spot-checked two of them myself (Stein & Pollak; Lookit Part 1). Race percentages are of children or families, as each paper reports them; several papers allow more than one race, as ours does.

| sample | route | ages | race/ethnicity | parent education | income |
|---|---|---|---|---|---|
| **our study 1** (185 families) | CHS | 8–12 | 69% White, 29% Asian, 12% Hispanic, 10% Black (any family member) | 47% graduate or professional degree | median \$100k band |
| Asaba et al. 2025, *Open Mind* (N=150) | CHS | 4–8 | 84 White, 24 Asian, 11 Hispanic, 1 Black, 24 multiracial (counts) | — | — |
| Grigoreva Crean & Tasimi 2025, *Open Mind*, Study 1a (N=95) | CHS (Zoom) | 6–9 | 63% White, 31% Asian, 11% Hispanic, 3% Black | — | — |
| Stein & Pollak 2026, *Dev Sci* (N=180) | CHS (2024) | 5–10 | 55% White, 17% Asian, 4% Hispanic, 19% multiracial | 49% advanced degree, 34% bachelor's | — |
| Zhang, Asaba & Leonard 2026, *Commun Psychol* (N=145–207) | CHS | 5–7 | majority White; e.g. Exp 1b: 116 White, 25 Asian, 22 Hispanic, 14 Black of 207 | mean 18.1 years of education | median \$90–100k |
| Cracknell et al. 2026, *Dev Sci* (N=64–96) | CHS | 5–7 | 41–65% White, 22–33% Asian, 2–5% Hispanic | 98–100% college degree or higher | mean \$100–117k |
| Rhodes et al. 2020, *J Cogn Dev* (N=1,021) | NYU online lab database | 3–13 | 73% White, 6% Asian, 5% Black, 4% Latinx, 11% multiracial | "most" bachelor's or higher | — |
| Liu et al. 2021, *Front Psychol* | Cornell lab pool, before COVID | children | 77% White | 66% graduate degree | 51% over \$100k |
| Ovans et al. 2025, *Open Mind* (N=356) | 3 lab databases plus community partners (Zoom) | 21 mo–10 y | 59% White, 12% Black, 5.5% Hispanic, 5% Asian | — | 9.6% below poverty |
| PING / NIH Toolbox, Akshoomoff et al. 2014 (N=1,020) | community postings in 8 metro areas | 3–21 | 53% White, 13% Black, 10% Asian; 23% Hispanic | 34% professional degree | 39% \$100k or more |
| ABCD, Heeringa & Berglund 2020 (N=11,874) | probability sample of schools | 9–10 | 52% NH White, 15% NH Black, 20% Hispanic (vs. ACS 52 / 13 / 24) | — | 11% \$200k or more (vs. ACS 7%) |

**What the comparison shows:**
- **Our sample is typical of recent CHS school-age samples.** Those report 41–84% White, 16–33% Asian (vs. about 6% of US children), 2–11% Hispanic, and mostly 1–9% Black. Incomes center around \$90–117k, and roughly half of parents have advanced degrees. Our Hispanic (12%) and Black (10%) shares are at or above the top of the published CHS range.
- **University lab pools are similarly skewed on education and income,** but less Asian than CHS (NYU 6%).
- **Community and school-based recruitment** (PING, ABCD, multi-lab community partners) comes much closer to US race/ethnicity. Even ABCD, with probability sampling of schools, has too few low-income families.
- **Reviews of the field** (Bornstein et al. 2013; Nielsen et al. 2017; Singh et al. 2023) find that most samples are convenience samples, race is often not reported, and samples are mostly White.

**Not found:** school-age in-lab samples from MIT, Harvard, Stanford, Yale or UW with demographics in the text. NYU and Cornell are the closest lab-pool examples.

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
- **Joining:** joined to sessions with `data/identifiable/expt1/hand-coded/participant_key.csv` (`response_uuid`); all 232 responses matched.
- **Analysis sample:** the sessions in `analysis/models/data_for_models/model_data.csv`.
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

**Population benchmarks.** The percentages are computed from these bulk files and tables:
- [Census population estimates, Vintage 2025, national by age/race/Hispanic origin](https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/national/asrh/nc-est2025-alldata-r-file12.csv)
- [Vintage 2025, Massachusetts counties](https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/counties/asrh/cc-est2025-alldata-25.csv)
- [2020 Census DHC, Massachusetts](https://www2.census.gov/programs-surveys/decennial/2020/data/demographic-and-housing-characteristics-file/Massachusetts/ma2020.dhc.zip), tables P12 and P12H–P12O
- ACS 2020–24 5-year summary files, tables B01001 (with H, I, B, D, G), B15003, B19125, B19131, B17020, B09005 and B16007 ([file pattern](https://www2.census.gov/programs-surveys/acs/summary_file/2024/table-based-SF/data/5YRData/))
- NCES Digest tables [104.70](https://nces.ed.gov/programs/digest/d23/tables/dt23_104.70.asp) (parent education), [102.90](https://nces.ed.gov/programs/digest/d22/tables/dt22_102.90.asp) (family structure and parent education, 2019) and [214.40](https://nces.ed.gov/programs/digest/d23/tables/dt23_214.40.asp) (enrollment by locale)

**Other child samples and reviews:**
- Asaba, Wu, Carrillo & Gweon (2025), *Open Mind*, [doi:10.1162/opmi.a.2](https://doi.org/10.1162/opmi.a.2)
- Grigoreva Crean & Tasimi (2025), *Open Mind*, [doi:10.1162/opmi.a.37](https://doi.org/10.1162/opmi.a.37)
- Stein & Pollak (2026), *Developmental Science*, [doi:10.1111/desc.70167](https://doi.org/10.1111/desc.70167)
- Zhang, Asaba & Leonard (2026), *Communications Psychology*, [doi:10.1038/s44271-026-00459-y](https://doi.org/10.1038/s44271-026-00459-y)
- Cracknell et al. (2026), *Developmental Science*, [doi:10.1111/desc.70124](https://doi.org/10.1111/desc.70124)
- Rhodes et al. (2020), *Journal of Cognition and Development*, [doi:10.1080/15248372.2020.1797751](https://doi.org/10.1080/15248372.2020.1797751)
- Lapidow, Tandon, Goddu & Walker (2021), *Frontiers in Psychology* 12:731404, [doi:10.3389/fpsyg.2021.731404](https://doi.org/10.3389/fpsyg.2021.731404)
- Liu et al. (2021), *Frontiers in Psychology* 12:715914, [doi:10.3389/fpsyg.2021.715914](https://doi.org/10.3389/fpsyg.2021.715914)
- Ovans et al. (2025), *Open Mind*, [doi:10.1162/opmi.a.16](https://doi.org/10.1162/opmi.a.16)
- Akshoomoff et al. (2014), *Neuropsychology*, [doi:10.1037/neu0000001](https://doi.org/10.1037/neu0000001)
- Heeringa & Berglund (2020), bioRxiv, [doi:10.1101/2020.02.10.942011](https://doi.org/10.1101/2020.02.10.942011)
- Bornstein, Jager & Putnick (2013), *Developmental Review*; Nielsen, Haun, Kärtner & Legare (2017), *JECP*; Singh, Cristia, Karasik, Rajendra & Oakes (2023), *Infancy*, [doi:10.1111/infa.12545](https://doi.org/10.1111/infa.12545) (figures checked in the 2021 preprint only)
- Scott, Chu & Schulz (2017), Lookit (Part 2), *Open Mind*, [doi:10.1162/OPMI_a_00001](https://doi.org/10.1162/OPMI_a_00001)
- NSF award 1823919 outcomes report (Lookit), and the [lookit-research mailing list archive](https://mailman.mit.edu/pipermail/lookit-research/)
