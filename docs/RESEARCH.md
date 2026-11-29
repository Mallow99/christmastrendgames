# RESEARCH

Condensed from the research done Nov 28 to 29, 2026 (the "Roblox Christmas Game Plan: Review Packet" and the "Roblox Money Playbook"). **Player counts are tracker snapshots from Nov 24 to 29, 2026 and change daily. Revenue figures are third-party models or creator claims. Hit chances, player counts in the EV model, build hours and some per-player rates are judgment calls** and are marked (est.) or (judgment).

## 1. Bottom line

- Pick: Christmas shop sim (now a gift-wrapping shop). Modeled first-month EV **$5,500 to $12,800**, highest of six candidates. Its single most likely outcome (~60%) is **under $250**. The EV is high because a hit pays a lot, not because a hit is likely.
- Runner-up: Christmas card/pack opening, **$3,400 to $10,700**. Ties the shop if its hit chance is ~7.4% instead of 6% at $15/CCU, or wins outright if card games really earn $18+/CCU.
- Build effort (est.): ~25 hours for the shop sim, ~18 for card packs, directing AI agents.

## 2. Money mechanics

DevEx (Roblox docs, updated Nov 24, 2026): standard **$0.0038** per earned Robux (since Sep 5, 2025); **$0.0054** for spending by age-verified U.S. adults in eligible games (since Jun 8, 2026); legacy $0.0035. 30,000 earned Robux minimum (~$114), one cash-out a month. Creator keeps ~70% of pass/product sales (third-party guides). RoWatcher estimates real take-home per gross Robux at $0.0014 to $0.0021 after the cut and taxes (their estimate).

| Target | Earned Robux/day | Avg concurrent players (CCU) | Share of active games |
|---|---|---|---|
| $500/mo | ~4,400 | ~105 to ~400 | about half |
| $1,000/mo | ~8,800 | ~210 to ~800 | ~2 in 5 (interpolated) |
| $5,000/mo | ~43,900 | ~1,050 to ~4,000 | ~1 in 6 (interpolated) |
| $10,000+/mo | ~87,700 | ~1,500 to ~8,000 | ~1 in 10 |
| $2,000 PC payback | ~526,000 total | n/a | 4 months at $500, 2 at $1,000 |

CCU yardsticks: StatRoblox models ~$4.77/CCU/month for a simulator; Cyberpunk Overdrive (a real weak seller) was ~$1.25/CCU/month. Profitable's modeled revenue for ~9,500 games with 10+ players: 25th pct $117/mo, median $524, 75th $2,286, 90th $10,907, 99th $123,854.

Payout skew: Roblox paid creators ~$1.7B in the 12 months to Jun 30, 2026; top 10 creators took ~39%; median creator who cashed out got ~$1,500 for the year; median published game earns ~$0 (third-party).

Revenue mix (ROLearn est., ~2,000 games): game passes ~55%, developer products ~30%, Creator Rewards ~10%, rewarded video ads 5–15% in pilots. Buyer rates: 1–3% average, 3–5% strong; simulators ~4.0%, tycoons ~3.0% (model). Price ladder 25–75 / 100–300 / 500–1,000 / 1,500–5,000 Robux. In-context prompts convert 3–5x better than a shop menu.

Algorithm (since Aug 20, 2026): Recommended For You scores retention on day 1, days 2–7 and days 8–28; Home weighs long-term retention and whether players "find value in the purchases they make." New games still break in: 28% of the top 100 by hours launched within the prior 90 days.

## 3. Christmas timing

| Signal | Figure | Source |
|---|---|---|
| Avg CCU, Q4 2025 | Oct 7.4M, Nov 8.0M, Dec 9.3M (+16% Dec on Nov) | ROLearn |
| After the holidays | −20 to −25% Dec → Jan/Feb | ROLearn |
| Limited-time vs permanent offers | 2.1x better conversion, Q4 2025 | ROLearn |
| Pass buyer rate | Q4 3.2% vs Q3 2.8% | ROLearn |
| Simulators Q4 2025 | CCU −8% on Q3, 189 new titles | ROLearn |
| Gift-card searches | Peak Dec 27 to 28 (search interest, one source, not a spending series) | RoWatcher |
| Bookings Dec 2024 | +25% YoY | RoWatcher |

Last Christmas: themed card games launched in December and hit (Spin a Soccer Card, Nov 30, 2025, peak 164.9K; Anime Card Collection, Dec 15, 2025, peak 50.8K), then faded. Giants' 2026 events already scheduled (Bloxburg, BedWars advent, Adopt Me!, Fisch); a generic Christmas game competes with them, a fresh loop with a holiday skin doesn't.

## 4. The age gate (changes the timing)

New experiences open to age-checked 16+ players only; under-16 access needs 100 unique highly engaged age-checked plays within 60 days plus review (details and plan in `PLAN.md`). This is why the plan opens a 16+ beta early and ships the holiday content Dec 19 on the same game.

## 5. Waves found (late Nov 2026)

| Rank | Wave | Signal | Copies with real players |
|---|---|---|---|
| 1 | Card and pack opening | My Little Pony Card Opening (Nov 7): #1 Up & Coming Nov 24, ~18K, Top Earning #64; Steal an Anime Pack 68K | 2 |
| 2 | "Empire" shop sims | Barber Empire #2 Trending Nov 28, 15K–47K; Warnetopia +1,081%/wk at 16K; Run a Dry Cleaner +230% | ~5, each a different shop |
| 3 | Co-op mega-build | The Great Build (Nov 24) 27K; Build Your World! 34K | 2; no revenue data |
| 4 | Monkey survival | untitled monkey game 50.7K | 2–3; weak monetization |
| 5 | Crash/softbody physics | Crash Engine 33K–55K | 5+ |
| 6 | Superhero ragdoll (Avengers: Doomsday Dec 18) | 6K, +348%/24h | dozens of ragdoll games |
| 7 | Throw/shoot X for Y | Throw Food For Animals 224K Nov avg, ~$4M/30 days (Profitable est.) | 8+, crowded |
| 8 | Christmas escape incrementals | Wrap 1M Presents To Escape 3.5K | 5, all small |

### Shop-sim wave detail

| Game | Created | Players | Peak | Passes |
|---|---|---|---|---|
| Barber Empire | Oct 31 | 22.1K–37.1K (Nov 28) | 47.3K | 18, 39–399 Robux; session 14.1 min |
| Build a Bakery | n/a | record 22K–24K Nov 27 | 24K | n/a |
| Warnetopia (internet cafe) | Nov 5 | ~16K flat | 16.6K | 1 (VIP 349); session 29.7 min |
| Run a Christmas Tree Lot | Nov 4 | ~8K | 11.3K | 5, 79–299 |
| Sell Fries! [Anomaly] | Sep 21 | ~9.5K (9% of peak) | 112K | 1 pass, 17 products |
| Karinderya | Aug 7 | 1.8K | 169.7K | n/a |
| Scary Shawarma Kiosk | Aug 2025 | 12.2K a year on | 192K | 2 passes, 27 products |
| Restaurant Tycoon 3 | older | 8.1K | n/a | ~$90.5K/mo (Profitable model), ~$11/CCU |

Barber Empire ladder: Everything Bundle 399, VIP 149, Barber Pass 149, 2x Cash 99, Golden Tools 99, several at 79/69/59, auto-tips and 24-hour offline earnings at 49, Auto Call 39.

### Copy and fade data

- Across 105 "Steal a" games, the original held 92% of players (RoWatcher).
- Steal a Brainrot peaked at 25.8M and fell 99% in ~5 months.
- This fall's hits lost 16% to 61% of players a month: plan on two or three good months per hit.
- AI-built flops (Steal a Vehicle, Grow the Longest Snake, Westury minigames) all failed on discovery; small ad spends ($80, $200, 7,000+ Robux) never rescued one.

## 6. Expected-value model

Three outcomes per candidate for the first month: hit, small run, flop at 20 CCU. EV = (p_hit × N_hit + p_small × N_small + p_flop × 20) × r, where r = $/CCU/month.

| Candidate | Hit | Hit CCU | Small | Small CCU | Flop | r | Build h |
|---|---|---|---|---|---|---|---|
| Christmas shop sim | 10% | 10,000 | 30% | 500 | 60% | $11 | 25 |
| Christmas card packs | 6% | 10,000 | 20% | 500 | 74% | $15 | 18 |
| Throw presents for X | 3% | 8,000 | 20% | 400 | 77% | $18 | 15 |
| Co-op mega-build | 6% | 8,000 | 15% | 400 | 79% | $4.77 | 32 |
| Hero ragdoll | 4% | 5,000 | 15% | 400 | 81% | $8 | 35 |
| Christmas +1 escape | 4% | 3,000 | 20% | 300 | 76% | $4.77 | 12 |

Chances, CCUs and hours are judgment. $11 from Restaurant Tycoon 3 (Profitable model). $15 is the low end of a $15–30 rank-table inference for card games. $8 and $18 are guesses.

| Candidate | Exp. CCU | EV own rate | EV $4.77 | EV $1.25 | EV/build h (own) | EV/build h ($4.77) |
|---|---|---|---|---|---|---|
| Shop sim | 1,162 | $12,782 | $5,543 | $1,453 | $511 | $222 |
| Card packs | 715 | $10,722 | $3,410 | $894 | $596 | $189 |
| Throw presents | 335 | $6,037 | $1,600 | $419 | $402 | $107 |
| Co-op mega-build | 556 | $2,651 | $2,651 | $695 | $83 | $83 |
| Hero ragdoll | 276 | $2,210 | $1,317 | $345 | $63 | $38 |
| +1 escape | 195 | $931 | $931 | $244 | $78 | $78 |

Worked example: (0.10 × 10,000 + 0.30 × 500 + 0.60 × 20) × 11 = 1,162 × 11 = $12,782.

**Fragility (Astra):** the hit accounts for 86% of the shop's EV; drop its hit chance from 10% to ~8.1% and card packs tie (shop's own rate vs cards' own rate). Cards lead on EV per build hour at own rates.

**With the 16+ gate (ChatGPT's scenario; assumes a 16+-only day earns 50% of an all-ages day, window Dec 19–Jan 17, beta earnings excluded):**

| All-ages access starts | 16+-only days | Shop sim ($4.77 / own) | Card packs ($4.77 / own) |
|---|---:|---|---|
| Dec 19 | 0 | $5,543 / $12,782 | $3,410 / $10,722 |
| Dec 26 | 7 | $4,896 / $11,291 | $3,012 / $9,471 |
| Jan 1 | 13 | $4,342 / $10,013 | $2,671 / $8,399 |
| After Jan 17 | 30 | $2,771 / $6,391 | $1,705 / $5,361 |

Known gaps: no decay (a hit launching at 10K may average far less), small samples, modeled revenue everywhere, snapshot data, press-biased samples. The model spreads earnings evenly and can understate the cost of missing Christmas week.

## 7. Does outside IP help?

An official franchise name alone tends to shrink a game; broad style words kids search ("anime", "toilet", "Christmas") lift peaks but fade faster; the biggest hits are original loops that add IP later as a collab. Examples (RoTrends, peak/now): SpongeBob TD 191.7K/3.3K vs Tower Defense Simulator 160.7K/25.6K; One Piece Grand Arena 758/1 vs The Strongest Battlegrounds 1.4M/67K; Marvel Omega 13.3K/706 vs Superhero Arena 19.3K/10.9K. Counter-case: My Little Pony Card Opening earns well (Top Earning #64) on a small crowd (~19.6K peak). Applied here: "Christmas" is the free style word; the shop stays original.

## 8. Sources

Roblox first-party: [DevEx](https://create.roblox.com/docs/en-us/production/monetization/developer-exchange.md) · [18+ DevEx rate](https://about.roblox.com/newsroom/2026/04/roblox-fuels-high-fidelity-games-over-18-players-increases-qualifying-devex-rate-42) · [Monetize](https://create.roblox.com/docs/en-us/monetize) · [Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select) · [Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items) · [Developer products](https://create.roblox.com/docs/production/monetization/developer-products) · [Regional pricing](https://create.roblox.com/docs/production/monetization/regional-pricing) · [Share Links](https://create.roblox.com/docs/production/promotion/share-links) · [Ads Manager](https://create.roblox.com/docs/production/promotion/ads-manager#goals) · [Expedited review](https://create.roblox.com/docs/production/publishing/publish-games-and-places#expedited-review-fee) · [Discovery](https://create.roblox.com/docs/discovery) · [Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events) · [Optimizing discovery](https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox) · [Next era of creation](https://about.roblox.com/newsroom/2026/11/building-the-next-era-of-creation-on-roblox) · [Boost your discovery (DevForum)](https://devforum.roblox.com/t/boost-your-discovery-by-building-games-people-want-to-play/4779042) · [Publishing rollout (DevForum)](https://devforum.roblox.com/t/a-simpler-path-to-publish-plus-invite-early-testers/4930524) · [Studio MCP](https://create.roblox.com/docs/studio/mcp)

Models and market: [StatRoblox](https://statroblox.com/guides/how-much-do-roblox-games-make) · [Profitable stats](https://profitable.app/roblox/stats) · [Profitable games](https://profitable.app/roblox) · [Creator Exchange: Cyberpunk Overdrive](https://creatorexchange.io/roblox-game/10770345022/cyberpunk-overdrive) · [ROLearn Q4 2025](https://rolearn.dev/trend-reports/q4-2025-market-trends) · [ROLearn 2025 review](https://rolearn.dev/trend-reports/2025-annual-review/) · [ROLearn creator economy](https://rolearn.dev/trend-reports/creator-economy-2025-report/) · [ROLearn monetization](https://rolearn.dev/guidance/monetization-fundamentals/) · [Calculators Universe](https://calculatorsuniverse.com/blog/roblox-game-revenue-genre-conversion-explained) · [Axeetech DevEx](https://axeetech.com/roblox-devex-rates/) · [RoWatcher real DevEx](https://rowatcher.com/news/the-real-roblox-devex-rate-in-2026-it-s-not-0-0035) · [IBTimes payouts](https://www.ibtimes.co.uk/roblox-top-creators-devex-payouts-2026-1819403) · [Dexerto](https://www.dexerto.com/roblox/robloxs-top-creators-average-65-7-million-a-year-but-most-make-far-less-3408675/) · [Zehn Studio](https://zehn-studio26.com/news/recommended-for-you-retention-update/) · [Orquesta](https://note.com/orquesta_vida/n/nc24d0197b055)

Christmas: [RoWatcher gift cards](https://rowatcher.com/news/the-1b-gift-card-economy-powering-roblox-s-growth) · [The Block](https://www.theblock.co/amp/post/203109/roblox-user-numbers-jumped-nearly-20-last-month) · [games.gg holiday updates](https://games.gg/news/roblox-holiday-updates-december-21-2025/) · [Funsoft Christmas 2026](https://funsoft.app/roblox-christmas/)

Trackers: [Trendoday trending Nov 28](https://trendoday.com/roblox/trending/2026/11/28) · [Trendoday Up & Coming Nov 24](https://trendoday.com/roblox/up-and-coming/2026/11/24) · [RoStats Nov](https://rostats.io/charts/2026-11) · [RoStats new](https://rostats.io/new) · [RBLXSTAT Nov 22](https://rblxstat.com/blog/roblox-weekly-report-2026-11-22) · [RoTerminal](https://roterminal.co/rising) · [BloxBunny](https://bloxbunny.com/trending-roblox-games) · [NewToPlay](https://newtoplay.com/new-roblox-games) · [Bloxodes Oct 2026](https://bloxodes.com/stats/reports/roblox-october-2026) · [Run a Christmas Tree Lot](https://www.roblox.com/games/112146301142141/Run-a-Christmas-Tree-Lot)

Copies, AI-built games, IP: [RoWatcher 105 clones](https://rowatcher.com/news/105-games-cloned-steal-a-one-holds-92-of-the-players) · [RoWatcher brainrot](https://rowatcher.com/news/is-the-brainrot-trend-dying-what-ccu-data-from-three-top-games-reveals) · [Kotaku](https://kotaku.com/more-people-are-playing-meccha-chameleon-knock-offs-than-the-original-hit-steam-game-as-the-roblox-clone-machine-goes-into-overdrive-2000715371) · [The Inference](https://theinference.org/article/roblox-s-ai-flood-arrived-early-and-the-clone-economy-rode-in-with-it) · [PC Gamer](https://www.pcgamer.com/software/ai/ai-powered-game-development-is-leading-to-an-explosion-of-content-roblox-says-as-it-brags-about-70-000-games-published-on-its-platform-in-the-last-5-months-alone/) · [RQNPC](https://devforum.roblox.com/t/rqnpc-npc-customers-for-your-caf%C3%A9-needs/3316408)

From ChatGPT's review (not independently checked): [Developer ad report](https://devforum.roblox.com/t/16-game-plays-goal-54-across-3-small-campaigns-my-real-numbers-what-are-yours/4993062) · [TikTok benchmark](https://www.creafico.com/research/tiktok-benchmark-2026) · [Metricool](https://newsletter.metricool.com/p/we-ve-watched-over-6-million-videos) · [TikTok profile links](https://support.tiktok.com/en/using-tiktok/growing-your-audience/switching-to-a-creator-or-business-account) · [YouTube link rules](https://support.google.com/youtube/answer/13748639)
