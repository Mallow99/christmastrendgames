# SHOPSIM: the walkable restart (draft for the owner)

> **Superseded by `docs/BIBLE.md`** (Nov 29): the game bible reconciles this draft with the owner's later answers (supplier by computer, physical wrapping with carried supplies, start screen and cutscene, loans, co-op).

**Status:** draft, Nov 29 (day 2). It replaces the fixed-counter design. The owner rejected that design after the preview video: "This isn't a Roblox game, it's an incremental game."

**Owner direction:**
- You move around.
- Customers come in, and you show them gifts and wrap them.
- You stock your own shelves.
- You can go outside: a road, other buildings.
- The shop is bigger.
- The run is a roguelite: you're meant to go bankrupt eventually, then restart with permanent upgrades.
- Graphics stay placeholder until Blender.

Items marked *(proposal)* are Claude's and need the owner's yes.

## What the reference games do

The "Empire" shop-sim wave from `RESEARCH.md` §5, from official pages and fan guides (Nov 2026):

| Game | Core loop | Worth taking |
|---|---|---|
| **Barber Empire** | Cut hair with tools; each cut is filmed for social media to attract customers. Build the shop, hire barbers, unlock better tools. | Rare customers with glowing auras. Co-op with a friend. |
| **Build a Bakery** | Buy ingredients at the Market, mix, bake, stock the Display Case, collect at the register. Press E to interact; Build Mode. | Customers buy only what's on display. A separate market place you go to. |
| **Run a Christmas Tree Lot** | Order trees, stock them where customers can reach, sell. Reputation brings more shoppers. Hire workers. | Christmas theme and the same order → stock → sell loop. Six players per server. |
| **Warnetopia** (internet café) | Buy PCs, upgrade, hire cashiers and technicians, cook and deliver food, decorate. A city to explore. | Staff roles, expanding the space, decorating. |

**The shared loop:** walk around your own place, get stock, put it out, serve customers in person, earn reputation, hire helpers, expand. Interactions are walk-up prompts ("press E" or tap on phones), not menus.

## The world *(proposal)*

```
                         THE STREET (shared, up to 6 players)
 ┌────────────┐  ┌────────────┐  ┌────────────┐        ┌──────────────────┐
 │  Shop 1    │  │  Shop 2    │  │  Shop 3    │  ...   │ SUPPLIER DEPOT   │
 │ (a player) │  │ (a player) │  │ (a player) │        │ buy crates here  │
 └─────┬──────┘  └─────┬──────┘  └─────┬──────┘        └────────┬─────────┘
═══════╪═══════════════╪═══════════════╪═══════════════════════════╪════════ road
   customers walk along the sidewalk and into whichever shop has what they want
 ┌──────────────────┐   ┌──────────────────┐
 │ WAREHOUSE LOTS   │   │ TOWN SQUARE      │  ← warehouses you buy later are real buildings here
 │ (for sale)       │   │ tree, lights     │
 └──────────────────┘   └──────────────────┘
```

- **Your shop**, about 3× today's size:
  - front door onto the street;
  - display shelves (what customers can buy);
  - a wrap station (paper rolls and ribbon spools on the wall);
  - the register counter;
  - a backroom with crates;
  - room to grow (more shelves, a second wrap station, decorations).
- **The street:** a road with a sidewalk, other players' shops, the supplier depot, warehouse lots for sale, and a town square. Customers walk the sidewalk.
- **Bigger buildings later:** warehouses become physical buildings you buy on the street. That's the "store → warehouses" growth you described.

## The first two minutes *(proposal)*

| Time | What you do |
|---|---|
| 0:00 | Spawn on the sidewalk outside your shop. An arrow and a sign: "Your shop". Walk in. |
| 0:05 | A crate of Boxed Toys waits by an empty shelf. **Carry** it to the shelf and **Stock**: toys appear on the shelf. |
| 0:15 | The first customer walks in off the street, browses, picks up a toy and heads for the wrap station. A bubble shows the paper and ribbon they want. |
| 0:20 | Walk to the wrap station, **Wrap**. A small focused panel opens: pick paper, pick ribbon, wrap (today's minigame, kept). |
| 0:25 | **Hand it over**: the customer pays (+20 Bucks) and leaves a star review. |
| 0:30–1:30 | More customers. Shelves empty: carry crates from the backroom. The backroom runs out: walk to the supplier depot, buy a crate, and it's delivered to your back door. Customers who wait too long walk out and leave bad reviews. |
| ~1:30 | First upgrade: a teddy shelf. A customer brings the oversized teddy: the big wrap moment. |

The Dec 18 bar still applies: paid within 60 seconds, first upgrade within 90.

## The run: a real roguelite (owner)

- **A run is your business.** Each Christmas season (Nov 1 to Dec 24, about 15–20 minutes of play) ends with **Tax Day**. The quota rises each year until it beats you. **Going bankrupt ends the run**, and the first run isn't meant to survive, though it's possible.
- **During a run** you buy things with bonuses: shelves, a second wrap station, helpers (a stocker, a wrapper, a cashier), better tools, product lines.
- **Customer types *(proposal)*:** kids want toys, grandparents want cookie tins, and some customers are rare (like Barber Empire's glowing ones). What you stock decides who comes in.
- **Between runs:** permanent unlocks, bought with what the run earned. Examples: start with an extra shelf, a faster wrap, a new product line, more starting Bucks, a starting helper. Each run gets further.
- **Reputation is the star rating.** Fast service and full shelves bring more customers; walk-outs and slow wraps cost stars.

## What we keep from what's built

Most of the rules the player never sees carry over:
- the stock economy (shelves, backroom, supplier crates);
- the star rating;
- the season calendar and Tax Day;
- saves (including old-save safety), purchases and receipts, analytics;
- the wrap minigame's rules;
- holiday mode, sounds and the asset-swapping setup.

**Changes:**
- Bankruptcy becomes the end of a run, with a meta-progression layer added.
- The world is new (a street, a bigger shop, a depot).
- Customers become walking characters.
- Interactions become walk-up prompts.
- Carrying is new.

The fixed-counter screens are dropped.

## Plan for a Dec 5–7 beta *(proposal)*

| Day | Build |
|---|---|
| Nov 30 | Greybox street and bigger shop; walking; walk-up prompts; carry and stock a shelf |
| Dec 1 | Customers walk in, browse, pick a gift, go to the wrap station; wrap and hand over; pay; reviews |
| Dec 2 | Backroom crates, supplier depot and delivery; restock loop; first upgrades |
| Dec 3 | Run cycle (season, Tax Day, bankruptcy) and the first permanent unlocks |
| Dec 4 | Fixes from the owner's Studio checks; phone controls; first-minute polish |
| Dec 5–7 | Beta |

**The one hard limit:** walking, customers' paths and the camera can't be tested in the agents' environment. Each day ends with a short Studio check by the owner. The customer and run logic will still be tested automatically.

## Questions for the owner

1. Does the street-plus-depot world match what you see in those games, or should the supplier be a phone or computer order in the backroom (with a delivery truck) instead of a place you walk to?
2. Is wrapping still the hands-on hook: a small panel at the wrap station? Or should it be more physical (walk to the paper rolls, then the ribbon wall)?

Sources:
- [Barber Empire (Roblox)](https://www.roblox.com/games/129516203408961/Barber-Empire)
- [Build a Bakery beginner guide](https://buildabakery.org/guides/getting-started/)
- [Warnetopia beginner guide](https://warnetopia.wiki/)
- [Run a Christmas Tree Lot guide](https://www.runachristmastreelot.wiki/)
- [Run a Christmas Tree Lot codes (PCGamesN)](https://www.pcgamesn.com/roblox/run-a-christmas-tree-lot-codes)
