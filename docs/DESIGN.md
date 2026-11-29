# DESIGN: Gift Wrap Rush (final spec)

Working title: **Gift Wrap Rush**. Roblox, free to play, phones first. Locked Nov 28, 2026 from ChatGPT's design (`docs/CHATGPT-DESIGN.md`, reference only) merged with the earlier repo plan. **This file wins** wherever the two differ.

Every number here is a **starting guess**. All of them live in one tuning config (`Tuning`), never hard-coded.

## The pitch

You run a tiny gift shop. A customer hands you a picture ticket; you match the paper and ribbon and tap **Wrap**. The gift folds up, the bow lands, the customer pays. **The third order is the pitch:** after two ordinary gifts and your first fixture, a teddy bear bigger than the counter lands in front of you, the paper shoots up, the giant bow locks in, and a teddy-shaped parcel stands where the bear was. That's the first clip.

Three design priorities:

1. A fresh player wraps and gets paid on a phone with **two selections and one confirmation**.
2. Every upgrade **changes what the player sees or does at the counter** and unlocks a gift worth showing off.
3. After the teddy, the player chooses: another order, a **Rush** score, or saving for the next fixture. Every path works with one player online.

## December scope

One owned **Gift Shop**, four fixtures (Stock Rack, Wrapping Bench, Express Counter, Apprentice), six recipes plus the holiday **Sleigh Parcel**, a personal 60-second **Rush** mode, a **showcase shelf** with mastery, earned cosmetics, a one-time **New Season** prestige, and a five-item fixed-price store.

**Cut to January** (designs kept in `docs/CHATGPT-DESIGN.md`, tasks in `docs/TASKS.md` → Later): the neighborhood street, Shopping Stamps and Last-Minute List, Market Stall, live commissions, Neighborhood Rush, Toy Workshop and Department Store properties, other cosmetic passes, larger Extra Tips packs.

## The counter

- The avatar **stays put** at the counter through the whole interaction. Fixed camera shows the ticket, the gift, the paper row, the ribbon row, **Wrap** and Coins.
- The customer is stationary with a short fade or step between tickets (one rig, three poses: wait, reach, lift). Walking NPCs can come later.
- Up to **three papers and three ribbons** on screen at a time. Swatches show **a symbol and a word** as well as a color, so a color-blind player can match a snowflake or the word "Cream".
- Selecting paper or ribbon previews it on the parcel. Either choice can be changed before Wrap.
- **Wrong wrap** (normal orders): the wrong field is highlighted, the ticket stays, nothing is lost. Fix it and press Wrap again. No penalty ever.
- Accepted order: wrap animation (about **0.9 s**, 0.7 s after the Bench), pays **once**, next ticket loads. Rapid or duplicate taps never pay twice.
- Tutorial cues on the first two tickets: highlight the paper row, then the ribbon row, then Wrap; each cue disappears after the action. Ticket 3 uses no cues.

### Recipes

A recipe defines its object, paper, ribbon, unlock, display version and base value. Tickets point at recipes. The same recipe can appear in a normal order, a Rush set or the showcase.

| Gift | Paper | Ribbon | Unlock | Base Coins |
|---|---|---|---|---:|
| Boxed Toy | Cranberry | Gold Star | Order 1 | 20 |
| Cookie Tin | Cream Snow | Red Bow | Order 2 | 20 |
| Oversized Teddy | Pine Plaid | Gold Star | Stock Rack, scripted order 3 | 25 |
| Sled Kit | Pine Plaid | White Loop | Stock Rack | 25 |
| Scarf Box | Cream Snow | White Loop | Wrapping Bench | 25 |
| Ribbon Tower | Cranberry | Red Bow | Express Counter | 30 |
| Sleigh Parcel (holiday) | Cranberry | Gold Star | After Stock Rack, Dec 19 to `EVENT_END` | 30 |

Swatches: **Cranberry** (diagonal stripe on red), **Cream Snow** (snowflake stamp on cream), **Pine Plaid** (green crosshatch); **Gold Star** (gold band, star knot), **Red Bow** (cranberry band, double loop), **White Loop** (ivory band, single loop). Each icon repeats on the ticket, the controls and the preview.

Normal-shift order flow: scripted tutorial (orders 1 and 2), scripted teddy (order 3, right after the Rack), and the first appearance of each new recipe is scripted to come next. After that, rotate known recipes in a predictable mix.

## First session ledger

| Step | Coins after |
|---|---:|
| Order 1, Boxed Toy, +20 | 20 |
| Order 2, Cookie Tin, +20 | 40 |
| Buy **Stock Rack** (40) from the in-world upgrade tile | 0 |
| Order 3, **Oversized Teddy**, +25 (auto-mastered, display copy goes on the shelf) | 25 |
| **Route A:** first Rush, 4 correct (20+25+20+30 = 95) + first-clear 30 | 150 |
| Buy **Wrapping Bench** (120) | 30 |
| **Route B (skip Rush):** orders paying 25, 25, 20, 25 from 25 | 120 |
| From 30 after the Bench: ten orders on a 20/25/25 cycle (230) | 260 |
| Buy **Express Counter** (250) | 10 |

Targets: first payout within **20 s**, Rack within **60 s**, teddy done by about **90 s**. Keep the next fixture's price visible at all times.

## Fixtures (Gift Shop)

| Fixture | Cost | Visible change | Gameplay change |
|---|---:|---|---|
| Stock Rack | 40 | Paper rack and stacked boxes appear behind you | Unlocks the teddy, Sled Kit and patterned recipes; first shelf slot; opens the store tab |
| Wrapping Bench | 120 | Wider worktop with roller and ribbon rail | Unlocks Scarf Box and taller/wider silhouettes; normal wrap animation 0.9 s → 0.7 s (Rush keeps 0.9 s for everyone) |
| Express Counter | 250 | Brass bell, pickup lane, two order spots | Shows a **preview of the next normal order**; unlocks Ribbon Tower |
| **Apprentice** | ~600 | An apprentice works a side table | Auto-handles **basic** orders slowly (one every ~12 s, base value) while you're away from the counter or idle. The idle loop. Never touches scripted or first-appearance orders, and stops during Rush. In-game only, no offline earnings. |

Each fixture is a model swap or a preplaced model coming into view. No moving physics parts in December.

"Basic order" means any normal order for an already-known recipe (not tutorial, teddy, first appearance or Sleigh Parcel).

## Rush mode (personal, 60 seconds)

- Unlocks after the teddy and the Rack. Optional; untimed normal orders stay available.
- Same controls, **six tickets in a fixed sequence**, 60-second timer that starts when the first ticket is ready. The next ticket can appear while the last parcel slides out.
- A wrong choice gives feedback and costs only the time to fix it. Nothing carries into the shop except confirmed payouts.
- First set pays **20, 25, 20, 30, 25, 20** (base values only; the 30 is a Ribbon Tower preview even before the Express Counter).
- **4 correct** in a run → one-time **30-Coin first-clear** reward. **6 of 6** → Silver Bow nameplate.
- Score: correct deliveries, then time to the last correct delivery (tie-break). Personal best saved **per set**. No leaderboards in December.
- Ends at ticket six or the server deadline. Only handoffs accepted before the cutoff pay. Confirmed ones survive a disconnect. First-clear can never repeat.
- **No progression boost applies to Rush**: not 2x Cash, Master Wrapper, Extra Tips, Auto-wrap, Apprentice or the New Season bonus. Rush uses the fixed 0.9 s animation for everyone.
- Later sets rotate from a short published schedule (post-launch).
- If time is tight, the first Rush can reuse the tutorial tickets on a timer with a result card.

## Showcase, mastery and earned cosmetics

- **Mastery:** a recipe is mastered after **3 correct manual normal deliveries**. The first teddy is mastered automatically. Rush, Apprentice and Auto-wrap deliveries don't count.
- Each mastered recipe adds an exact miniature to the **showcase shelf**. Sleeve, ribbon and lighting of a mastered piece can be changed through a small preview picker. A newly unlocked gift shows its name and how to earn its display version.
- Display choices are saved and equipped through server-side entitlement checks.

| Slot | Starter | Earned (exact unlock) |
|---|---|---|
| Scissors | Steel | Mint Handle: first 5 correct deliveries. Bronze Shears: first cleared Rush. Gold Scissors: pass |
| Counter trim | Pine | Plaid: Stock Rack |
| Counter prop | Empty stand | Holiday Bell: deliver one Sleigh Parcel. Founder Plaque: New Season |
| Apron | Forest green | Cream: 5 Gift Shop recipe masteries |
| Nameplate | Plain Wood | Silver Bow: a 6-of-6 Rush |
| Showcase | Empty shelf | One miniature per mastered recipe |
| Wrap finish | Plain kraft | Starlight: New Season. Display only, so paper and ribbon stay readable in play |

Sleigh Parcel: delivering it once adds the Sleigh display piece and the Holiday Bell. Both stay owned after `EVENT_END`.

## New Season (one-time prestige)

- Available at the end of the Gift Shop: **Apprentice owned + 2,000 base Coins earned since buying the Apprentice**. Base Coins means order values before 2x Cash, Master Wrapper and Extra Tips, so a pass never shortcuts it. Show it as a progress bar. Target about **15 minutes** of play from first join.
- Preview the exact result before confirming.
- **Resets:** Coins and fixtures. The player restarts at the starter shop with the tutorial skipped.
- **Keeps:** passes, cosmetics, mastery and the showcase, Rush personal bests, unused Extra Tips charges.
- **Grants:** permanent **+10% manual payout** (of base, rounded down, normal orders only), the **Founder Plaque**, and the **Starlight** wrap finish.
- One New Season only in December. A repeatable ladder needs its own tuning test.

## Store (launch, fixed-price only)

The store is its own tab, opened after the first earned upgrade (Stock Rack). Offer cards may appear **between orders** (after the Rack, after a Rush result), never over the wrap controls and never during Rush. Show the price returned by `MarketplaceService`, not a hard-coded number. Each offer shows a preview or the exact charges left.

| Offer | Type | Robux | Exactly what it grants |
|---|---|---:|---|
| **2x Cash** | Pass | 99 | Doubles base Coins on normal orders (manual, Auto-wrap, Apprentice). Not Rush, not milestone rewards |
| **Auto-wrap** | Pass | 79 | A counter toggle: while you stand at the counter, basic orders complete themselves at full manual speed (~3 s each). Scripted and first-appearance orders still need you. Off in Rush |
| **Master Wrapper** | Pass | 99 | +25% of base Coins on correct **manual** normal orders, rounded down |
| **Gold Scissors** | Pass | 49 | Cosmetic: gold tool finish and a small gold flash when the bow lands |
| **Extra Tips 20** | Developer product | 29 | 20 charges, each +15 Coins on the next correct **manual** normal order (exactly 300 bonus Coins). Charges stack across purchases, persist through rejoin and New Season, and are used only when a validated manual normal order pays out |

Renamed from "Rush Shift" so it doesn't clash with Rush mode. No random draws, no paid luck, no Coin packs anywhere.

### Payout and stacking rule (additive)

Normal manual order:

```
payout = base
       + base                    (if 2x Cash)
       + floor(base * 0.25)      (if Master Wrapper)
       + floor(base * 0.10)      (if New Season done)
       + 15                      (if an Extra Tips charge is active; consumes one)
```

Auto-wrap and Apprentice orders: `base + base (if 2x Cash)` only. Rush: `base` only.

Worked examples, 25-Coin order:

| Owns | Payout |
|---|---:|
| Nothing | 25 |
| 2x Cash | 50 |
| Master Wrapper + Tips charge (ChatGPT's example) | 25 + 6 + 15 = **46** |
| 2x Cash + Master Wrapper + Tips charge | 25 + 25 + 6 + 15 = **71** |
| All of the above + New Season | 25 + 25 + 6 + 2 + 15 = **73** |
| Auto-wrap order with 2x Cash | 50 |
| Rush ticket with every pass | 25 |

### 2x Cash and Auto-wrap interplay

- Both can be owned. Auto-wrap orders get the 2x Cash doubling but not Master Wrapper, Extra Tips or the New Season bonus, and don't count toward mastery.
- With Auto-wrap on and the player at the counter, Auto-wrap handles basic orders and the Apprentice idles. Away from the counter, the Apprentice works at its slower pace.
- Auto-wrap pauses on scripted or first-appearance tickets and waits for the player. The player can toggle it off and wrap by hand at any time.

## Art direction

Miniature holiday shop, warm interior, rounded wood, toy-like geometry, matte paper, readable silhouettes. Build the everyday shop first; snow, window lights, garland and the sleigh are a **separate seasonal layer** so the room works in January.

| Use | Palette |
|---|---|
| Walls and ticket panels | Warm ivory `#F4E7D4`, dark ink `#302721` |
| Wood and shelves | Walnut `#6B4338`, pine `#28534C` |
| Holiday trim | Cranberry `#AC3B47`, pine green, amber `#E8AD54` |
| Action and feedback | Deep green on ivory for selected/confirmed, amber coin feedback, shape or text for an incorrect choice |

- One modular kit: wall, door, window, counter, lamp, sign, shelf, crate. Plot about 14 × 14 studs. Fix the gift zone, customer spot, display area and camera anchor before final art.
- One light rig per interior. Strong particles only for milestones. Reduced-effects setting keeps paper, ribbon and parcel readable.
- Wrap animation: sheet up and over, brief pause, ribbon snaps, swap to the wrapped mesh. The teddy uses a static pose and a rig-free swap. Soft paper sound, stronger bow snap, small register bell. Sound and haptics optional.
- Shared parcel meshes: cube, flat tin, soft tall parcel, wide box, long box, tiered parcel, plus a recognizable teddy.

### Interface map

| Screen | Must fit | Default action |
|---|---|---|
| Counter | Ticket above/left of the gift, paper row, ribbon row, Wrap, Coins; clear of Roblox mobile controls and phone cutouts | Read ticket, tap two matches, Wrap |
| Fixture prompt | Price, short benefit, preview; outside the Wrap button's touch area | Buy the next fixture |
| Rush result | Correct deliveries, personal best, first-clear award, Try again, Back to shop | Retry or return |
| Showcase | Mastery track, shelf, available and locked styles with preview | Put a mastered gift on the shelf |
| Store | Preview, named contents, platform price, charges left | Inspect and buy through Roblox |
| New Season | Progress bar, exact reset preview, rewards | Confirm or cancel |

Large spaced touch targets (at least 44 px equivalent), no modal over the parcel unless the player opened it, test landscape and a small phone. Essential text and error states live in the UI; sound and vibration only reinforce them.

## Marketing assets

- **Icon:** huge teddy face and a red parcel edge against a walnut counter; crop for small squares; a second variant with the finished bow. Use the real model.
- **Thumbnail:** teddy centered, paper halfway through the fold, human-scale counter beside it, warm shop behind. Absurd scale reads without text. One original custom thumbnail (required for Home recommendation impressions).
- **10-second clip:**

| Time | Shot |
|---|---|
| 0–2 s | Teddy arrives next to a normal-size box |
| 2–5 s | Two taps and Wrap |
| 5–8 s | The fold and the bow snap |
| 8–10 s | Customer lifts the parcel, the real **+25** pops, exact title on screen |

- Secondary clips, one hook change at a time: fixture before/after, a close 60-second Rush finish, the Apprentice running the shop, the New Season Starlight reveal. Vertical footage from the fixed camera with the controls visible.

## State ownership

| State | Owner | Behavior |
|---|---|---|
| Content definitions | Versioned data module (recipes, materials, fixtures, prices, dates, offer ID map) | Stable IDs across versions so saves survive; tune values without changing IDs |
| Active order | Server session | One authorized payout per order; client only presents and sends choices; wrong or cancelled choices keep order and balance |
| Rush | Server session; best score and first-clear saved | Ends at server deadline or ticket six; confirmed payouts survive rejoin; first-clear grants once |
| Player progression | ProfileStore profile: Coins, tutorial step, fixtures, mastery, cosmetics, New Season flag, base-Coin counter, receipts, Extra Tips charges | Rejoin restores the last confirmed state; duplicate input and receipt retries reuse outcomes; a failed profile load blocks spending and progress cleanly |
| Purchases | Roblox pass ownership; durable receipt records for products | Grant once per transaction; paid grants survive exit, reconnect and New Season |

Use a separate test experience or isolated test data for persistence checks. Unfinished features sit behind config flags with safe defaults so the live game stays playable.

## Acceptance checks

| Check | Expected |
|---|---|
| First orders, Rack, teddy | Balances 20, 40, 0, 25. Rack appears once; teddy is order 3 and auto-mastered |
| Wrong paper, corrected, rapid taps | Ticket stays; the correct wrap pays base once and loads one new ticket |
| Four-correct first Rush | 95 handoff Coins + 30 first-clear; 25 → 150; buy Bench, keep 30 |
| Skip Rush | From 25, orders 25, 25, 20, 25 reach exactly 120 |
| Express Counter | From 30, ten orders at 20/25/25 reach 260; buy Express, keep 10; next-order preview shows |
| Rush cutoff or disconnect | Only pre-cutoff handoffs pay; confirmed ones remain on rejoin; first-clear never repeats |
| Rush ignores boosts | With all four passes, New Season and Tips charges, Rush tickets pay base only and use no charges |
| Apprentice | Handles only basic orders at ~12 s each when the player is away or idle; stops during Rush; earns nothing offline |
| New Season gate | Bar counts base Coins after the Apprentice only; 2x Cash doesn't speed it; preview matches the result |
| New Season result | Coins and fixtures reset; passes, cosmetics, mastery, showcase, Rush bests and unused charges kept; +10% manual bonus, Founder Plaque and Starlight granted once |
| 2x Cash + Auto-wrap | Auto order on a 25 recipe pays 50; no Tips charge used; no mastery progress; Apprentice idles while Auto-wrap runs |
| Stacking | 25-Coin manual order with 2x Cash, Master Wrapper, New Season and a charge pays 73 and uses one charge |
| Extra Tips retry | One fulfilled receipt grants 20 charges once; a cancelled prompt grants none; charges survive restart, update and New Season |
| Exact-balance purchase | Buying at exactly the price works; repeating a consumed upgrade action charges nothing |
| Phone rejoin, slow device | Fresh player orders, buys the Rack, leaves, rejoins with Rack and balance; ticket readable; every button tappable |
| Sleigh Parcel | Appears only Dec 19 to `EVENT_END`; one delivery grants the Sleigh display and Holiday Bell once; both stay after the event |

## Analytics

Onboarding funnel (`AnalyticsService:LogOnboardingFunnelStepEvent`), in order:

1. Spawn ready
2. First ticket shown
3. First selection made
4. First successful wrap
5. First payout
6. Second payout
7. Stock Rack bought
8. Teddy completed
9. Player starts another order or a Rush
10. Store opened
11. Rejoined (next session)

Custom events as features ship: purchase prompt shown, purchase confirmed, Rush started, Rush cleared, Bench/Express/Apprentice bought, New Season taken, Auto-wrap toggled, save or order error. Log the build version. Report denominators beside percentages.

Week-one diagnosis order: few impressions → reach; impressions but few starts → title/thumbnail; drop before first payout → clarity, controls, blockers; drop after two orders → the teddy or Rack comes too late; good first sessions but weak next-day return → reasons to come back (next recipe, Rush, New Season).

## If the build slips

Protect, in order: the wrap interaction, four or more good recipes, the 40-Coin Rack, the teddy reveal, one meaningful next unlock, and reliable saves. Easiest to push past launch: Apprentice, New Season, the showcase picker, and any offer that hasn't passed its purchase test.

## Open questions (owner decides)

- Final title (working: Gift Wrap Rush)
- `EVENT_END`: Jan 3 (current) or Jan 1, 2027
- Pass display name "2x Cash" vs "2x Coins" (the currency is Coins)
