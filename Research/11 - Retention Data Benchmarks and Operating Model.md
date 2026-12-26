# Retention Data Benchmarks and Operating Model

## 1. Definitions that must not be mixed
Roblox's retention dashboard uses a new-user cohort based on the user's first-play date:
- **D1:** returned the next day.
- **D7:** returned after one week (Roblox docs describe return on Day 7 / the 8th day after the initial day in explanatory wording).
- **D30:** returned after one month.
The dashboard may not yet show D7/D30 for recent cohorts because the full observation window has not elapsed.

Roblox also provides cumulative cohort measures:
- 7-day playtime per user.
- 7-day player conversion.
- 7-day revenue per user.
- 30-day revenue per user.

Use cohort retention, not DAU alone. DAU can rise because acquisition rises while new-player retention deteriorates.

## 2. Published benchmark example
Roblox's Analytics Dashboard documentation gives an **illustrative** similar-game D1 retention band: 50th percentile 12.11%, 90th percentile 18.73%. In that example:
- 50% of similar games have D1 at or below 12.11%.
- 10% of similar games have D1 at or above 18.73%.

This is not a universal target, a Roblox-wide average, or a promise that the same band applies to every genre. Use the live dashboard benchmark for the game's actual similar-player cohort.

Roblox says benchmark scorecards are available when an experience has 100+ DAU, and benchmarks can be broken down by age group, platform, OS, country and language. Benchmark tiers for overall game success use the top 1,000 games by total playtime over a rolling 30-day period, excluding experiences younger than 30 days. Read the dashboard's methodology before comparing.

## 3. What Roblox says moves each retention stage

| Metric | Primary design lever | Questions |
|---|---|---|
| D1 | Core loop, first-time user experience, performance | Does the player reach fun quickly? Are controls clear? Does it run smoothly? |
| D7 | Progression, goals, content variety, balanced difficulty | Is there a meaningful next milestone? Is there enough variation? |
| D30 | Endgame, update cadence, social mechanics | What remains after the main progression? Why return with friends? |

Roblox's documentation suggests smaller updates every 2–4 weeks and larger feature updates every 2–3 months as a common cadence. Treat this as guidance, not a rigid requirement. A small team should choose a sustainable schedule rather than promise updates it cannot ship.

## 4. Retention and monetization must be measured together
For each first-play cohort, track:
- D1 / D7 / D30.
- Average session time and sessions per user.
- 7D and 30D revenue per user.
- Payer conversion and ARPPU.
- Play days per user.
- New user acquisition source.
- Platform, OS, country and age-group breakdowns where privacy and sample-size requirements allow.

A monetization change that raises short-term ARPPU but reduces D7/D30 can reduce lifetime value. Track purchaser and non-purchaser cohorts separately, while avoiding causal claims unless an experiment supports them.

## 5. Practical diagnostic tree
- **Low D1:** onboarding, first-session friction, controls, loading, server population, expectation mismatch, weak core loop.
- **Good D1 / low D7:** progression is too shallow, too grindy, repetitive or not legible.
- **Good D7 / low D30:** endgame, content cadence, social mechanics or stale meta.
- **Good retention / low monetization:** product relevance, value communication, pricing, catalog discovery; do not add pay-to-win to force conversion.
- **Good views / weak first-play:** content is misleading, wrong audience, title/thumbnail mismatch, or game not available/clear.
- **High revenue / worsening retention:** monetization pressure, poor perceived value, unfair advantages or overuse of prompts.

## 6. A minimum measurement sheet
For each weekly cohort record:
| Field | Definition |
|---|---|
| Cohort start | First-play date/week |
| New users | Unique first-time players |
| D1 / D7 / D30 | Return rate by elapsed cohort day |
| First-play bounce | Leave before reaching core loop |
| Core-loop activation | Reach the primary repeatable action |
| Average session | Mean session duration; inspect median too |
| Sessions/user | Number of sessions in observation window |
| Play days/user | Distinct active days |
| Payer conversion | Unique payers / eligible cohort users |
| ARPPU | Revenue / unique payers |
| Revenue/user | Cohort revenue / cohort users |
| Acquisition source | Home, search, external, invite, campaign |
| Device | Mobile, desktop, console |
| Version | Build/update exposure |

## 7. Measurement breaks and comparability warnings
Roblox announced an October 12, 2026 change to how impressions, clicks and plays from Home, Search and Charts are recorded. Roblox said counts may rise and play-through rate may fall slightly because more impressions are captured; historical data is not rewritten. When evaluating trend lines, compare pre-Oct 12 periods with each other and post-Oct 12 periods with each other, or annotate the break.

Do not:
- Compare a game's first 3 days of D7 with a mature game's D7.
- Compare raw retention across different acquisition channels without segmentation.
- Treat session duration as a pure good; long sessions can indicate friction or idle time.
- Use one viral cohort as a representative baseline.
- confuse retention percentages with daily active users or concurrent players.

## Sources
- [Roblox Retention documentation](https://create.roblox.com/docs/production/analytics/retention)
- [Roblox Analytics dashboard and benchmark explanation](https://create.roblox.com/docs/production/analytics/analytics-dashboard)
- [Roblox Analytics overview](https://create.roblox.com/docs/production/analytics)
- [Roblox discovery measurement update, Oct 12 2026](https://devforum.roblox.com/t/improved-discovery-measurement-in-creator-analytics/4930122)


## 7. Cross-platform retention: do not confuse player return with video retention

### Roblox (game retention)
Use first-play cohorts and report D1, D7 and D30 returning players. Roblox's discovery guidance now considers a 28-day window, including D1, D2–7 and D8–28 behavior. Track play days, play-through, first-play bounce, playtime and intentional co-play. The published similar-game D1 example of 12.11%–18.73% is illustrative only; use the live benchmark for the game's category and audience.

### YouTube (viewer retention)
Track video-level audience retention curves, average view duration, average percentage viewed, first 30-second intro retention, returning viewers, unique viewers, impressions click-through rate and end-screen/card transitions. Compare Shorts to Shorts and long-form to long-form; video length and intent change the baseline. Use retention curves to find the exact moments viewers leave, rewatch or skip. A high view count with poor average percentage viewed may mean the hook attracted the wrong audience or the payoff arrived too late.

### TikTok (video and audience signals)
Track average watch time, completion rate, rewatch behavior, shares, saves, comments, profile visits, follows and search-led discovery where available. Interpret these per format and audience. A clip with high reach but few qualified profile actions may be entertaining without creating game demand.

### Cross-platform attribution chain
For every campaign or creator test, record: content ID → platform → creator/account → link/code or attribution method → Roblox landing experience → new-player cohort → D1/D7/D30. Measure cost per qualified visit and cost per retained player, not just CPM, views or likes. Use a holdout or matched cohort when feasible; attribution is directional if the platform cannot provide user-level linkage.

### Guardrails
- Do not compare Shorts completion directly with a 12-minute YouTube video average percentage viewed.
- Do not compare TikTok views with Roblox visits as if one view equals one potential player.
- Do not infer that a viral creator post caused retention changes without cohort and control analysis.
- Segment by device, geography, acquisition source, party size and age-appropriate cohort when sample sizes and privacy rules permit.
- Protect player experience: higher video engagement is not a win if it brings mismatched players who bounce immediately.


## 8. Late-2026 analytics update: segment before you diagnose
Roblox's August 2026 analytics update describes additional segmentation dimensions including in-game activity, engagement level, platform activity, tenure and platform spend. Use these to identify whether retention changes are concentrated in new players, veterans, low-activity cohorts, particular devices or spend segments. A strong overall D1 can hide a weak mobile onboarding funnel; a strong D30 among veterans can hide poor new-player conversion.

The 2026 Roblox Replay reports 130M+ DAUs and 90B+ hours on-platform, plus 3B+ hours played with friends per month and 476M avatar updates per day. These are platform-scale engagement/context metrics, not retention percentages and not targets for an individual experience. Replay also says the average player tries about 18 new games and plays about 26 total per month across 4+ genres. This implies high discovery competition: a game needs a fast first payoff and a distinctive reason to be chosen again.

## 9. Cohort interpretation rules
- Compare the same acquisition source and device before attributing a retention change to a game update.
- Split first-time and returning players; do not blend them into one average.
- Track friend/party acquisition separately because social cohorts can behave differently.
- Track payer and non-payer retention independently; a purchase should not be mistaken for loyalty.
- For live updates, annotate cohort start dates and major content releases so the team can distinguish seasonality from product impact.


## 2026 data quality and cross-platform comparability addendum
- Roblox D1/D7/D30 are first-play cohort return measures. The cohort is anchored on first play date; recent cohorts cannot yet have complete D7/D30 data.
- Roblox's analytics can also report cumulative 7-day playtime/user, 7-day player conversion, 7-day revenue/user and 30-day revenue/user. Keep these separate from retention percentages.
- Roblox discovery analysis includes first-session play-through/bounce and later signals such as intentional co-play days, qualified play sessions, spend days and Robux spend across D1, D2–7 and D8–28.
- YouTube audience retention is video-level and format-specific. Track intro retention, average view duration, average percentage viewed, returning viewers, unique viewers and impressions CTR. Compare Shorts to Shorts and long-form to long-form.
- TikTok content retention should be evaluated with average watch time, completion, rewatches, shares, saves, comments, profile visits, follows and search discovery. No universal TikTok-account D1/D7/D30 metric is directly comparable with Roblox game retention.
- **No apples-to-apples public retention benchmark exists across these three platforms.** Use native analytics and measure the chain from content source to qualified Roblox visit to first-play cohort to D1/D7/D30.
- Benchmark grade: Roblox SEC annual operating metrics = high-confidence company data; Creator Hub definitions = high-confidence product documentation; platform recaps = first-party but window-specific; Tubular/Activate views and historical TikTok MAU compilations = third-party estimates with definition caveats.
