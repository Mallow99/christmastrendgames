# Chat 2: Christmas gift-wrapping shop sim (two phases)

Paste into a new agent chat on this repo after chat 1 has pushed the base. Phase 1 is the 16+ beta build (target playable Dec 5 to 7, no later than Dec 10 to 12). Phase 2 is the Dec 19 holiday update. Run phase 1 now; run phase 2 once the beta is live.

## Phase 1

```
Read AGENTS.md, docs/PLAN.md, docs/DESIGN.md and docs/TASKS.md first and follow AGENTS.md's hard rules. On a new branch called shop-sim, add a core loop module to the existing base (read its README; use only the base's systems for money, saving, passes, analytics and UI). The game is a Christmas gift-wrapping shop sim in the Empire style. Build docs/TASKS.md section W, W1 to W9, exactly to docs/DESIGN.md:
- Customers walk in with an order ticket showing paper and ribbon icons; the player taps the choices (and can change them), taps Wrap, sees the box fold and the bow snap on, and delivers for coins.
- First 60 seconds: spawn at the counter with a customer already waiting; ticket 1 is red paper and gold ribbon for 20 coins; ticket 2 has different choices for 20; the first two orders are untimed; by about 60 seconds the player can buy the 40-coin Stock Rack.
- Upgrades: Stock Rack 40 (orders pay 25), Pattern Board 125 (35), Quick Fold 300 (45, shorter animation), Second Counter 750 (visible queue, premium orders worth 60), Apprentice 1,250 (handles basic orders while you wrap premium ones).
- First rebirth after hiring the Apprentice and earning 3,000 base coins from manual orders that run, target 12 to 18 minutes; show what resets before confirming; run cash and fixtures reset; cosmetics, passes and unused product charges carry over; reward a permanent 10% manual-order bonus and the Starlight wrap design.
- Launch offers, fixed-price only, IDs from config: 2x Cash pass, Auto-wrap pass (basic orders at all your counters complete automatically), Master Wrapper pass (+25% base coins on correct manual orders), Rush Shift 20 product (+15 coins on each of the next 20 correct manual orders; charges stack, are consumed only after a successful delivery, survive rebirth). Show the shop only after the first upgrade.
- Log the 10 onboarding funnel steps from docs/DESIGN.md.
- A scripted oversized-teddy premium order (+60, giant bow) that I can trigger on demand for recording the TikTok clip.
Put every pacing number in the tuning config. Mobile first, large touch targets. No paid random items. Push small commits, tick tasks in docs/TASKS.md, and finish with a summary of what I need to do in Studio and Creator Hub, plus the mini mobile test from docs/PLAN.md.
```

## Phase 2 (holiday update, ship Dec 19)

```
Read AGENTS.md, docs/PLAN.md, docs/DESIGN.md and docs/TASKS.md first. On a branch called holiday off shop-sim, build docs/TASKS.md section H, H1 to H5: limited items and countdowns driven by EVENT_END, snow and Christmas styling, Santa as a rare customer who tips huge, 3 location tiers (small shop, mall kiosk, Santa's Workshop) with higher-value orders, the Christmas Eve rush event (Dec 24), a free limited present on Dec 25, Dec 26 to 28 offers, and the phase 2 offers from the "Later" table in docs/DESIGN.md starting with VIP Customers and the limited cosmetic pass. Any random reward must be free and not buyable, or follow AGENTS.md's paid-random-item rules. Push small commits, tick tasks, and finish with a summary including the Dec 18 test checklist.
```
