# Chat 2: Gift Wrap Rush loop, Rush, store and holiday update

Paste into a new agent chat on this repo after chat 1 has merged B1 to B4. Part 1 is the 16+ beta and the Gift Shop (target beta Dec 5 to 7, no later than Dec 10 to 12). Part 2 is the Dec 19 holiday update. Run part 1 now; run part 2 once the beta is live. Nothing ships Dec 15 to 17.

## Part 1: Gift Shop, Rush and store (sections W, R, C, M)

```
Read AGENTS.md, docs/PLAN.md, docs/DESIGN.md and docs/TASKS.md first and follow AGENTS.md's hard rules. docs/DESIGN.md is the final spec; docs/CHATGPT-DESIGN.md is reference only. Add the Gift Wrap Rush loop module to the existing base (read its README; use only the base's systems for Coins, saving, offers, analytics and UI). Work on branches named shop-sim/<task>. Build docs/TASKS.md sections W, R, C and M in that order, Beta-tagged tasks first, exactly to docs/DESIGN.md:
- Counter: avatar stays put, fixed camera, stationary customer, picture ticket. Pick paper, pick ribbon, preview, change either, tap Wrap. Swatches show a symbol and a word. Server validates; a wrong wrap highlights the wrong field and keeps the ticket, no penalty; one payout per order; 0.9 s wrap animation.
- First minute: spawn at the counter with a customer waiting; order 1 Boxed Toy 20 and order 2 Cookie Tin 20 with disappearing cues; in-world Stock Rack tile at 40; order 3 is the oversized teddy for 25, auto-mastered, triggerable on demand for recording.
- Recipes and fixtures: the six Gift Shop recipes (Sleigh Parcel built but flagged off until Dec 19); Stock Rack 40, Wrapping Bench 120 (0.7 s animation), Express Counter 250 (next-order preview), Apprentice about 600 (basic orders only, ~12 s each while the player is away or idle, stops in Rush, no offline earnings).
- Showcase: mastery at 3 correct manual normal deliveries, shelf miniatures, preview picker, the earned cosmetics table.
- New Season: one time, Apprentice + 2,000 base Coins after buying it, progress bar, exact preview, resets and keeps per DESIGN.md, grants +10% manual payout, Founder Plaque and Starlight.
- Rush: six fixed tickets (20, 25, 20, 30, 25, 20) on a 60 s server timer, base pay only, 30-Coin first clear at 4 correct, Silver Bow at 6 of 6, personal best per set, safe cutoff and reconnect.
- Store: 2x Cash 99, Auto-wrap 79, Master Wrapper 99, Gold Scissors 49 (passes), Extra Tips 20 for 29 (product), IDs from config, price from MarketplaceService, additive stacking per DESIGN.md, no boosts in Rush, offers only between orders and never during Rush.
- The 11 funnel steps and the custom events; the icon, thumbnail and docs/CLIPS.md.
Put every number in Tuning. Mobile first, 44 px+ touch targets. No paid random items. Check each task against the DESIGN.md acceptance checks. Push small commits, tick tasks, and finish with the AGENTS.md handoff note, what I need to do in Studio and Creator Hub, and the mini mobile test from docs/PLAN.md.
```

## Part 2: holiday update (section H, ship Dec 19)

```
Read AGENTS.md, docs/PLAN.md, docs/DESIGN.md and docs/TASKS.md first. On branches named holiday/<task>, build docs/TASKS.md section H: the seasonal layer (snow, window lights, garland, sleigh, delivery music sting) as a separate layer behind a flag until EVENT_END; the Sleigh Parcel (Cranberry + Gold Star, 30 Coins, after the Rack, Dec 19 to EVENT_END) whose first delivery grants the Sleigh display and the Holiday Bell, kept after the event; and a countdown to EVENT_END. Don't build anything from Later. Fix anything open from the C and W acceptance checks first. Push small commits, tick tasks, and finish with the AGENTS.md handoff note and the Dec 18 five-phone test checklist from docs/PLAN.md.
```
