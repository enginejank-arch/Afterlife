# 21 - Cross-Platform Retention Intelligence and Cohort Operating Manual

**Cut-off:** 2026-12-26. Use native platform metrics; do not invent cross-platform equivalents.

## 1. Metric separation
| Platform | Discovery | Retention/quality | Conversion |
|---|---|---|---|
| Roblox | Impressions, qualified visits, source | D1/D7/D30, play days, playtime/user, qualified sessions | 7D/30D revenue per user, payer conversion |
| YouTube | Impressions, browse/search/Shorts reach | Returning viewers, average view duration, average % viewed, intro retention | Subscribers, returning viewers, attributed game visits |
| TikTok | For You/search reach, views | Average watch time, completion, rewatches, repeat viewers where available | Profile visits, follows, link clicks, attributed game visits |

Views are not unique people. Likes are not retention. Visits are not retained players. Revenue is not proof of player value if fairness or retention declines.

## 2. Roblox cohort definitions
Roblox anchors new-user cohorts on first-play date:
- D1: return next day.
- D7: return after one week.
- D30: return after one month.
- Daily cohorts support close analysis of early days; weekly cohorts support longer observation.
- Down-funnel measures include cumulative 7-day playtime/user, 7-day player conversion, 7-day revenue/user and 30-day revenue/user.
Recent cohorts cannot have complete D7/D30 data. Never fill missing days with estimates.
Source: https://create.roblox.com/docs/production/analytics/retention

## 3. Discovery signals
Roblox's current Discovery FAQ prioritizes play-through rate, first-play bounce rate, play days/user and playtime/user for Recommended for You. The platform describes lasting value as long-term retention and long-term monetization. Compare organic RFY cohorts with similar organic cohorts, not blended paid traffic.
Source: https://create.roblox.com/docs/discovery-faq

## 4. Benchmarks and limits
Roblox Creator Hub has published an illustrative similar-game D1 example: median 12.11%, 90th percentile 18.73%. This is not a platform-wide average or universal target. Use the live similar-experience benchmark for genre and audience. There is no reliable public universal benchmark that makes Roblox D1/D7/D30 directly comparable with TikTok account retention or YouTube channel retention.

## 5. Lifecycle diagnosis
| Stage | Symptom | Likely cause | Test |
|---|---|---|---|
| Impression → visit | High reach, weak visits | Promise mismatch, icon/title, wrong audience | Test title/thumbnail/source |
| First 60 sec | High bounce | Slow spawn, confusing UI, no action | Put player into loop immediately |
| First session | Leave before reward | Too much setup, weak feedback | Deliver first meaningful choice/reward quickly |
| D1 | No next-day return | No next goal/social tie | Save progress, next-session goal, party |
| D2–7 | Early return then drop | Repetition, progression stall | Add strategic choice, variation, milestone |
| D8–28 | Mid-term decline | No identity/endgame/social system | Parties, clubs, shared projects, events |
| D30+ | Core users only | Content ceiling, stale creator stories | Endgame, seasonal arcs, player-made content |
| Monetization | Revenue up, retention down | Pay-to-win, pressure, weak value | Cosmetic offer, remove power advantage |

## 6. Event instrumentation
Log server-authoritative, privacy-conscious events:
- first_join; tutorial_started/completed/skipped; core_loop_started/completed; first_reward; first_session_end; return_session.
- party_created/joined; friend_invited; progression_milestone; content_update_seen.
- purchase_prompt_shown; purchase_started/completed/failed; support_contact.
- trade_started/confirmed/cancelled/flagged.
Use anonymized cohort identifiers, timestamps and sample sizes. Verify purchases server-side and process receipts idempotently.

## 7. Cohort segmentation
Where sample size and privacy rules allow, split by:
- Acquisition source: Roblox organic, search, direct, YouTube, TikTok, creator referral, paid ads.
- Device: mobile, desktop, console.
- Geography/language.
- New versus returning.
- Party/co-play versus solo.
- Tutorial completion and progression milestone.
- Update exposure.
- Payer versus nonpayer, without treating nonpayers as inferior.
Do not over-segment tiny samples. Always report denominator and cohort dates.

## 8. Cadence and live operations
Roblox Creator Hub suggests smaller updates every 2–4 weeks and larger features every 2–3 months as common patterns in its retention guidance. This is guidance, not an algorithm guarantee.
Small-team operating rhythm:
- Weekly: fix critical bugs, inspect cohorts and community feedback.
- Every 2–4 weeks: one meaningful quality/content update.
- Every 6–12 weeks: larger feature only when ready.
- Monthly: audit onboarding, performance, old content and monetization fairness.
- Quarterly: review retention and creator-funnel strategy.

## 9. Cross-platform attribution
1. Use distinct creator/campaign links or codes where supported.
2. Tag content format: TikTok short, YouTube Short, long-form guide, livestream, community post.
3. Measure click → visit → first-play activation → D1 → D7 → D30.
4. Compare cohorts by source, not total visits.
5. Use holdout or staggered creator tests when feasible.
6. Separate organic search spillover from direct clicks.
7. Do not claim causality from a viral video and CCU spike without timestamp/attribution evidence.

## 10. Content retention playbook
**TikTok:** first-second hook; recurring series/characters; authentic gameplay moments; track watch time, completion, rewatches, saves, shares, comments and search terms.

**YouTube:** Shorts for discovery tests; long-form for guides, challenge arcs and devlogs; live for events and community. 2026 creator analysis found many new breakouts relied on Shorts, while multi-year repeat top performers almost all combined formats. Track each format separately.

**Game loop:** design clip-worthy moments (rare discovery, comeback, team save, creative reveal, live event); make them understandable to nonplayers; give creators fresh challenges, not scripted reactions; measure resulting player cohorts rather than views.

## 11. Monetization-retention guardrails
- Delay aggressive prompts until players understand the core loop.
- Sell cosmetics and identity before power.
- Keep ranked play fair.
- Disclose contents, odds, duration and renewal terms.
- Developer Products are repeatable; Passes are one-time privileges.
- Server-verify receipts and process idempotently.
- Track D1/D7/D30 separately for payer and nonpayer cohorts.
- Review complaints, refunds and perceived fairness.

## 12. Sources
- Roblox retention: https://create.roblox.com/docs/production/analytics/retention
- Roblox discovery: https://create.roblox.com/docs/discovery-faq
- Roblox monetization: https://create.roblox.com/docs/get-started/monetization
- TikTok Next 2027: https://newsroom.tiktok.com/tiktok-next-2027-ca
- YouTube Global Culture & Trends 2026: https://services.google.com/fh/files/misc/tr26-lists-trends-report.pdf
- YouTube Culture & Trends 2026: https://blog.youtube/culture-and-trends/youtube-culture-trends-modern-mainstream-research/
