# Testing Framework and KPI Benchmarks

## Principle
Build the smallest complete loop, test with real players, and decide from cohorts rather than anecdotes. Roblox recommends optimizing retention, engagement and monetization before scaling acquisition.

## Phase 1: concept validation
Before building a full game:
- Write the one-sentence premise.
- Identify the target audience and player fantasy.
- Draw the core loop in 4–6 steps.
- Explain the hook in a 5-second clip.
- Identify the first-session success moment.
- Define the reason to return after one day and one week.
- List the technical risks and cheapest test for each.

**Gate:** if a player cannot explain what is fun after a short test, simplify the concept.

## Phase 2: prototype test
Build only the loop needed to test the central mechanic. Recruit players who resemble the intended audience, including mobile users. Observe without coaching.

Record:
- Time to first meaningful action.
- Time to first fun / first success.
- Percentage reaching core loop.
- Round completion.
- Voluntary rematches.
- Confusion points and control errors.
- Performance, crashes and disconnects.
- Whether players invite or ask to play with friends.

**Gate:** players should voluntarily request another round or continue without being pushed.

## Phase 3: retention test
Track cohorts from first play:
- D1, D7 and D30.
- Daily and weekly cohort tables.
- Session length and sessions per player.
- Play days per user.
- Progression level distribution.
- Social participation and party size.
- First-play bounce and onboarding funnel.

Use Roblox's similar-game benchmarks if the experience has sufficient data. Do not invent a universal target. Compare against your own baseline and a relevant benchmark cohort.

## Phase 4: acquisition test
Only after the loop retains a representative sample:
- Test title, icon and thumbnails.
- Publish a small set of distinct TikTok creatives.
- Work with a few relevant small creators.
- Track campaign cohorts.
- Compare traffic source retention and monetization.
- Scale only channels that bring players who enjoy the game.

## Core KPI definitions
| KPI | Meaning | What it diagnoses |
|---|---|---|
| D1 / D7 / D30 | Return after 1 / 7 / 30 days | Habit, progression, endgame |
| First-play bounce | Users who leave after first play | Onboarding / expectation mismatch |
| Play-through rate | Users who play after seeing recommendation | Packaging relevance |
| Average session length | Time spent per session | Loop engagement; interpret carefully |
| Play days per user | Days active per user | Repeat habit |
| DAU/MAU | Daily active / monthly active | Stickiness |
| Payer conversion | Payers / active users | Purchase appeal and value |
| ARPPU | Revenue / payers | Spend among purchasers |
| ARPU | Revenue / all users | Overall monetization |
| Revenue per cohort | Cohort revenue over time | Acquisition quality and LTV |
| Crash/disconnect rate | Technical failure frequency | Reliability |

## Experiment design
1. State a single hypothesis.
2. Choose one primary metric and 1–3 guardrails.
3. Define audience and sample before starting.
4. Randomize cohorts where the platform supports it.
5. Run long enough to observe the intended metric.
6. Do not stop early because the first result looks exciting.
7. Check device, region and new/returning segments.
8. Record result, decision and follow-up.

Examples:
- Hypothesis: shorter onboarding increases D1 without reducing comprehension.
- Primary: D1 retention. Guardrails: core-loop completion, support/confusion reports.
- Hypothesis: a new thumbnail improves play-through without lowering first-session quality.
- Primary: play-through. Guardrails: first-play bounce and D1.
- Hypothesis: a cosmetic bundle increases payer conversion without harming retention.
- Primary: payer conversion. Guardrails: D1/D7 and fairness sentiment.

## Launch readiness checklist
- [ ] Main loop is understandable without developer help.
- [ ] Mobile controls and UI are usable.
- [ ] Matchmaking / server population works at low concurrency.
- [ ] No major exploit or data-loss path is known.
- [ ] Onboarding reaches the core loop quickly.
- [ ] Return reason exists beyond a daily login reward.
- [ ] Monetization is transparent and non-coercive.
- [ ] Purchases are server-validated and tested.
- [ ] Analytics events and cohort dashboards are verified.
- [ ] A realistic update cadence is sustainable.
- [ ] Community moderation and reporting are planned.
- [ ] TikTok clips show actual gameplay accurately.

## Decision rules
- **Keep:** player behavior and cohort metrics improve without guardrail damage.
- **Iterate:** players like the premise but repeatedly hit one fixable friction point.
- **Pivot:** the core mechanic does not create voluntary replay after multiple iterations.
- **Stop:** technical/content costs are incompatible with the team's capacity and evidence remains weak.

Sources: Roblox [Analytics](https://create.roblox.com/docs/production/analytics), [Retention](https://create.roblox.com/docs/production/analytics/retention), [Experiments](https://create.roblox.com/docs/production/experiments), [Discovery](https://create.roblox.com/docs/production/promotion/discovery).


## Roblox benchmark data: how to interpret it
Roblox's Analytics Dashboard documentation says similar-game benchmark scorecards become available when an experience has **100+ DAU**. The dashboard compares relevant KPIs against similar games and can break results down by age group, platform, OS, country and language. Its example shows a D1 retention 50th–90th percentile band of **12.11%–18.73%**. This is an illustrative dashboard example, **not a universal target or a guaranteed current benchmark for every genre**. Use the live scorecard for the actual experience and its comparable category.

Roblox also documents experiments with D1, D7, playtime, ARPU and ARPPU measurements. Treat retention and revenue guardrails together: a change that raises revenue while damaging retention may be a bad long-term trade.

References:
- [Roblox Analytics Dashboard and benchmark methodology](https://create.roblox.com/docs/production/analytics/analytics-dashboard)
- [Roblox Experiments and tracked metrics](https://create.roblox.com/docs/production/experiments)
