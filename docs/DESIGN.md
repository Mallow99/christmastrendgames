# DESIGN: Christmas gift-wrapping shop sim

Working title: TBD (keep "Christmas" in the name). All numbers are **starting targets**; put them in one tuning config and change them from playtest data.

## Core loop

Customer walks in with an order ticket → player picks the paper and ribbon shown on the ticket → taps **Wrap** → box folds, bow snaps on → customer takes the gift and pays coins (Cash) → player buys upgrades, counters and staff → more and better orders → rebirth into a bigger shop. Empire-style growth: counters, staff, decorations, later new locations.

## First 60 seconds

- Spawn the player **at the counter with a customer already waiting.**
- Ticket 1 says **red paper, gold ribbon** and shows both as icons.
- Within ~20 seconds: tap paper, tap ribbon, tap **Wrap**, watch the fold and bow, deliver → **+20 coins**.
- Ticket 2 changes the choices and pays another 20.
- By ~60 seconds the player can afford the **40-coin Stock Rack** and sees the next order pay more.
- Large touch targets. Players can change selections before wrapping. **The first two orders are untimed.**
- Open the shop UI (passes) only **after the first upgrade**, not before.

## Upgrades (phase 1)

| Upgrade | Cost (coins) | Effect |
|---|---:|---|
| Stock Rack | 40 | Adds paper patterns. Orders pay 25. |
| Pattern Board | 125 | New paper-and-ribbon combinations. Orders pay 35. |
| Quick Fold | 300 | Shorter wrap animation. Orders pay 45. |
| Second Counter | 750 | Visible queue; premium orders worth 60. |
| Apprentice | 1,250 | Handles basic orders while you wrap premium ones. |

Wrong wrap (picked the wrong paper or ribbon): pick a rule and keep it simple, e.g. half pay and the customer still leaves happy. Never punish in the first two orders.

## First rebirth

- Unlocks after hiring the Apprentice **and** earning **3,000 base coins from your own (manual) orders** this run. Roughly 63 wraps; **12 to 18 minutes** as the playtest target.
- Show exactly what resets **before** the player confirms.
- **Resets:** run cash and fixtures (upgrades, counters, staff).
- **Keeps:** cosmetics, passes, unused product charges.
- **Reward:** permanent **+10% manual-order bonus** per rebirth (tune), plus a named **Starlight** wrap design.
- Count **base** earnings (before pass multipliers) toward the rebirth requirement, so buying 2x Cash doesn't shortcut the progression curve.

## Phase 2 (holiday update, Dec 19)

- Countdown on everything limited, snow on the shop, Christmas music sting on delivery.
- **Santa** as a rare customer who tips huge.
- 3 location tiers (small shop → mall kiosk → Santa's Workshop), each with higher-value orders.
- Christmas Eve rush event (Dec 24), a **free** limited present on Dec 25, gift-card-week offers Dec 26 to 28.
- Limited-time fixed-price cosmetic pass, on sale until `EVENT_END` (limited/seasonal passes converted ~2.1x better than permanent ones in Q4 2025, per ROLearn).
- Daily reward streak, leaderboards (from the base).
- Any random reward (mystery present) must be **free and not buyable**, or follow the paid-random-item rules in `AGENTS.md`.

## The 10-second clip (first TikTok/Short)

Make the **first premium ticket an oversized teddy bear**, built as a scripted order using the same taps.

| Time | Shot |
|---|---|
| 0–2 s | The teddy fills the counter; the order ticket pops up |
| 2–5 s | Two quick selections |
| 5–8 s | Paper snaps around the teddy; a giant bow lands |
| 8–10 s | Customer lifts the gift, **+60** pops; exact game title stays on screen |

Clip shot list after that: first upgrade (Stock Rack → pay jump), shop before/after (counter 1 vs full shop), Santa customer tip, rebirth into Starlight wraps.

## Onboarding funnel events

Log with `AnalyticsService:LogOnboardingFunnelStepEvent` in this order:

1. Joined
2. First order shown
3. First selection made
4. First wrap completed
5. First payout
6. Second payout
7. First upgrade bought
8. Shop UI opened
9. First purchase prompt shown
10. Rejoined (next session)

## Monetization

All fixed-price. Prices are **starting guesses**, anchored on Barber Empire's ladder (Everything Bundle 399, VIP 149, 2x Cash 99, many at 49 to 79, helpers at 39 to 49). Owner creates passes and products in Creator Hub; code reads IDs from config.

### Launch set (beta and Dec 19)

| Offer | Type | Robux | Grants |
|---|---|---:|---|
| **2x Cash** | Pass | 99 | Doubles all coins earned |
| **Auto-wrap** | Pass | 79 | Basic orders at your counters complete automatically, including while idle in-game (the paid, every-counter version of the Apprentice) |
| **Master Wrapper** | Pass | 99 | Permanent +25% base coins on correct manual orders |
| **Rush Shift 20** | Product | 29 | +15 coins on each of the next 20 correct manual orders |

Rules: decide whether multipliers stack additively or multiplicatively and document it here (additive is safer for pacing). Rush charges stack, are consumed only after a successful delivery, and survive rebirth. Test receipt retries and rejoining before selling the product.

### Later (phase 2 and after, add as lineup firms up)

| Offer | Type | Robux | Grants |
|---|---|---:|---|
| VIP Customers | Pass | 149 | More premium orders, bigger tips, VIP tag |
| Skip Wait | Product | 25 | Skips a restock or customer wait timer (only if a timer exists) |
| Cash packs | Product | 49 / 99 / 249 / 499 | Coin bundles (makes coins Robux-buyable: no random items for coins) |
| Gold Scissors | Pass | 49 | Gold scissors skin and a sparkle on completed wraps |
| Candy Cane Counter | Pass | 79 | Striped counter skin and delivery chime |
| Signature Paper Set | Pass | 129 | Snowflake, Plaid and Velvet gift-display skins |
| Display Shelf | Pass | 149 | One extra shelf for displaying completed gifts |
| Gingerbread Workshop | Pass | 249 | Gingerbread walls, floor and shop sign |
| Santa's Sleigh (limited) | Pass | 149 | Limited-time cosmetic bundle, on sale until `EVENT_END` |
| Rush Shift 50 | Product | 59 | +15 coins on each of the next 50 correct manual orders |
| Rush Shift 120 | Product | 119 | +15 coins on each of the next 120 correct manual orders |
| Confetti Refills | Product | 19 | Five confetti bursts at your display |
| Everything Bundle | Pass | 399 | All permanent passes (add once there are 4+ passes) |

Prompt purchases at the useful moment (after a slow order, after the first premium order) rather than only in a shop menu; in-context prompts convert 3 to 5x better (ROLearn). ChatGPT suggested disabling Managed Pricing on passes for identical prices across regions; unverified, owner decides in Creator Hub.

## Open design questions (owner decides)

- Final game title
- Wrong-wrap penalty
- Multiplier stacking rule
- Event end: Jan 1 or Jan 3
- Whether to add a free (non-buyable) mystery-present roll in phase 2
