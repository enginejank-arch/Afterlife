# 26 - Roblox Player Retention: Data, Benchmarks, Public Proxies and Operating System

**Cut-off:** 2026-12-26. Actual retention is measured on player cohorts inside Roblox Creator Analytics. Public competitor CCU, visits, likes, favorites, session estimates and update history are not D1/D7/D30 retention.

## Definitions
Roblox defines retention as the percentage of users who return after their first visit: D1 is return the next day, D7 is return after seven days, and D30 is return after thirty days. Daily and weekly cohorts are available; recent D7/D30 cohorts are incomplete until the relevant days elapse. Source: https://create.roblox.com/docs/production/analytics/retention

## Roblox discovery signals
Roblox documents play-through rate after recommendation impression; first-play bounce (including short sessions under 60 seconds and 61–180 seconds); play days per user; intentional co-play days; qualified play sessions; spend days and Robux spend across D1, D2–D7 and D8–D28. Signals and weights can change. Source: https://create.roblox.com/docs/discovery

## Measurement table
| Metric | Definition/use | Common trap |
|---|---|---|
| D1/D7/D30 | Cohort return rate on day 1/7/30 | Calling any return within a window the same metric |
| Play-through | Plays after recommendation impression | Treating impressions as qualified users |
| First-play bounce | Very short first sessions | Ignoring device, network and acquisition source |
| Play days/user | Unique active days | Confusing with session count |
| Intentional co-play | Deliberate play with friends | Counting accidental server overlap |
| 7D playtime/user | Cumulative time in first seven days | Rewarding AFK time |
| Cohort conversion/revenue | Down-funnel outcomes | Optimizing spend while retention deteriorates |

## Benchmarks
Roblox dashboard examples include a D1 50th–90th percentile band of 12.11%–18.73%. This is an illustrative similar-game example, not a universal Roblox target. Use the actual comparable-game benchmark shown in Creator Analytics.

## Public competitor proxies (never label as actual retention)
- Average CCU 1/7/14/28 days and period-over-period change.
- Historical player time series, volatility and peak-to-baseline decay.
- Visits, favorites, vote volume and like ratio.
- Current players divided by 28-day average; 28-day average divided by 28-day peak.
- Public chart presence: Top Playing Now, Top Revisited, Top Earning, Trending.
- Last update date, update frequency, and post-update 24h/72h/7d/28d activity relative to matched baseline.
- Creator sample volume, repeat creator participation and median views (report sample size and window).
- Session-length estimates only when vendor methodology is documented and clearly labeled as estimates.

RoStats documents public endpoints for game stats, store passes/products, updates, 1/7/14/28-day average CCU, peaks, visits, favorites and player history. Session/revenue fields are estimates and sampling frequency varies. https://rostats.io/api-docs

## Proxy formulas
- CCU stability = 28-day average CCU / 28-day peak CCU.
- Current-to-baseline = current CCU / 28-day average CCU.
- Weekly momentum = (current 7-day average / previous 7-day average) - 1.
- Update response = (post-update average CCU / matched pre-update baseline) - 1.
- Peak decay = time from observed peak until activity returns to a defined baseline band.
- Favorite intensity = favorites / visits only if definitions and dates align.
These are descriptive proxies, not individual-user retention or causal measures. Stratify by genre and account for holidays, platform events, creator campaigns and sampling frequency.

## Failure diagnosis
| Pattern | Hypothesis to test | Intervention |
|---|---|---|
| High play-through, high first-minute bounce | Promise mismatch or slow start | Core action in first 30 seconds |
| Good D1, weak D7 | No medium-term goal | Clear 3–7 day progression arc |
| Good D7, weak D30 | Endgame/content exhaustion | Mastery, modes, social goals, seasonal content |
| Strong solo, weak co-play | Weak social affordance | Parties and shared objectives |
| Long sessions, few play days | One-off sessions, weak return value | Non-punitive daily/weekly goals |
| Spend rises, retention falls | Monetization pressure/pay-to-win | Fairness and transparent value |
| Update spike decays rapidly | Novelty without durable loop | Repeatable loop and social content |
| Creator spike, weak conversion | Clip/gameplay promise mismatch | Make first playable minute match the clip |

## Own-game event instrumentation
Track stable events: experience_joined; tutorial_step_started/completed; first_core_action; first_reward; first_session_completed; goal_started/completed; progression_level_changed; item_unlocked; party_created; friend_invited; party_joined; intentional_co_play_started; match_queued/started/completed; rematch_selected; shop_opened; item_previewed; purchase_prompted/completed; event_joined; event_milestone_completed; season_reward_claimed; session_end_reason; disconnect and performance signals where available.

Attach timestamp, game version, platform/device, new/returning status, party size, acquisition source and experiment cohort. Minimize personal data and follow Roblox privacy and child-safety requirements.

## Experiment discipline
- Change one major variable per experiment.
- Predefine primary metric and guardrails (crashes, fairness, reports, session quality).
- Use mature cohorts; never label incomplete D7/D30 data complete.
- Segment by device, acquisition source, party size and new/returning status.
- Report sample size, uncertainty and test duration.
- More session time is not automatically better if caused by AFK, confusion or friction.

## Dashboard
Daily: new users, play-through, first-play bounce, tutorial completion, first core action, mature D1, crashes/server health.
Weekly: D7, play days/user, co-play days, 7D playtime/user, progression distribution, creator traffic.
Monthly: D30, cohort revenue, conversion, seasonal return, long-term churn and sentiment.

## Sources
- https://create.roblox.com/docs/production/analytics/retention
- https://create.roblox.com/docs/discovery
- https://rostats.io/api-docs
- https://about.roblox.com/newsroom/2026/12/the-2026-roblox-replay-what-players-searched-wore-and-watched-and-what-comes-next
- https://www.sec.gov/Archives/edgar/data/1315098/000131509826000024/rblx-20251231.htm


## 2026 discovery and retention update
Roblox's June 15, 2026 discovery update states that Recommended For You expanded from a 7-day to a 28-day view to directly measure long-term retention. Current public Creator Hub guidance identifies the following recommendation signals, in priority order:
1. Play-through rate after a recommendation impression.
2. First-play bounce, including exits under 60 seconds and 61–180 seconds.
3. Play days per user, separately observed across days 1, 2–7 and 8–28.
4. Playtime per user (the ranking signal caps counted playtime at 60 minutes per user, per game, per day).
5. Intentional co-play days, qualified play sessions, spend days and Robux spent per user.

These are owner-side analytics signals for organic Recommended For You cohorts. Competitor dashboards are not public. Never reverse-engineer D1/D7/D28 from CCU, visits, likes or average playtime estimates.

**2026 sources**
- Roblox, [Optimizing Discovery: How Great Games Reach Millions of Players](https://about.roblox.com/en-nz/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox), 2026-06-15.
- Roblox Creator Hub, [Discovery](https://create.roblox.com/docs/discovery), accessed 2026-12-26.
- Roblox Creator Hub, [Retention](https://create.roblox.com/docs/production/analytics/retention).

## Retention measurement expansion — 2026-12-26

See [[46 - Roblox Retention Measurement and Cohort Experiment Playbook 2026]] for the full cohort, instrumentation, experiment and diagnostic framework.

**Critical 2026 distinction:** Roblox expanded Recommended For You from a seven-day view to a 28-day view and says returning over time, bringing friends and spending are meaningful discovery signals. This does not make the platform signal identical to Creator Analytics D28 cohort retention. Source: https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox

The updated playbook adds:
- a consistent D1/D7/D30 cohort formula table;
- a first-play-to-return event dictionary;
- segmentation by device, acquisition source, party entry and update exposure;
- diagnosis for low D1, D7 and D30;
- experiment guardrails and ethical retention rules;
- public competitor proxy formulas with explicit non-equivalence to retention.

**Benchmark warning:** the Creator Analytics D1 12.11%–18.73% band is an illustrative similar-game example, not a universal Roblox target. Use the comparable-game benchmark visible in the experience's own dashboard. Competitor private cohorts remain unavailable unless disclosed.
