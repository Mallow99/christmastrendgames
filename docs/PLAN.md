# PLAN

Last updated: Nov 29, 2026. All times are US Central (America/Chicago).

## Goal

Maximum profit for minimum owner time, work and polish. Fast, AI-built, pass-heavy Roblox game that rides a live trend, launched before Christmas with limited-time items through New Year's. No outside IP needed. The owner directs; agents build.

## Locked decisions

| # | Decision | Why |
|---|---|---|
| 1 | **Game: Christmas gift-wrapping shop sim**, Empire style | The shop-sim wave was the only fresh wave still producing new hits in late Nov 2026 (four shop sims passed 8,000 players in November, each a different shop). Highest modeled first-month EV of six candidates. See `RESEARCH.md` §5–6. |
| 2 | **Signature mechanic: custom wrap orders** (ticket shows paper + ribbon; player picks, taps Wrap, delivers) | Makes the game distinct from other shop sims and gives a clear clip moment. From Astra's review. |
| 3 | Theme: "Christmas" in the name, original shop and characters | Style words lift peaks; licensed names shrink games. `Run a Christmas Tree Lot` already holds the tree lot, so the shop is a gift-wrap shop. |
| 4 | **Shared base first**, genre-agnostic, loop plugs in | Lets the loop be swapped (card packs) without redoing currency, saves, passes, UI. |
| 5 | **Fixed-price monetization only in the base and in shop-sim phase 1** | Paid random items need odds disclosure and regional handling; easiest cut. |
| 6 | **Two-phase release on one game:** public 16+ beta as early as possible, then the holiday update Dec 19 | New games start 16+ only; younger players need an evaluation that takes unknown time. Starting early is the only lever. |
| 7 | Card packs is an **optional second game**, started only once the shop sim is live | Runner-up on EV; reuses the base. Must follow the odds rules. |
| 8 | Skip the 50,000 Robux expedited review for now | Refundable but large; still needs review. Reconsider only with a committed audience. |

## Timeline

| Date | What | Who |
|---|---|---|
| Nov 29 to ~Dec 2 | Repo set up, base built by cloud agents (Studio-free work) | Agents |
| ~Nov 30 to Dec 2 | Owner's PC (the only machine with Studio) back from repair | Owner |
| As soon as possible | Owner: Roblox developer age check, 2-Step Verification, and Premium (2 consecutive months) or the refundable publishing fee | Owner |
| Dec 2 to 6 | Wrap loop phase 1 (tasks W1–W9), Studio wiring, first internal playtest | Agents + owner in Studio |
| **Dec 5 to 7 (target)**, Dec 10 to 12 at the latest | **Public 16+ beta** with the base loop: wrap, get paid, buy an upgrade, rejoin with progress saved. Pass the mini mobile test below first. | Owner publishes |
| Dec 7 to 13 | Recruit qualifying players (see age gate below); fix funnel drop-offs; build phase 2 in the background | Agents + owner |
| Dec 14 to 17 | Owner unavailable. Agents may keep building phase 2 on a branch; nothing ships. | Agents |
| **Dec 18** | **Uncoached mobile test** of the holiday build (bar below). Wave check. | Owner |
| **Dec 19** | **Holiday update** pushed to the same game | Owner publishes |
| Dec 20 to 23 | Fix whatever makes new players quit in the first 10 minutes | Agents + owner |
| Dec 24 to 28 | Christmas Eve rush event, free limited present on Dec 25, gift-card-week offers Dec 26 to 28 | Agents |
| **Jan 3, 2027** | Limited-time event ends (single config value `EVENT_END`; earlier docs said Jan 1, so confirm with the owner) | Config |
| Jan 4+ | Keep, kill or reskin (see "After launch") | Owner decides |

### Release bars

- **Before the beta (mini test):** 2 to 3 people on phones, real share link, uncoached: join → first payout → first upgrade → leave → rejoin with the upgrade intact. Zero lost progress.
- **Dec 18 (full test):** 5 first-time players on phones, real share link, no coaching. Bar: **4 of 5 paid within 60 seconds and upgraded within 90 seconds, zero blockers, zero lost upgrades.** If it fails, fix the first reproducible failure before adding any offer or feature.
- **Wave check (Dec 18):** if Barber Empire and Build a Bakery both sit under half their Nov 27 player counts, consider swapping the loop to card packs (owner's call).

## The Roblox age gate (Kids and Select)

Verified by Claude on create.roblox.com, Nov 28, 2026:

- New experiences open only to **age-checked players 16+** at first.
- To reach players **5 to 15** (Kids and Select), the experience needs **100 unique plays from highly engaged, age-checked players within 60 days**, plus a safety review.
- The **developer account** needs an age check, 2-Step Verification, and either a one-time refundable fee or 2 months of Roblox Premium.
- **Expedited review:** optional, 50,000 Robux, refundable afterward; still reviewed.
- Roblox gives no typical time for any of this, so a Dec 19 first launch could miss Christmas for under-16 players. Hence the early beta.

From ChatGPT's review, **not independently verified:** the qualification counter updates hourly in Creator Hub → Publish Settings → Manage Audience; qualification weighs account tenure, playtime in your game and recent spending anywhere on Roblox; the standard fee is 1,000 Robux; corrections restart a 48-hour review clock; the expedited deposit can be requested back after 90 days.

### Plan to get 100 qualifying players

1. Open the beta as early as possible; every day counts toward the 60-day window.
2. Give each recruiting channel its own **Roblox Share Link** to see which one works.
3. Recruit age-checked 16+ players who already play tycoons/shop sims; post a real gameplay clip in 2 to 3 communities that allow playtest posts.
4. Post 4 to 6 short clips (teddy clip first, see `DESIGN.md`) to TikTok and YouTube Shorts.
5. Pitch 5 to 10 small Roblox tycoon creators a playable wrapping challenge; plan for zero pickups.
6. Check the counter daily from the beta's opening. Rough math: at a 10% qualification rate, 100 qualifying players needs about 1,000 genuine joins; at 25%, about 400. One developer's ad report showed about 3 qualifying players from 270 ad plays (~1%), which would need thousands of joins.
7. **Backup:** Roblox Ads Manager's "Qualify for Kids and Select" campaign. Needs an ad budget the owner approves and funds; agents never start or pay for ads.

## Card packs (optional second game)

Earn Cash passively, buy packs, open with a reveal, collect cards in 5 rarity tiers, binder, sell duplicates, limited Christmas set that disappears at `EVENT_END`. Packs are paid random items by design: odds as percentages summing to 100% before purchase, and a `ArePaidRandomItemsRestricted` direct-buy fallback. Start only after the shop sim beta is live. Prompt: `prompts/chat3-card-packs.md`.

## After launch

- **Keep or kill, 7 days after Dec 19:** keep updating if it averages about 100+ concurrent players or is still climbing; park it under about 50 and flat. (Analyst's suggestion, not a benchmark.)
- **January:** reskin the base onto whatever Roblox-native wave is 2 to 6 weeks old. A twice-weekly trend check runs until about Jan 3.
- **Week-one diagnosis order:** few impressions → reach; impressions but few joins → title/thumbnail; joins but few first payouts → loading, mobile controls, unclear tickets, bugs; upgrades but few returns → progression.

## Owner-only steps (agents list these, never do them)

- Roblox developer age check, 2SV, Premium or publishing fee
- Creating game passes and developer products in Creator Hub, pasting IDs into config
- Publishing, audience/maturity settings, the maturity questionnaire
- Thumbnail and icon upload, Share Links
- Ads, expedited review, any Robux or money
- Running Studio, Studio MCP and playtests on the owner's PC
- Recruiting testers and posting clips

## Decisions log

- 2026-11-29: Shop sim locked over card packs after Astra and ChatGPT reviews agreed (see `REVIEWS.md`).
- 2026-11-29: Release split into early 16+ beta + Dec 19 holiday update because of the Kids and Select gate.
- 2026-11-29: Luck boosts and mystery-present rolls cut from phase 1 (paid random item rules). The base config lists fixed-price items only.
- 2026-11-29: Launch offers are Auto-wrap, 2x Cash, Master Wrapper and the Rush Shift product (Claude's merge of ChatGPT's list; ChatGPT's list was mostly cosmetic).
- 2026-11-29: First rebirth target moved from ~45 minutes (first prompt draft) to 12 to 18 minutes (ChatGPT's loop). Tune from playtests.
