# 41 - Roblox Retention Signals and 2026 Evidence Update

**Cut-off:** 2026-12-26  
**Purpose:** append current first-party discovery/retention guidance and dated public competitor observations to Research/26. This file does not claim to reveal private cohort data.

## 1. What Roblox publicly says it optimizes

Roblox's June 15, 2026 discovery update says Recommended For You moved from a 7-day view to a 28-day view to directly measure long-term retention. Roblox identifies return visits over time, bringing friends and spending as meaningful quality signals.

The Creator Hub Discovery documentation lists key ranking signals including:
- Play-through rate after a recommendation impression.
- First-play bounce, including very short sessions under 60 seconds and 61–180 seconds.
- Play days per user.
- Intentional co-play and social interaction signals.
- Qualified play sessions and monetization signals.

The exact formula and weights are not public and can change. This is platform guidance, not a guarantee that a given mechanic will improve ranking.

Sources:
- [Roblox: Optimizing Discovery, June 15 2026](https://about.roblox.com/en-au/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox)
- [Roblox Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- [Roblox Creator Hub: Analytics dashboard](https://create.roblox.com/docs/production/analytics/analytics-dashboard)
- [Roblox Creator Hub: Retention](https://create.roblox.com/docs/production/analytics/retention)

## 2. Retention data availability matrix

| Data | Public for competitors? | Use |
|---|---|---|
| D1 / D7 / D30 cohort return | No, unless creator discloses | Actual retention; do not estimate from CCU |
| Play days per user | No | Actual habit/return frequency |
| First-play bounce | No | Diagnose first-session mismatch |
| Play-through rate | No, game owner analytics only | Thumbnail/title promise and first conversion |
| Intentional co-play | No, game owner analytics only | Friend-based retention |
| Current CCU | Yes, public charts/providers | Point-in-time activity |
| 1/7/14/28-day average CCU | Third-party API/provider | Public activity baseline |
| Visits | Yes, Roblox listing/provider | Cumulative traffic, not unique users |
| Favorites, votes, rating | Yes, provider/listing | Public sentiment/intent proxy |
| Estimated average playtime | Some third-party providers | Vendor estimate; method may vary |
| Update timestamps | Yes, when public | Live-ops recency, not quality |
| Creator views/likes/comments | Public post metrics | Distribution proxy, not game conversion |

Roblox Creator Analytics eligibility and dashboards are described in the official analytics documentation. For a creator's own game, use the dashboard's actual cohort metrics and comparable-game benchmark. A Roblox documentation example shows a D1 similar-game percentile range of 12.11%–18.73%; this is an illustrative example, not a universal target or a measured top-50 average.

## 3. Public activity observations from audit batch 8

These are separate crawls and must not be ranked as if sampled simultaneously. They are useful only as dated proxy records and as examples of fields to preserve.

| Title | Public active players in crawl | Visits | Rating | Estimated avg playtime | Update observation |
|---|---:|---:|---:|---:|---|
| DON'T TRUST YOUR FRIENDS | 26K–52K across separate crawls | 30.3M–32.9M | Not captured | Not captured | Dec 22–24 listing timestamps |
| Driving Empire | 44,941 | 3.5B+ | Not captured | Not captured | Winterfest listing dated Dec 18 |
| Anime Crusaders X | 30,929 | 218.4M+ | Not captured | Not captured | Dec 24 |
| Practical Basketball | 55K–64K | 222.9M+ | 92.291% third-party crawl | 21.85 min, estimated | Dec 20 |
| Tower Defense Simulator | 11,964 in one crawl; chart snapshot 28,155 | 5.1B+ | Not captured | Not captured | Dec 21; v2.25 event shown |
| Siren: INVASION | 29,781 | 27.27M | 83.864% third-party crawl | 16.39 min, estimated | Updated 19 hours before provider crawl |
| Crash Down a Hill | 35,859 | 22.65M | 77.512% third-party crawl | 13.28 min, estimated | Updated 10 hours before provider crawl |
| Reverse Tower Defense | 28,073 | 31.8M+ | 92.560% third-party crawl | 17.78 min, estimated | Updated 7 hours before provider crawl |
| Sneaky Thief | 35,774 | 18.6M+ | 95.971% third-party crawl | 19.54 min, estimated | Dec 22 listing / 4 days before provider crawl |

Sources and raw title identity:
- [DON'T TRUST YOUR FRIENDS](https://www.rolimons.com/game/123104944483519)
- [Driving Empire](https://www.roblox.com/games/3351674303/Driving-Empire)
- [Anime Crusaders X](https://www.roblox.com/games/107573139811370/Anime-Crusaders-X)
- [Practical Basketball](https://www.rolimons.com/game/80681221431821)
- [Tower Defense Simulator](https://www.roblox.com/games/3260590327/Tower-Defense-Simulator)
- [Siren: INVASION](https://www.rolimons.com/game/100439867534934)
- [Crash Down a Hill](https://www.rolimons.com/game/117141287453995)
- [Reverse Tower Defense](https://www.rolimons.com/game/97517793711454)
- [Sneaky Thief](https://www.rolimons.com/game/109520242064017)

**Caution:** crawled player counts may differ from the Dec 26 chart snapshot due to different timestamps and sampling. Third-party average-playtime values are not official Roblox analytics and are not equivalent to D1/D7/D30 retention.

## 4. Observable retention proxy model

For every title, capture the following at the same UTC times and retain raw source URLs:

1. Current players (snapshot).
2. 1-day, 7-day, 14-day and 28-day average CCU if available.
3. 7-day and 28-day peaks.
4. Visits, favorites, upvotes/downvotes and rating.
5. Update event date and type.
6. Creator samples published within 30 days and evergreen samples.
7. Post-update CCU change versus matched pre-update baseline.
8. Peak-to-baseline decay time.
9. Repeated creator coverage and median engagement by format.
10. Confidence and missing-data flag.

Derived metrics:
- **CCU stability:** 28-day average CCU / 28-day peak CCU.
- **Weekly momentum:** (current 7-day average / previous 7-day average) − 1.
- **Post-update response:** (post-update 7-day average / matched pre-update 7-day average) − 1.
- **Peak decay:** elapsed time for CCU to return to a pre-defined baseline band.
- **Favorite intensity:** favorites / visits only when definitions and capture dates align.

These are public activity proxies, not individual-player retention.

## 5. What to measure in our own Roblox experience

Minimum event taxonomy:
- first_join, tutorial_started, tutorial_completed
- first_core_action, first_reward, first_goal_completed
- session_end, return_session
- progression_start, progression_complete, unlock_claimed
- party_created, invite_sent, invite_accepted, friend_joined
- intentional_co_play_started, match_started, match_completed, rematch
- event_joined, event_milestone, event_reward_claimed
- shop_opened, item_previewed, purchase_prompt, purchase_completed
- crash, disconnect, server_hop, performance_warning

Required dimensions: UTC timestamp, game version, platform/device class, new/returning cohort, party size, acquisition source, experiment variant. Avoid collecting unnecessary personal information.

## 6. Retention hypotheses to test, not assume

| Hypothesis | Mechanism | Primary metric | Guardrail |
|---|---|---|---|
| First meaningful action in 30 seconds improves activation | Less early confusion | First-play bounce / tutorial completion | Comprehension and error rate |
| Friend invitation during a natural success moment improves co-play | Social proof and shared reward | Intentional co-play days | Invite spam/report rate |
| A 3–7 day mastery arc improves D7 | Clear medium-term target | Mature D7 | Session quality and fairness |
| Collection goals improve return behavior | Visible incomplete set | Play days/user | Grind and monetization pressure |
| Creator-ready replay moments improve acquisition quality | Shareable outcome | Qualified play-through by source | Bounce after creator traffic |
| Event cadence can re-activate lapsed players | Timely reason to return | Reactivation cohort | Content fatigue and churn after event |

## 7. Next collection sprint

- Refresh top-50 rank snapshot and preserve rank 50.
- Obtain 28-day public activity history for each universe ID.
- Capture full in-game shop and platform-visible pass/product inventories.
- Build a 6–12 month dated update ledger.
- Collect 3–5 exact-title creator posts per platform, with publication date and engagement captured.
- Compare title-level trends only within aligned time windows and genre cohorts.
- Leave missing values null; never impute private retention from public activity.
