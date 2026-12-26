# 27 - Top 50 Roblox Experiences: Competitive Evidence and Audit Dossier

**Research date:** 2026-12-26. Use with [[19 - Top 50 Roblox Experiences Competitive Intelligence]] and [[22 - Top 50 Roblox Competitor Evidence Capture Sprint]].

## What this adds
A source-backed interpretation of the current market cohort, 2026 playtime leaders, December average-player data and a strict evidence capture plan. This does not claim all 50 shops, changelogs and creator samples have already been individually inspected.

## Two parallel leaderboards
1. Live Top Playing Now: fixed timestamp, preserving platform/region scope.
2. Sustained leaders: monthly average CCU, 7/28-day averages, total playtime rankings and repeat chart appearances.
A title can lead annual total hours without leading current CCU. Roblox Replay 2026 names Brookhaven RP #1 by total hours, with Steal An Egg, 99 Nights in the Forest, Blox Fruits and Adopt Me! in its top five. It says Adopt Me! and Murder Mystery 2 continue bringing players back year after year. Source: https://about.roblox.com/newsroom/2026/12/the-2026-roblox-replay-what-players-searched-wore-and-watched-and-what-comes-next

RoStats December 2026 chart (partial month, data through Dec 25) ranks by average players: Anime Pixel Legends #1 at 686,648; Steal An Egg #2 at 681,099; Adopt Me! #3 at 487,300; Brookhaven #4 at 378,711; Blox Fruits #5 at 369,494; Murder Mystery 2 #6 at 210,919; 99 Nights #7 at 182,602; Snipe For Animals #8 at 176,182; RIVALS #9 at 159,842; Fisch #10 at 137,073. Third-party tracking, not official Roblox analytics. Source: https://rostats.io/charts/2026-12

## First 10 deep audits
| Priority | Title | Why first | Questions |
|---:|---|---|---|
| 1 | Anime Pixel Legends | December monthly average leader | Which dated event/update drove scale? Full shop and creator ecosystem? |
| 2 | Steal An Egg | Major breakout and record-scale peak | Collection/raid loop, scarcity, live events, repeatable products, creator clips |
| 3 | Blox Fruits | Durable progression/RPG giant | Progression economy, repeatable products, trading, cadence |
| 4 | Brookhaven RP | Annual playtime leader | Social sandbox monetization, identity, private servers, roleplay creators |
| 5 | Adopt Me! | Long-lived collection/social economy | Eggs/pets, trading, seasonal content, return rituals, shop refresh |
| 6 | 99 Nights in the Forest | Co-op survival leader | Class/boost offers, team dependency, difficulty and update response |
| 7 | RIVALS | Competitive shooter leader | Cosmetic catalog, ranked/social loops, balance and creator highlights |
| 8 | Murder Mystery 2 | Long-lived social round game | Trading economy, seasonal catalog, round replay and rarity |
| 9 | Fisch | Fishing collection progression | Rod/boost catalog, rare catches, event cadence and creator guides |
| 10 | Bee Swarm Simulator | Durable long-tail simulator | Deep progression, quest cadence, collection and guides |

The remaining cohort and weekly entrants/exits are queued in Research/22 Pass B and Pass C. Preserve historical entrants.

## Required per-title collection
- Confirm universe ID and canonical Roblox experience URL.
- Current shop: all visible Game Passes and Developer Products, prices, descriptions, repeatability, category, product ID and screenshot.
- Latest 12 months of dated updates, ideally all available changes, with original announcement URL and category.
- 3–5 recent creator posts (prefer last 30 days) plus 2 evergreen examples; direct URLs, creator, dates, views/likes/comments, format and capture time.
- Public activity: live CCU snapshots, 1/7/14/28-day average CCU, peaks, visits, favorites, votes and update timestamps.
- Observable retention proxies, confidence and missing-data notes.

## Store taxonomy
Separate permanent entitlements (Game Passes), repeatable consumables (Developer Products), currency bundles, cosmetics/identity, convenience/time-savers, competitive power, randomized products, private servers/subscriptions, platform avatar Marketplace items, and limited/seasonal offers. Record price and currency exactly. Roblox Shop documentation says passes and eligible listed Developer Products can surface in the platform Shop; unlisted Developer Products may still be purchasable through a game's own purchase flow. Public storefront data may therefore not equal the full in-game catalog. Source: https://create.roblox.com/docs/production/monetization/shop

## Update and creator taxonomy
Update types: new content, event, balance, economy, progression, map/mode, social, shop, technical, bug fix, creator collaboration. Creator formats: first-look, update showcase, guide, challenge, roleplay series, reaction, funny clip, trade/opening, competitive highlight, livestream, lore/theory. Each creator sample needs a direct post URL and observation timestamp. Mark sponsored content where disclosed.

## Public activity and proxy caveats
RoStats documents current players, average CCU 1/7/14/28 days, peaks, visits, favorites, votes, creator, store passes/products, updates, rankings, estimated session length/revenue and player history. Its history endpoint includes player time series with update times. API key/plan requirements apply; preserve raw responses and label estimates. Source: https://rostats.io/api-docs

Use matched before/after windows (24h, 72h, 7d, 28d) and same weekdays where possible. Record creator campaign dates, platform events, holidays and school breaks as confounders. Correlation is not causation. Public CCU is not D1/D7/D30 retention.

## Normalized tables
- experiences: universe_id, title, creator, canonical_url, genre, created_at
- ranking_snapshots: universe_id, chart, rank, players, snapshot_at, scope, source_url
- shop_observations: universe_id, item_id, item_name, purchase_type, price, currency, observed_at, repeatable, category, screenshot_url, source_url
- update_events: universe_id, update_at, title, category, summary, source_url, live_verified
- creator_samples: universe_id, platform, creator, post_url, published_at, views, likes, comments, format, hook, sponsored, captured_at
- activity_snapshots: universe_id, observed_at, current_players, avg_ccu_7d, avg_ccu_28d, peak, visits, favorites, votes, source_url
- evidence_sources: source_id, url, publisher, capture_at, evidence_type, confidence, caveat

## Evidence grades
A = first-party or directly observed in-game evidence with date/source. B = reputable third-party data with documented metric/method. C = partial evidence or secondary summary. D = inference/hypothesis. Do not turn C/D assumptions into facts. A title is not audited until the current catalog, dated update history, direct creator URLs and dated activity observations exist.

## Sources
- Roblox Replay 2026: https://about.roblox.com/newsroom/2026/12/the-2026-roblox-replay-what-players-searched-wore-and-watched-and-what-comes-next
- RoStats December 2026 chart: https://rostats.io/charts/2026-12
- RoStats API docs: https://rostats.io/api-docs
- Roblox Shop: https://create.roblox.com/docs/production/monetization/shop
- Roblox Discovery: https://create.roblox.com/docs/discovery
- Roblox Retention: https://create.roblox.com/docs/production/analytics/retention
- Roblox 2025 10-K: https://www.sec.gov/Archives/edgar/data/1315098/000131509826000024/rblx-20251231.htm
- TikTok Gaming Trend Report: https://newsroom.tiktok.com/whats-next-gaming-2023?lang=en
- YouTube Gaming 2025 report: https://investors.gamesquare.com/news/news-details/2026/GameSquares-Stream-Hatchet-Publishes-2025-YouTube-Gaming-Trends-Report/default.aspx
