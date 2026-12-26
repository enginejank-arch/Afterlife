# 46 - Roblox Retention Measurement and Cohort Experiment Playbook (2026)

**Research cut-off:** 2026-12-26  
**Purpose:** turn official Roblox analytics definitions and discovery guidance into a practical retention measurement system. This is an operating playbook, not a claim that any competitor's private retention is known.

## 1. What retention actually means

Roblox Creator Analytics defines retention as the share of users who return after their first experience visit:
- **D1:** return one day after first play.
- **D7:** return seven days after first play.
- **D30:** return thirty days after first play.

Cohorts are grouped by the date of a user's first play. The same acquisition cohort should be compared across D1, D7 and D30. New cohorts are incomplete until the corresponding return day has elapsed.

Official docs:
- Retention: https://create.roblox.com/docs/production/analytics/retention
- Analytics overview: https://create.roblox.com/docs/production/analytics/get-started

**Important distinction:** Roblox's 2026 discovery work expanded Recommended For You from a seven-day view to a 28-day view and considers players returning over time, bringing friends and spending. This is not the same metric as a Creator Analytics D28 cohort retention rate. Do not rename the discovery signal "D28 retention."

Source: https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox

## 2. Official platform discovery signals to understand

Roblox describes signals including:
- Play-through after a recommendation impression.
- First-play bounce, including very short sessions.
- Play days per user, including activity in later windows.
- Intentional co-play days with friends.
- Qualified play sessions.
- Spend days and Robux spend over defined windows.

The exact model, weights and definitions can change. Treat this as directional product guidance, not a reverse-engineering specification.

**Implication:** a game should optimize for a satisfying first session and repeated intentional visits, not simply clicks, AFK time, or one-time purchase volume.

## 3. Cohort data table

| Metric | Formula | What it diagnoses | Common mistake |
|---|---|---|---|
| D1 | Users in cohort returning on day 1 / cohort users | First-session promise, onboarding and early friction | Counting any return during 24 hours as D1 |
| D7 | Cohort users returning on day 7 / cohort users | One-week goal, progression and social reason to return | Comparing incomplete cohorts |
| D30 | Cohort users returning on day 30 / cohort users | Endgame, mastery, identity, community and content depth | Assuming weekly events alone create loyalty |
| 7-day playtime/user | Total valid playtime in first 7 days / cohort size | Whether the loop sustains meaningful play | Rewarding idle/AFK time |
| Play days/user | Unique active days / cohort size | Habit and repeat intent | Confusing multiple sessions in one day with multiple return days |
| Intentional co-play | Days with deliberate friend/party play | Social value and group stickiness | Counting random same-server presence as friendship |
| First-play bounce | First sessions ending before meaningful engagement | Onboarding and technical friction | Ignoring device, source, age cohort and latency |
| Qualified session rate | Qualified sessions / first-time players | Whether first play reaches meaningful gameplay | Optimizing session length without gameplay quality |
| Purchase conversion | Unique purchasers / eligible players | Shop fit and value communication | Optimizing purchases while retention falls |
| Revenue per cohort user | Cohort revenue / cohort size | Long-run economic value | Comparing cohorts with unequal maturity |

## 4. Benchmark discipline

Roblox Creator Analytics has shown an illustrative D1 retention comparison band of approximately **12.11%–18.73% for the 50th–90th percentile** in a similar-game example. This is not a universal Roblox benchmark, not a guarantee, and not a target for every genre, audience, geography or device mix.

Use the comparable-game benchmark shown inside the experience's own Creator Analytics dashboard. Segment before comparing:
- Genre and session structure.
- Mobile, desktop, console and other device cohorts.
- Country/region and language.
- New vs returning player acquisition source.
- Solo vs friend/party entry.
- Update exposure and new-player tutorial version.
- Age cohort where Roblox provides compliant aggregate reporting.

Do not invent competitor D1/D7/D30 numbers from public CCU, visits, favorites, badge awards, average session estimates or creator views.

## 5. Instrumentation event dictionary

Implement only events that can be collected lawfully and reliably, with privacy and platform requirements respected.

| Event | Required fields | Question answered |
|---|---|---|
| ExperienceLaunched | timestamp, source/campaign if available, device class, new/returning | Who entered and from where? |
| FirstMeaningfulAction | action type, seconds since launch | How quickly does the player reach the core loop? |
| TutorialStepCompleted | step ID, elapsed seconds, skip state | Where does onboarding friction occur? |
| FirstRewardEarned | reward type, elapsed seconds | How soon does the game deliver a payoff? |
| SessionEnded | duration, exit category if reliably known | Where do sessions stop? |
| ProgressionMilestone | milestone ID, elapsed time, prior milestone | Does progress pace match player expectations? |
| PartyCreated / PartyJoined | party size, invite path, consented social context | Does social entry improve quality and return? |
| IntentionalCoPlay | party/friend signal available through approved APIs | Are friends choosing to play together? |
| ObjectiveStarted / ObjectiveCompleted | objective ID, role, result, duration | Which gameplay loops are engaging or confusing? |
| UpdateExposed | build/version, content surface, exposure time | Which cohort actually saw an update? |
| ShopViewed / PurchaseCompleted | SKU ID, purchase type, currency, result | Does shop exposure create value or friction? |
| ReturnSession | cohort age, prior progress, source | What brings a player back? |

Avoid collecting unnecessary personal data. Do not store raw chat, sensitive personal information or hidden identifiers for analytics.

## 6. Diagnostic map

| Symptom | Likely causes to investigate | First experiment |
|---|---|---|
| Low D1 | Unclear promise, slow first action, confusing controls, technical failure, poor matchmaking | Reduce time to first meaningful action; test a guided first objective |
| Good D1, weak D7 | No medium-term goal, shallow progression, repetitive sessions, no social reason | Add a clear week-one mastery or collection goal; measure cohort effect |
| Good D7, weak D30 | No endgame, stale social spaces, weak creator/community identity, content exhaustion | Test a deeper mastery/social system and update cadence |
| High playtime, weak return days | Long single sessions but little reason to return | Introduce meaningful short-session goals and persistent progress |
| High invite rate, weak friend retention | Party flow works but group gameplay does not | Test shared objectives and fair group rewards |
| Strong visits, weak qualified sessions | Thumbnail/title promise mismatch, loading friction, poor first minute | Align discovery creative with actual first-play experience |
| Good conversion, falling retention | Shop pressure, pay-to-win perception, progression blocked | Remove purchase friction from core loop; test fair non-paid path |
| Update spike, fast decay | One-time novelty without lasting progression/social utility | Extend the update into goals, collection, mastery or community challenges |

## 7. Experiment operating rules

1. State one hypothesis and one primary metric before changing the game.
2. Define the eligible cohort and exposure condition.
3. Change one major variable at a time when practical.
4. Use a control or staggered rollout when feasible.
5. Allow D7/D30 cohorts to mature before declaring a winner.
6. Segment by device and acquisition source to avoid misleading averages.
7. Watch guardrails: crashes, latency, first-play bounce, reports, fairness complaints, session quality and monetization pressure.
8. Record the result even when the experiment fails.
9. Do not use a single viral peak as proof of retention.
10. Keep research findings, approved design decisions, implementation and runtime verification as separate statuses.

## 8. Public competitor proxy model

When competitor private cohort data is unavailable, use a bundle of dated, consistently sampled public signals:

- Average CCU by hour/day, not just one live count.
- Seven-day and 28-day average CCU, if a reliable tracker provides the underlying time series.
- Peak-to-average ratio and peak decay.
- Visits over a fixed interval, with source and interval.
- Favorites per 1,000 visits, if both fields are captured at the same time.
- Badge awards over time, not lifetime badge counts alone.
- Update dates and whether each update is a content patch, event, listing edit or server build.
- Creator post count, views and engagement over a defined sample window.
- Chart presence and rank history under a consistent region/device scope.

Useful descriptive formulas:
- **CCU stability:** 28-day average CCU / 28-day peak CCU.
- **Weekly momentum:** (current 7-day average CCU / previous 7-day average CCU) - 1.
- **Post-update response:** post-update 7-day average CCU / matched pre-update 7-day average CCU - 1.
- **Peak decay:** (peak CCU - later matched average CCU) / peak CCU.

These are public activity proxies, not retention rates. A tracker may sample unevenly or miss periods when a game leaves the chart.

## 9. Ethical retention design

Build reasons to return, not pressure traps:
- Meaningful mastery and player-authored goals.
- Fair progression that respects different playstyles.
- Social play that is rewarding without punishing solo players.
- Predictable, understandable event schedules.
- Cosmetic expression and collection without pay-to-win power.
- Clear purchase value, transparent odds where applicable and no deceptive timers.
- Adjustable notifications and audio.
- Natural stopping points; never design to exploit distress, compulsion or sleep deprivation.

## 10. AFTERLIFE application hypotheses (not approved requirements)

For an asymmetric multiplayer survival-horror game, useful retention hypotheses to test later include:
- First session: reach a clear role-specific action quickly, then show a short explanation of what changed.
- D1: give players a reason to try the other role or map without forcing repetitive grinding.
- D7: provide mastery goals for both survivor and threat roles, with equivalent achievement value across different skill expressions.
- D30: use map knowledge, fair role variety, community challenge nights and social identity rather than an endless stat treadmill.
- Match end: show a concise recap of teamwork, objectives and memorable moments that encourages a rematch without humiliating losing players.
- Social return: make party re-entry and friend rendezvous reliable, while preserving solo queue quality.

These are research hypotheses only. They do not override existing owner-controlled AFTERLIFE decisions or authorize implementation.

## Sources

- Roblox Creator Hub, retention: https://create.roblox.com/docs/production/analytics/retention
- Roblox Creator Hub, analytics: https://create.roblox.com/docs/production/analytics/get-started
- Roblox 2026 discovery update: https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox
- Roblox 2026 Replay: https://about.roblox.com/newsroom/2026/12/the-2026-roblox-replay-what-players-searched-wore-and-watched-and-what-comes-next

**Bottom line:** retention is a cohort outcome. Public competitor activity can help form hypotheses, but only the experience's own analytics can tell whether its players return.