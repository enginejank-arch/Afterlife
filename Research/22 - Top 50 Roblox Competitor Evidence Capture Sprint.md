# 22 - Top 50 Roblox Competitor Evidence Capture Sprint

**Research cut-off:** 2026-12-26  
**Primary ranking basis:** Roblox Top Playing Now chart snapshot, worldwide/computer, captured by Endgame Tools at 2026-12-26 08:41 UTC.  
**Purpose:** turn the existing 50-game qualitative competitor overview (Research/19) into a source-linked, dated, repeatable evidence database centered on current shop catalogs, dated update histories, real creator samples, and public activity/retention proxies.

> **Status honesty:** This is the research operating file and verified market snapshot. It does not claim that 50 live shops, 50 update logs, or 50 creator portfolios have already been individually audited. Those are the priority collection jobs. Never fill a missing observation with a genre assumption.

## 1. Ranking snapshot and audit queue

Player counts below are one-time public chart observations, not daily active users, unique users, average CCU, retention, or a peak. The source says its daily snapshot is worldwide on computer, and that the chart is fetched from Roblox public charts/APIs. Snapshot timestamp: 2026-12-26 08:41 UTC.

| Snapshot rank | Experience | Players | Catalog audit | Update audit | Creator audit |
|---:|---|---:|---|---|---|
| 1 | Anime Pixel Legends | 1,319,911 | TODO | TODO | TODO |
| 2 | Steal An Egg | 982,259 | TODO | TODO | TODO |
| 3 | Blox Fruits | 880,294 | TODO | TODO | TODO |
| 4 | Brookhaven RP | 324,005 | TODO | TODO | TODO |
| 5 | Fisch | 289,648 | TODO | TODO | TODO |
| 6 | Adopt Me! | 286,569 | TODO | TODO | TODO |
| 7 | Chop a Tree and Grow an Egg | 238,434 | TODO | TODO | TODO |
| 8 | 99 Nights in the Forest | 234,783 | TODO | TODO | TODO |
| 9 | RIVALS | 225,538 | TODO | TODO | TODO |
| 10 | Murder Mystery 2 | 190,691 | TODO | TODO | TODO |
| 11 | Bee Swarm Simulator | 183,883 | TODO | TODO | TODO |
| 12 | Snipe For Animals | 127,933 | TODO | TODO | TODO |
| 13 | The Strongest Battlegrounds | 107,132 | TODO | TODO | TODO |
| 14 | Dandy's World | 105,049 | TODO | TODO | TODO |
| 15 | Roburbia | 102,884 | TODO | TODO | TODO |
| 16 | Fish It! | 97,305 | TODO | TODO | TODO |
| 17 | Hyper Realistic Ragdoll | 91,682 | TODO | TODO | TODO |
| 18 | Grow a Garden | 90,267 | TODO | TODO | TODO |
| 19 | Steal a Brainrot | 87,846 | TODO | TODO | TODO |
| 20 | Steal an Anime Pack | 78,410 | TODO | TODO | TODO |
| 21 | Throw An Egg Into Space | 75,699 | TODO | TODO | TODO |
| 22 | Road to Area 51 | 72,739 | TODO | TODO | TODO |
| 23 | Evade | 70,011 | TODO | TODO | TODO |
| 24 | Jujutsu Shenanigans | 69,987 | TODO | TODO | TODO |
| 25 | Sol's RNG | 69,030 | TODO | TODO | TODO |
| 26 | Anime Adventures | 68,884 | TODO | TODO | TODO |
| 27 | Native Southerner (คนใต้เนทีฟ) | 66,710 | TODO | TODO | TODO |
| 28 | Volleyball Legends | 66,540 | TODO | TODO | TODO |
| 29 | Forsaken | 63,915 | TODO | TODO | TODO |
| 30 | Pet Simulator 99 | 56,203 | TODO | TODO | TODO |
| 31 | Thrift Off! | 54,985 | TODO | TODO | TODO |
| 32 | Catalog Avatar Creator | 54,152 | TODO | TODO | TODO |
| 33 | Toilet Tower Defense | 53,223 | TODO | TODO | TODO |
| 34 | Fling Things and People | 47,586 | TODO | TODO | TODO |
| 35 | Violence District | 46,746 | TODO | TODO | TODO |
| 36 | The Last Train [Anomaly] | 42,193 | TODO | TODO | TODO |
| 37 | Dress To Impress | 40,598 | TODO | TODO | TODO |
| 38 | Voxel Wars | 37,860 | TODO | TODO | TODO |
| 39 | THE BLEAK | 36,699 | TODO | TODO | TODO |
| 40 | Build a Bakery | 36,688 | TODO | TODO | TODO |
| 41 | DON'T TRUST YOUR FRIENDS [SKINWALKER] | 35,363 | TODO | TODO | TODO |
| 42 | Driving Empire | 32,021 | TODO | TODO | TODO |
| 43 | Anime Crusaders X | 31,113 | TODO | TODO | TODO |
| 44 | Practical Basketball | 29,399 | TODO | TODO | TODO |
| 45 | Tower Defense Simulator | 28,155 | TODO | TODO | TODO |
| 46 | Siren: INVASION | 28,034 | TODO | TODO | TODO |
| 47 | Crash Down a Hill | 27,778 | TODO | TODO | TODO |
| 48 | Reverse Tower Defense | 27,742 | TODO | TODO | TODO |
| 49 | Sneaky Thief | 26,949 | TODO | TODO | TODO |
| 50 | **Not present in the captured page extract** | — | Resolve from next official chart snapshot | TODO | TODO |

**Important ranking caveat:** This is the top 49 rows exposed in the source page's captured text, not a fabricated 50th title. Refresh the official Roblox chart or the source's downloadable CSV to resolve rank 50. Keep a separate sustained-success cohort from Roblox Replay total-hours rankings and 7/28-day average-CCU rankings. Do not merge these rankings into one number.

## 2. Collection priorities

For every title, collect in this order:

1. **Current shop/catalog** (highest priority): actual in-experience shop plus Roblox public experience metadata and current Game Pass/Developer Product listings where accessible.
2. **Dated update history**: official Roblox experience update notes, creator group announcements, Roblox event pages, official Discord announcements if public, and dated social posts.
3. **Real creator samples**: individual YouTube videos/Shorts and TikTok posts that visibly feature the exact experience. Record creator, canonical URL, post date, observed views/likes/comments, format, hook, and what the game footage demonstrates.
4. **Activity/retention proxies**: aligned CCU observations, 1/7/14/28-day averages if available, historical peaks, visits, favorites, like ratio, recent update date, and creator sample engagement.

Do not spend the first pass writing another generic game description. Collect the raw evidence first, then synthesize.

## 3. Required per-game record schema

Create one record per experience using stable Roblox **universe ID** as the primary key (place ID is not interchangeable). Store:

### Identity and ranking
- Experience title as observed, creator/group, universe ID, place ID if known, Roblox URL.
- Snapshot date/time UTC, chart name, rank, players, platform/region scope, source URL.
- Secondary ranks: Roblox Top Revisited, Top Earning, Top Trending, and third-party 7/28-day average CCU if available.

### Shop catalog (capture the whole visible catalog)
For each offer/item:
- Observation timestamp UTC; item name; category; description; displayed Robux price; currency price; sale/limited status; bundle contents; duration/expiry; eligibility; purchase flow.
- Purchase type: Game Pass, Developer Product, subscription, in-game currency, avatar marketplace item, private server, or unknown.
- Product/pass ID and canonical purchase URL if public.
- Whether it is repeatable, consumable, permanent, tradable, randomized, or time-limited.
- Screenshot or screen recording reference and source URL.
- Separate **observed fact** from inferred purpose. Do not infer Developer Product/Game Pass classification from UI appearance alone.

### Dated update history
For each change:
- Exact publication date/time and timezone where available.
- Update title/version and original announcement URL.
- Change type: gameplay, map, mode, balance, progression, economy, shop, event, social feature, bug fix, platform/technical.
- New/removed/changed catalog offers and prices.
- Event start/end dates.
- Whether the change is confirmed in the live game or only announced.
- Capture the update's subsequent public activity window (before/after) without claiming causality.

### Real creator samples
For each title aim for:
- 3–5 recent samples (ideally last 30 days), plus 2 evergreen/high-performing samples.
- At least two different creators where possible; avoid treating one creator's output as the whole creator ecosystem.
- Platform, creator/channel, exact post/video URL, publication date, views, likes, comments, duration, format, and capture timestamp.
- Content format: update showcase, tutorial, challenge, reaction, roleplay/story, funny moment, speedrun, trade/opening, competitive highlight, review, livestream.
- First 3-second hook, promise/payoff, social conflict, visible gameplay mechanic, CTA, and why the clip is repeatable.
- Mark unavailable metrics as N/A, not zero. Distinguish organic creator content from sponsored/paid campaign content when disclosed.

### Public activity and retention proxies
- Live CCU snapshots with UTC timestamp and source.
- 1/7/14/28-day average CCU and change versus previous period, when available.
- 7/28-day peak and historical peak with source and definition.
- Visits, favorites, upvotes/downvotes, like ratio, last update date.
- Estimated session length/revenue only if sourced; label third-party estimates explicitly.
- Roblox public chart presence: Top Playing Now, Top Revisited, Top Earning, Top Trending, Up-and-Coming.
- Post-update activity delta at 24h/72h/7d where snapshots exist.
- Activity volatility, baseline, peak-to-baseline ratio and decay time.
- Creator output volume and median/upper-quartile views per sample, only after sufficient sample size.
- Never call these D1/D7/D30 retention. Actual retention, payer conversion, ARPPU and LTV are private unless the developer discloses them.

## 4. Highest-value source stack

### Roblox first-party
- Roblox charts: https://www.roblox.com/charts/top-playing-now
- Roblox Creator Hub analytics/retention docs: https://create.roblox.com/docs/production/analytics/retention
- Roblox discovery docs: https://create.roblox.com/docs/production/promotion/discovery
- Roblox experience pages and official creator/group social channels.
- Roblox Replay 2026: https://about.roblox.com/newsroom/2026/12/the-2026-roblox-replay-what-players-searched-wore-and-watched-and-what-comes-next

### Public activity / catalogs / updates
- RoStats API docs: https://rostats.io/api-docs
  - Documented endpoints include /v1/games, /v1/games/{universeId}, /v1/games/{universeId}/history, /v1/trending, /v1/new, /v1/compare and creator endpoints.
  - Game detail endpoint documents players, 1/7/14/28-day averages, peaks, visits, favorites, votes, creator, store (passes/products), updates, rankings, estimated session length and estimated revenue.
  - History endpoint supports 1d, 7d, 14d, 28d, 56d, 90d and all-time ranges, with player history and update times.
  - API requires a RoStats Pro API key; 60 requests/minute and 5,000/day according to its docs. Do not put keys in client code, notes shared publicly, or Git commits. RoStats says sampling frequency varies from 5 minutes to 12 hours and revenue/session are estimates, not Roblox figures.
- Rolimon's game table: https://www.rolimons.com/gametable
- Endgame Tools Roblox chart archive: https://endgametools.com/en/roblox/charts
  - Captures a daily Roblox Top Playing Now snapshot since 2026-09-30; source states worldwide/computer snapshot and links CSV history.
- MetaClip tracked-game leaderboard: https://metaclip.app/guides/most-popular-roblox-games
- Rokoala player count and weekly comparison: https://rokoala.com/roblox-player-count/

### Creator discovery
- YouTube search by exact experience title and variants; YouTube channel/video pages are canonical evidence.
- TikTok search by exact title, hashtags, creator names and update names; capture direct post URL.
- Roblox creator/group accounts and public announcements.
- Streamforge creator discovery: https://streamforge.com/
- MetaClip Roblox creator/clip discovery: https://metaclip.app/
- Do not cite a creator marketplace directory as proof that a specific video exists. Each sample needs its own post URL.

## 5. API-first collection plan

If an authorized RoStats key is available, use the API to reduce manual work:
1. Resolve each exact game to a Roblox universe ID with /v1/search?q=...
2. Query /v1/games/{universeId} for current stats, creator, store, update history and ranking metadata.
3. Query /v1/games/{universeId}/history?range=28d and then 90d/all where useful.
4. Save raw JSON snapshots with retrieval timestamp, endpoint and schema version. Preserve original responses; normalize into separate tables afterward.
5. Use /v1/compare for up to five titles on aligned time axes.
6. Query /v1/trending and /v1/new to detect challengers outside the fixed top-50 cohort.
7. Respect rate limits, cache responses, and never represent estimated fields as official Roblox analytics.

Without an API key, use public Roblox pages, chart archives and manual in-experience capture. Do not claim API collection succeeded unless the response was actually retrieved.

## 6. Cross-game analysis to run after evidence collection

- Shop architecture: number of offers, price bands, cosmetic vs power/convenience mix, repeatable vs permanent, bundles, seasonal scarcity, catalog refresh interval.
- Monetization-to-fairness: identify whether purchases alter competitive power, create pay-to-win pressure, or are cosmetic/identity-led.
- Update operations: median days between updates, update types, event duration, content-to-bugfix ratio, shop refresh timing.
- Activity response: compare pre-update baseline to 24h/72h/7d/28d after update. Use matched weekdays and note confounders (holidays, school breaks, platform events, creator campaigns).
- Creator distribution: samples per game, creators per game, content-format mix, median views, top-decile outliers, post-to-update lag, recurring creator series.
- Retention proxy relationships: compare 7/28-day average CCU stability, return-to-peak ratio, volatility, visits/favorites growth and post-update decay.
- Genre controls: compare like with like. Do not compare a roleplay social sandbox's session pattern directly to a short-round shooter without segmenting.
- Survivorship bias: preserve games that fall out of the top 50 and track entrants/exits weekly.
- Causality: correlation between a shop/update/creator post and CCU movement is not proof that it caused the movement.

## 7. Suggested normalized files / tables

- experiences.csv — one row per universe ID.
- ranking_snapshots.csv — one row per game per chart snapshot.
- shop_observations.csv — one row per SKU per observation date.
- update_events.csv — one row per dated update/event/change.
- creator_samples.csv — one row per individual video/post.
- activity_snapshots.csv — one row per game per time interval/source.
- evidence_sources.csv — URL, publisher, capture time, source type, confidence, notes.
- game_insights.md — synthesis only after the raw evidence is collected.

All CSVs should preserve raw values and a normalized value where parsing is necessary. Prices should remain numeric plus currency; never silently convert Robux to USD. Use ISO 8601 UTC timestamps.

## 8. Work queue and completion gates

### Pass A — top 10 deep audits
Anime Pixel Legends; Steal An Egg; Blox Fruits; Brookhaven RP; Fisch; Adopt Me!; Chop a Tree and Grow an Egg; 99 Nights in the Forest; RIVALS; Murder Mystery 2.

For each: complete current catalog with all visible SKUs, dated update timeline (target 12 months, minimum latest 5 dated changes if available), 5 real creator samples, and 28/90-day activity history if available.

### Pass B — ranks 11–25
Bee Swarm Simulator; Snipe For Animals; The Strongest Battlegrounds; Dandy's World; Roburbia; Fish It!; Hyper Realistic Ragdoll; Grow a Garden; Steal a Brainrot; Steal an Anime Pack; Throw An Egg Into Space; Road to Area 51; Evade; Jujutsu Shenanigans; Sol's RNG.

### Pass C — ranks 26–50
Anime Adventures; Native Southerner; Volleyball Legends; Forsaken; Pet Simulator 99; Thrift Off!; Catalog Avatar Creator; Toilet Tower Defense; Fling Things and People; Violence District; The Last Train [Anomaly]; Dress To Impress; Voxel Wars; THE BLEAK; Build a Bakery; DON'T TRUST YOUR FRIENDS [SKINWALKER]; Driving Empire; Anime Crusaders X; Practical Basketball; Tower Defense Simulator; Siren: INVASION; Crash Down a Hill; Reverse Tower Defense; Sneaky Thief; resolve rank 50 from the next snapshot/CSV.

### Completion definition
A title is **fully audited** only when:
- Its universe ID and official experience URL are confirmed.
- Current shop has been inspected and every visible offer is recorded or explicitly marked inaccessible.
- Update history has dated source links and verified change descriptions.
- Creator samples have direct post URLs and capture dates.
- Activity data includes dated observations and definitions.
- All gaps are marked; confidence is assigned; at least one synthesis paragraph cites the collected evidence.

A title is **not complete** because a generic profile exists or because a search result snippet mentions the game.

## 9. Initial evidence and dated market observations (2026-12-26)

### Official-chart-derived snapshot
Endgame Tools' Dec 26, 2026 08:41 UTC chart extract lists 49 visible ranked experiences, with Anime Pixel Legends at 1,319,911 players, Steal An Egg at 982,259 and Blox Fruits at 880,294. It lists Brookhaven RP at 324,005 and Fisch at 289,648. This differs from other same-day trackers because timestamps, platform scope and sampling differ; retain source and timestamp instead of averaging counts.

### Independent corroboration / disagreement
- Rolimon's game table on Dec 26 shows Anime Pixel Legends, Blox Fruits, Steal An Egg, Brookhaven and Fisch among the leaders, but its page states game details refresh approximately every ten minutes and its peak is its highest recorded point, not necessarily the true all-time peak.
- MetaClip's Dec 26 11:25 UTC tracked-game snapshot lists Anime Pixel Legends 1,349,556; Steal An Egg 938,226; Blox Fruits 919,429; Brookhaven RP 378,744; Adopt Me! 305,306. It explicitly says the universe is 520+ games it tracks, not every Roblox experience.
- Rokoala's Dec 26 snapshot reports 7,844,036 combined players across its top 50 sample and compares 47 games with usable week-earlier history. It records Blox Fruits +209.8% (381,956 to 1,183,161), Anime Pixel Legends +52.6% (862,926 to 1,317,118), and Murder Mystery 2 -58.9% (470,042 to 193,361) between its Dec 19 and Dec 26 observations. These are concurrent-player samples, not retention cohorts.
- Roblox Replay 2026 / secondary coverage identifies Brookhaven RP as the year's leader by total hours played, while live CCU rankings differ. This confirms that total playtime and live CCU answer different questions.

### Interpretation
The large week-over-week Blox Fruits and Anime Pixel Legends increases, alongside a sharp Murder Mystery 2 decrease in one tracker, make those titles useful case studies for event/seasonality, update timing and baseline volatility. Do not attribute the movement to an update until dated update and creator evidence is aligned to the time series.

## 10. Source register

1. Roblox Top Playing Now: https://www.roblox.com/charts/top-playing-now
2. Endgame Tools dated Roblox chart: https://endgametools.com/en/roblox/charts (snapshot 2026-12-26 08:41 UTC; 49 visible rows in captured extract).
3. RoStats API documentation: https://rostats.io/api-docs (catalog/update/history endpoints and limitations).
4. Rolimon's game table: https://www.rolimons.com/gametable
5. MetaClip live tracked-game leaderboard: https://metaclip.app/guides/most-popular-roblox-games (Dec 26 2026 11:25 UTC snapshot).
6. Rokoala player counts and weekly comparison: https://rokoala.com/roblox-player-count/ (Dec 26 2026 snapshot).
7. Roblox Replay 2026: https://about.roblox.com/newsroom/2026/12/the-2026-roblox-replay-what-players-searched-wore-and-watched-and-what-comes-next
8. Roblox retention analytics: https://create.roblox.com/docs/production/analytics/retention
9. Roblox discovery documentation: https://create.roblox.com/docs/production/promotion/discovery

---
**Next operator action:** start Pass A with the exact universe IDs, full shop inventory, last-12-month update timelines and five direct creator samples per game. Persist raw captures first, then summarize. Never fabricate missing data.
