# TYCOON: the Christmas business (draft, after the beta)

**Status:** draft. The direction is the owner's (Nov 29); the details marked *(proposal)* are Claude's and are open until the owner signs them off. Nothing here changes the beta build, the first minute, or the Dec 18 bar. Numbers are placeholders; the economy prototype (`prototypes/tycoon/`, results below) is where they get tested.

## Owner decisions (Nov 29)

- **Build phase 1 now, behind a switch that's off;** decide at the Dec 14 checkpoint whether it ships Dec 19.
- **The money is called Bucks** on screen (`src/shared/Config/Currency.luau`). Internally it stays `Coins`, so saves don't change.
- **Wrapping uses up supplies.** You start with plenty of boxes, paper and ribbon, but they run out, and it gets harder.
- **Money carries over between years.** In the off-season it goes on the big buys you can't make mid-season (machines, warehouses), and on planning what your warehouses produce once you have them.
- **Tax Day:** each year you must meet a quota or go bankrupt; anything above the quota is yours to keep.
- **Goals fit the business: a store star rating.** How well you're rated is how much business you get, and bad reviews hurt. Contracts with big clients and delivery driving were considered and parked: a contract is only interesting if it competes with walk-ins for your stock, and a town to drive around is overkill for now.

## The idea (owner)

A big manager tycoon built on how a real seasonal Christmas business runs:

- You start as the **manager of a small Christmas store**. You fund it, **buy stock from a supplier**, sell it through the Christmas season, and **buy more as you run out**.
- You sell more than wrapped gifts: **boxes, wrapping paper, ribbon** and other supplies are goods too.
- With the profit you grow from the store to **one, two, then three warehouses** that **make your own goods**: better margins, more to sell.
- **Making is automatic.** It happens during the in-game year (the months before Christmas), not in real time and not as a mini-game. No waiting.
- **The season is played, not planned.** There has to be hands-on gameplay the whole way through.
- It must stay easy for **small children**; the depth must not get in their way.
- Solo first; playing with friends can come later.

## One in-game year

```
 Off-season (Jan–Oct)                Season (Nov–Dec 24)                    Year end (Dec 25)
 automatic, about 10 s               played, about 10–15 min                about 30 s
┌──────────────────────────┐   ┌──────────────────────────────────────┐   ┌─────────────────────┐
│ warehouses make stock    │──►│ customers buy · you wrap at the       │──►│ profit for the year │
│ (you picked what each    │   │ counter · restock shelves · reorder  │   │ spend it: shelves,  │
│ one makes, or the        │   │ from the supplier · Black Friday     │   │ temps, warehouses   │
│ default)                 │   │ rush · Christmas Eve Rush            │   │ → next year         │
└──────────────────────────┘   └──────────────────────────────────────┘   └─────────────────────┘
```

Year one has no warehouse, so it starts straight in the season with a pre-stocked store *(proposal)*: the first customer is at the counter within seconds, exactly like today.

## Growing the business

| Stage | What you own | What's new for the player | Unlocks by |
|---|---|---|---|
| 1. Corner store | One counter, a few shelves, a backroom | Shelves run low → restock; backroom runs low → reorder from the supplier | Start |
| 2. Bigger store | More shelves and product lines, supplies aisle | More kinds of customer; supplies sell fast | In-season upgrades (today's fixtures) |
| 3. Temps | Seasonal workers | Helpers restock and take easy wraps (today's Apprentice is the first temp) | Upgrades |
| 4. First warehouse | One production line | Before each season it makes one product line; those sell at a much better margin | Year-end purchase |
| 5. Two or three warehouses | More lines | More of your own goods, bigger seasons, room for the busiest weeks | Year-end purchases |

## What's for sale and how a sale works *(proposal)*

- **Gifts** (Boxed Toy, Cookie Tin, Teddy, Sled Kit, Scarf Box, Ribbon Tower, Sleigh Parcel…) are what customers pick off your shelves. **The sale is the wrap:** the customer brings it to the counter with a ticket (paper + ribbon) and today's wrapping game is the checkout. Everything we've built for the counter stays the core.
- **Supplies** (gift boxes, wrapping paper, ribbon) do two jobs. Customers buy them as quick sales: one tap at the register, small fast profit, a change of rhythm between wraps. **Every gift you wrap also uses one box, one sheet of paper and one length of ribbon from your backroom** (owner). The store opens with plenty, but they run out, so supplies on the shelf for customers compete with supplies kept back for wrapping.
- Customers only want what you stock: an empty shelf means that customer leaves or picks something else. You never lose more than a sale.

## Stock flow *(proposal)*

```
Supplier ──(reorder, costs Coins, arrives in a moment)──┐
                                                         ▼
Warehouses ──(made automatically in the off-season)──► Backroom ──(restock tap)──► Shelves ──► Customer ──► Counter (wrap) ──► Coins
```

- **Restock** (shelf from backroom) is one tap on a glowing shelf. Temps do it for you later.
- **Reorder** (backroom from supplier) is one tap on a glowing crate; it costs Coins at the supplier's price.
- **Own goods** from your warehouses cost far less than supplier stock, so the same sale earns more. That's the warehouse payoff, shown simply as bigger coin pops.

## Hands-on play all season

Nothing in the season is only planning. Your hands are always doing one of these:

- Wrapping at the counter (today's game, including wrong-wrap feedback and the teddy moment).
- Restocking a glowing shelf, reordering a glowing crate.
- Ringing up quick supply sales.
- **Black Friday** opener: a burst of customers *(proposal)*.
- **Christmas Eve Rush** finale: today's Rush mode as the big end-of-season moment *(proposal)*.

## Keeping it simple for small children

1. **The first minute doesn't change:** wrap, get paid, first upgrade, the teddy. The store is pre-stocked.
2. **One new idea per stage,** introduced only after the last one is familiar. A child who never leaves stage 1 still has a whole game: sell, wrap, restock, buy the next upgrade.
3. **Every decision is a glowing object or one obvious button,** never a spreadsheet. The next upgrade is always one button (like the Stock Rack today).
4. **No prices to set.** Better margins show up as bigger coin pops.
5. **No losing.** Running out costs a sale, not the run. A bad year is a smaller profit, never a reset to zero.
6. **Choices are picture cards, at most three, with a recommended one** (what each warehouse makes, for example). Ignoring them still works.
7. The depth (which lines, how much stock, which warehouse, which temps) is there for older players who want to optimise.

## Between years

- **Tax Day (owner):** the year ends with a quota. Meet it or go bankrupt; anything above it carries into next year.
- **Off-season (owner):** carried-over Bucks buy the big upgrades you can't buy mid-season (machines, warehouses), and you plan what each warehouse produces.
- **Bankruptcy (owner approved the softening):** early quotas are generous (200 Bucks in year one), Tax Day is announced three weeks ahead, and upgrades can't spend the quota during the warning. Bankruptcy restarts the business but keeps permanent unlocks (cosmetics, mastery, Rush bests), so going broke is the "rebirth" rather than a total loss.
- **Kept *(proposal)*:** buildings, shelves, temps, warehouses, cosmetics, mastery, Rush bests, passes. Unsold stock clears in a Dec 26 clearance, and what's in demand changes so each Christmas plays a bit differently.

## How today's build maps onto it

| Built now | In the tycoon |
|---|---|
| Counter, tickets, paper and ribbon, wrong-wrap feedback | The checkout for every gift sale |
| Recipes and `RecipeValues` | Products and their sale prices (add supplier cost and own-made cost) |
| Fixtures (Rack, Bench, Express) | In-season store upgrades |
| Apprentice, Auto-wrap | The first temp; a counter temp |
| Rush | Black Friday and the Christmas Eve finale |
| New Season | Year end |
| Showcase, mastery, cosmetics | Kept across years |
| Funnel, release-bar timings | Unchanged first minute, same bar |

## Money

Fixed-price only, as now: no paid random items, no luck boosts, no Coin packs. Passes still fit (2x Cash on sales, Auto-wrap as a counter temp, cosmetic store themes later). Anything a year is *measured* by (goals, grades) should count base Coins only, the way the New Season bar already does, so buying a pass speeds you up without skipping the challenge.

## Multiplayer (later)

Friends join your store as temps with simple jobs (wrapper, stocker, cashier), in the spirit of Roblox's long-running job-role games. It needs shared shops, so it comes after solo works.

## What the economy prototype shows

`prototypes/tycoon/` is a deterministic simulator (`lune run prototypes/tycoon/Sim --all`): a simulated player wraps gift sales, rings up supply sales, restocks shelves and reorders crates over 12-minute seasons. It buys the next year-end upgrade it can afford. All numbers are placeholders in `prototypes/tycoon/Config.luau`.

Typical player, profit per season (Coins):

| Year | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| A: store and warehouses only | 1,657 | 830 | 963 | 1,349 | 1,416 | 1,248 | 1,232 | 1,178 |
| B: plus temps and pricier lines | 1,657 | 1,356 | 1,394 | 1,306 | 1,726 | 2,290 | 2,238 | 3,013 |

What it taught us:

1. **The player's hands cap sales.** One person wraps one customer at a time, so in version A revenue stays flat (about 2,900 a season) however big the store gets. Growth has to come from **temps who serve customers alongside you** and from **pricier goods** in bigger stores. In version B revenue grows from about 2,900 to 6,700 a season.
2. **An upgrade must never make you poorer.** In A, the bigger store cut the next year's profit in half (more supplier spending, no extra sales). Each store tier has to add higher-value lines, not just more of the same.
3. **Warehouses pay off, but modestly,** unless their output grows with the business. Production volume should scale with warehouse upgrades.
4. **The hands-on rhythm works:** with temps there's a restock or reorder tap every 8 to 17 seconds between wraps. That's something to do, not a spreadsheet. Lost sales stay low (1–9%), so running out stings a little but never ruins a season.
5. **The middle can sag:** in B, profit is flat from year 2 to year 4 (about 36 minutes). In-season upgrades (today's fixtures) or a mid-tier unlock should fill that stretch.
6. Year one's free starting stock flatters its profit, so the year-two dip is partly an artefact.

## Phase 1 status (server)

Built behind `FeatureFlags.StoreEconomy` (off): the star rating (reviews, tips, a register that gets busier with more stars), shelves and backroom, the pre-stocked opening, upgrades that arrive stocked, demand-weighted customers who walk away from empty shelves, restocking, supplier crates, supplies as register sales, and wraps using a box, paper and ribbon. The contract is in `docs/LOOPS.md` → "Store economy". Pacing with it on (`docs/PACING.md`): the first minutes are unchanged, and a typical player reaches New Season at 15:43 with the rating's tips (10:40 without the economy). Still to come: the client screens (ChatGPT), tuning, and phase 2 (the in-game year, off-season buys, Tax Day).

## Phase 2 status (server)

Built behind `FeatureFlags.TycoonYear` (off; needs the economy): the Nov 1 to Dec 24 season over 15 minutes of play, Tax Day (quota paid or bankruptcy with the soft reset), the off-season with big buys in order and production picks, and automatic production when the season opens. The contract is in `docs/LOOPS.md` → "In-game year". Simulated players of every speed pay Tax Day in years one to three after the softening (`docs/PACING.md`). Not built yet: Black Friday and Christmas Eve Rush as season events, temps beyond the Apprentice, and the client screens.

## Suggested phases

1. **Store economy** (candidate for after the beta; the owner decides whether it targets Dec 19): shelves and backroom, restock, supplier reorders, supplies as quick sales, in-season upgrades.
2. **Warehouses and the in-game year:** off-season production, year-end summary and purchases, product-line picks.
3. **Temps and co-op.**

## Goals with a business feel (options, owner to pick)

1. **Store rating.** Every customer leaves a review: fast service and having their item on the shelf earn stars. Your rating (out of 5) shows on the sign, and a better rating brings more and bigger-spending customers. Stars come from how well you run the store, earned during play.
2. **Weekly sales targets from head office.** Hit the week's number for a star; the season's stars give the year's grade.
3. **Big client contracts.** A company orders 30 wrapped gifts by Friday; deliver for a star and a bonus.

**Picked: 1, the store rating** (owner, Nov 29), with Tax Day as the hard goal. Built behind the economy switch (`docs/LOOPS.md` → "Store economy").

## Open questions for the owner

1. Name and look of the business (the store, the warehouses): tied to the style call.
