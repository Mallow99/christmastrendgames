# REVIEWS

Two outside AIs reviewed the plan on Nov 28, 2026 (evening, US Central), working from the "Roblox Christmas Game Plan: Review Packet." Their text is quoted as the owner pasted it; links to the packet's local file are replaced with the section name. Figures in these reviews were not all re-checked; see notes under each.

## Astra (Nov 28, 2026)

> **I partly agree. I'd prototype the Christmas gift shop first and aim for December 19. I'd cut the launch scope and treat the $2,000 PC payback as upside.**
>
> - **The shop is the strongest concept to test.** The packet shows several different shop themes finding an audience, including *Run a Christmas Tree Lot*. The strongest card-pack examples already had a draw like *My Little Pony*, anime, or soccer. For an original gift shop, I'd make wrapping custom orders the signature mechanic. That gives players something distinctive to do and gives you a clear moment to show in a clip. [November 28 trend snapshot](https://trendoday.com/roblox/trending/2026/11/28) · [Run a Christmas Tree Lot](https://www.roblox.com/games/112146301142141/Run-a-Christmas-Tree-Lot)
> - **The arithmetic checks out, but the ranking is fragile.** The assumed hit accounts for **86% of the shop's $12,782 expected earnings** at its genre-specific rate. Lower the shop's assumed hit chance from 10% to about **8.1%** and card packs tie it. Cards already lead on modeled earnings per build hour at those rates, **$596 vs. $511**. The hit odds are judgment calls based on selected examples, so I'd read the dollar figures as scenarios. More than half the modeled month also falls after the January 1 event cutoff. (Packet, Section 6)
> - **December 19 makes sense because you can support the launch after exams.** The December 27–28 data measures gift-card searches. The bigger timing issue is audience access: Roblox's standard path to an all-ages release starts with age-checked players 16 and older, then requires a safety review and 100 qualifying unique plays before younger players can join. December 19 is a reasonable first public release target, with broader reach still dependent on that evaluation. [Gift-card search data](https://rowatcher.com/news/the-1b-gift-card-economy-powering-roblox-s-growth) · [Roblox publishing requirements](https://create.roblox.com/docs/production/publishing/kids-and-select)
> - **The schedule needs a smaller game.** It budgets eight hours in a six-hour week and leaves a possible genre switch until the day before launch. I'd commit to the shop earlier and use December 18 for a mobile playtest. Launch with one counter, a satisfying serve-and-upgrade loop, reliable saves, and one fixed-price cosmetic. Paid present rolls and luck boosts add odds disclosures and per-player restrictions, making them an easy cut. (Packet, build outline) · [Roblox paid random items policy](https://create.roblox.com/docs/production/monetization/paid-random-items)

**Taken from Astra:**
- Wrap custom orders is the signature mechanic (locked).
- Shop sim committed now, not on Dec 18 (locked).
- Dec 18 is a mobile playtest day.
- Paid present rolls and luck boosts cut from launch.
- Dollar figures read as scenarios.
- The age-gate point led Claude to check Roblox's docs (Nov 28) and split the release: early 16+ beta, holiday update Dec 19.

**Not taken:** "one fixed-price cosmetic" at launch is too thin for the money goal; launch with fixed-price convenience passes instead (see ChatGPT section decisions).

## ChatGPT (Nov 28, 2026)

> I'd keep the **Christmas gift shop**, open a **public 16+ beta December 10–12** if the first session is ready, and make **December 19 the holiday update on the same game**. I'd skip the 50,000 Robux expedited review. The beta gives you time to earn access and fix the opening before the holiday push, even if younger players join later.
>
> ### 1. Getting 100 qualifying players
>
> **The fastest zero-budget route is direct recruitment into a playable public beta.** Start with age-checked 16+ Roblox players you already know who play tycoons, then share a real gameplay clip in two or three relevant communities that allow playtest posts. Give each group its own Roblox Share Link. Ask players to try the shop naturally and tell you where they got stuck. Let Roblox determine which sessions qualify. [Roblox Share Links](https://create.roblox.com/docs/production/promotion/share-links)
>
> Roblox requires **100 unique, highly engaged, age-checked players within 60 days**, plus a safety review. It considers account tenure, time played in your game, and recent qualifying spending anywhere on Roblox. The exact playtime and spending thresholds are unpublished. The counter updates hourly in **Creator Hub → Publish Settings → Manage Audience**. Plan around the public beta for qualifying traffic and use private testers for feedback. For broader release, prepare creator verification, 2FA, and the full maturity questionnaire. The standard route requires two consecutive months of Plus or Premium, or the refundable **1,000 Robux** publishing fee. [Roblox Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select) · [Publishing rollout](https://devforum.roblox.com/t/a-simpler-path-to-publish-plus-invite-early-testers/4930524)
>
> | Date | What I'd do |
> |---|---|
> | **Dec 10–12** | Open the same game publicly at 16+ once players can wrap, get paid, buy an upgrade, and rejoin with progress intact. Ship one counter and a short progression path. |
> | **Dec 14** | Check qualifying players against unique joins before exams. At an illustrative **25%** qualification rate, you need **400** genuine joins. At **10%**, you need **1,000**. |
> | **Dec 18–19** | Test the update on Dec 18. Ship the holiday order and shop on Dec 19 to the audience Creator Hub shows you can reach. Announce broader access when it clears. |
>
> December 10–12 gives you **7–9 days**, so you need roughly **11–14 qualifying players per day** before allowing time for review. That's a stretch from a cold start. If you later have an ad budget and the beta plays well, Roblox's **Qualify for Kids and Select** campaign is the paid option I'd test first. It targets the qualifying audience, stops at the threshold, and Roblox says to allow several days. The **50,000 Robux** option bypasses the initial player threshold but still requires review. Corrections restart the 48-hour review clock. You can request the deposit back after 90 days, and retaining access after withdrawal requires good standing and 25 highly engaged players. I'd reserve it for a launch with an audience or campaign already committed to a specific date. [Ads Manager](https://create.roblox.com/docs/production/promotion/ads-manager#goals) · [Expedited review](https://create.roblox.com/docs/production/publishing/publish-games-and-places#expedited-review-fee)
>
> ### 2. Expected earnings with the 16+ trial
>
> I used **Dec 19–Jan 17** as the 30-day comparison window and excluded beta earnings before Dec 19. I kept the packet's outcome probabilities and assumed a 16+-only day earns **50%** of an all-ages day. Each cell shows the packet's common $4.77 rate first and its genre-specific rate second. The 50% figure is a scenario assumption. (Packet model)
>
> | All-ages access starts | 16+-only days | Shop sim | Card packs |
> |---|---:|---:|---:|
> | **Dec 19** | 0 | $5,543 / $12,782 | $3,410 / $10,722 |
> | **Dec 26** | 7 | $4,896 / $11,291 | $3,012 / $9,471 |
> | **Jan 1** | 13 | $4,342 / $10,013 | $2,671 / $8,399 |
> | **After Jan 17** | 30 | $2,771 / $6,391 | $1,705 / $5,361 |
>
> **The shop still leads on total modeled earnings when the gate affects both equally.** At the genre-specific rates, if the shop retains 50% of its usual earnings pace during the trial, cards need to retain about **85%** to tie with a Jan 1 unlock, or **60%** if access stays restricted for the whole month. Cards still lead on modeled earnings per build hour at those rates under equal gating. The table spreads earnings evenly across days and holds hit odds fixed. It can understate the cost of missing Christmas week, especially if the delay also hurts discovery.
>
> ### 3. The wrapping loop
>
> **First 60 seconds.** Spawn the player at the counter with a customer already waiting. The ticket says **red paper, gold ribbon** and shows both icons. Within 20 seconds the player taps each choice, taps **Wrap**, sees the box fold and the bow snap into place, and gets **20 coins** on delivery. A second ticket changes the choices and pays another 20. By 60 seconds the player can buy the **40-coin Stock Rack** and see the next order pay more. Use large touch targets, let players change their selections before wrapping, and keep the first two orders untimed.
>
> | Upgrade | Coins | What changes |
> |---|---:|---|
> | Stock Rack | 40 | Adds paper patterns. Orders pay 25. |
> | Pattern Board | 125 | Adds new paper-and-ribbon combinations. Orders pay 35. |
> | Quick Fold | 300 | Shortens the wrap animation. Orders pay 45. |
> | Second Counter | 750 | Gives you a visible queue and premium orders worth 60. |
> | Apprentice | 1,250 | Handles basic orders while you wrap premium ones. |
>
> **First rebirth.** Open a new shop after hiring the Apprentice and earning **3,000 base coins from your own orders** that run. That's roughly **63 wraps**, with **12–18 minutes** as a playtest target. Show the reset before confirmation. Run cash and fixtures reset. Cosmetics, passes, and unused product charges carry over. The player earns a permanent **10% manual-order bonus** and a named Starlight wrap design.
>
> **Best 10-second clip.** Make the first premium ticket an oversized teddy. **0–2s:** teddy fills the counter and the order ticket pops up. **2–5s:** two quick selections. **5–8s:** paper snaps around the teddy and the giant bow lands. **8–10s:** the customer lifts the gift, **+60** appears, and the exact game title stays on screen. Build it as a scripted order using the same three taps.
>
> ### 4. Fixed-price monetization
>
> | Offer | Type | Robux | Exactly what it grants |
> |---|---|---:|---|
> | **Gold Scissors · Launch** | Pass | **49** | Permanent gold scissors skin and a sparkle on completed wraps. |
> | **Master Wrapper · Launch** | Pass | **99** | Permanent 25% bonus on base coins from correct manual orders. |
> | **Rush Shift 20 · Launch** | Product | **29** | 15 extra coins on each of the next 20 correct manual orders. |
> | Candy Cane Counter | Pass | 79 | Permanent striped counter skin and delivery chime. |
> | Signature Paper Set | Pass | 129 | Snowflake, Plaid, and Velvet gift-display skins. |
> | Display Shelf | Pass | 149 | One extra shelf for displaying completed gifts. |
> | Gingerbread Workshop | Pass | 249 | Permanent gingerbread walls, floor, and shop sign. |
> | Rush Shift 50 | Product | 59 | 15 extra coins on each of the next 50 correct manual orders. |
> | Rush Shift 120 | Product | 119 | 15 extra coins on each of the next 120 correct manual orders. |
> | Confetti Refills | Product | 19 | Five confetti bursts the player can trigger at their display. |
>
> Show the shop after the first upgrade. Count base earnings toward rebirth, stack unused Rush charges, and consume a charge only after a successful delivery. Test receipt retries and rejoining before selling the product. For identical prices across regions, disable Managed Pricing on the passes and leave it off for products. [Roblox developer products](https://create.roblox.com/docs/production/monetization/developer-products) · [Regional pricing](https://create.roblox.com/docs/production/monetization/regional-pricing)
>
> ### 5. Getting seen for $0
>
> Make **four to six clips** and cross-post them to **TikTok and Shorts**, for **8–12 uploads**. Start with the teddy reveal and reuse footage for the first-upgrade and shop-before-and-after clips. Put the exact title in the video and use a separate tracked link in each profile where available. TikTok personal accounts generally need 1,000 followers for a website link. YouTube allows profile links, while Shorts description and comment URLs are non-clickable. [TikTok profile links](https://support.tiktok.com/en/using-tiktok/growing-your-audience/switching-to-a-creator-or-business-account) · [YouTube link rules](https://support.google.com/youtube/answer/13748639)
>
> For scale, one 2026 TikTok sample found a **327-view median** for accounts under 1,000 followers. A separate small-account study reported averages of about **2,429 TikTok views** and **1,290 Shorts views** per post. I'd budget around the low end. At an **assumed** 0.1–0.5% view-to-join rate, **2,000 combined views means 2–10 joins**, **8,000 means 8–40**, and **30,000 means 30–150**. Actual joins can be zero, and only a fraction will qualify for the gate. [TikTok median study](https://www.creafico.com/research/tiktok-benchmark-2026) · [Metricool comparison](https://newsletter.metricool.com/p/we-ve-watched-over-6-million-videos)
>
> Pitch **5–10 small Roblox tycoon creators** a playable wrapping challenge and plan for zero pickups. Paid sponsorships and Roblox ads deliver zero paid reach at $0. For comparison, one November 16+ simulator reported **$54 for 386** general ad plays and roughly **three qualifying players from about 270 ad plays**. That's one developer's result on the general Plays objective. Before posting anywhere, upload a custom thumbnail showing the actual wrapping mechanic. Roblox requires a custom thumbnail for Home recommendation impressions. [Developer campaign report](https://devforum.roblox.com/t/16-game-plays-goal-54-across-3-small-campaigns-my-real-numbers-what-are-yours/4993062) · [Roblox discovery](https://create.roblox.com/docs/discovery)
>
> ### 6. What kills week one and what to test on Dec 18
>
> Check where players drop out. **Few impressions** point to reach. **Impressions with few joins** point to the title or thumbnail. **Joins with few first payouts** point to loading, mobile controls, unclear tickets, or a bug. **Players who upgrade and rarely return** point to weak progression. I'd spend the first week fixing those in that order as the data comes in. Copycats are a lower priority, though looking like every other shop can hurt discovery. [Roblox discovery](https://create.roblox.com/docs/discovery) · [Onboarding funnels](https://create.roblox.com/docs/production/analytics/funnel-events)
>
> **The one Dec 18 test is an uncoached mobile run from share link to saved upgrade.** Send the real link to five first-time players on phones. Watch them join, wrap, get paid, buy the Stock Rack, leave, and rejoin. My release bar would be **four of five getting paid within 60 seconds and upgrading within 90 seconds, with zero blockers or lost upgrades**. If it fails, fix the first failure you can reproduce before adding another offer or holiday feature.

**Taken from ChatGPT:**
- First 60 seconds, upgrade table, rebirth rule, teddy clip, the Dec 18 test bar, the week-one diagnosis order, Share Links per channel, funnel events, Rush Shift product rules (all now in `DESIGN.md` / `PLAN.md`).
- Skip the 50,000 Robux expedited review for now.
- "Qualify for Kids and Select" ads as the paid backup (owner-funded only).

**Changed by Claude (Nov 28):**
- **Beta earlier:** target Dec 5 to 7 with just the base loop, not Dec 10 to 12; every day counts toward the 60-day window, and ChatGPT's own ad example (~3 qualifying from ~270 plays, ~1%) implies thousands of joins.
- **Monetization less cosmetic:** 7 of its 10 offers were skins. Sims earn most from convenience passes, so launch with **Auto-wrap, 2x Cash, Master Wrapper** and the **Rush Shift** product; cosmetics follow in phase 2.
- **Not verified by Claude:** the 1,000 Robux fee, the Manage Audience counter details, the 48-hour clock and 90-day refund details, Managed Pricing advice, and the TikTok/Shorts view numbers.

## ChatGPT's full design: "Gift Wrap Rush" (Nov 28, 2026)

The owner had ChatGPT map out the game it would make. Saved verbatim as `docs/CHATGPT-DESIGN.md` (reference only). Claude merged it into the final spec in `docs/DESIGN.md`; the full list is in the `PLAN.md` decisions log (Nov 28).

**Taken:** the name, the first-session ledger with the teddy as scripted order 3, Bench and Express Counter, six recipes and the Sleigh Parcel, symbol-and-word swatches, no-penalty wrong wraps, the 60-second personal Rush, showcase and mastery, earned cosmetics, palette, interface map, state ownership, acceptance checks, funnel, marketing assets, the handoff note and the usage-limit workflow.

**Changed by Claude:** kept the Apprentice idle loop and a one-time New Season at the end of the Gift Shop (ChatGPT put prestige after a Department Store and 8,000 Coins); kept the convenience passes (2x Cash, Auto-wrap) next to its Master Wrapper, Gold Scissors and Extra Tips; one end date (`EVENT_END`, Jan 3) instead of a separate Dec 31 Sleigh window; cut the street, Stamps, properties and extra offers to January to fit finals week and the owner's time.

**Not verified by Claude:** its revenue planning math and the OpenAI/Claude usage-limit and reset details it linked.
