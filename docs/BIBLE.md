# GAME BIBLE: Gift Wrap Rush (working title)

The single source for what we're building. Owner-approved on the parts marked **(owner)**; everything else is Claude's proposal until the owner says otherwise. When this disagrees with an older doc (`DESIGN.md`, `TYCOON.md`, `SHOPSIM.md`), **this wins**. Last updated Nov 29 (project day 2).

## 1. The pitch

A Christmas shop sim on Roblox. You inherit a run-down gift shop on a snowy street, with a bank loan you have to pay back.
- **The season:** stock your shelves, wrap gifts for the customers who walk in off the street, and grow from a corner shop to warehouses that make your own goods.
- **Payment Day:** every Christmas the bank comes for its payment. Borrow to grow faster and the bill gets bigger.
- **Roguelite runs:** sooner or later you go bankrupt, and the run ends. You keep your permanent unlocks and start the next business stronger.
- **Co-op:** solo, or with a partner.

**Pillars:**
1. **Physical, not menus.** You walk, carry, stock, wrap and hand over. Menus are only for the computer (ordering, hiring, loans) and the start screen. **(owner)**
2. **Wrapping is the hook.** It's hands-on and satisfying, and the giant teddy is the moment people clip.
3. **A business you can lose.** Runs fail, unlocks carry over, each run goes further. **(owner)**
4. **Easy for a kid to start, deep for an older player.** One new idea at a time, and big glowing prompts. **(owner's concern)**
5. **Christmas you can recognise at a glance.** Dusk, late-night Christmas Eve shopping. The final style comes later, with Blender. **(owner)**

## 2. Owner decisions, old and new

Read top to bottom; later lines override earlier ones on the same topic.

| Date | Topic | Decision | Status |
|---|---|---|---|
| Nov 28 | Rules | Fixed-price items only (no paid random items, no luck boosts, no Coin packs); placeholder IDs (0); agents never touch the owner's Roblox account, publish, or commit secrets; every number from config | **Holds** |
| Nov 28 | Open | `EVENT_END` (Jan 3, 2027 11:59 PM CT), the pass name, the final title | Still open |
| Nov 28 | Look | A recognisable Christmas look; stop-motion specials explored | Superseded by "style later" |
| Nov 28 | Art | Skeleton first, style later; keep assets easy to replace | **Holds** |
| Nov 29 | Lighting | Dusk: "late-night Christmas Eve shopping" | **Holds** |
| Nov 29 | Format | A run from November to Christmas; roguelike; rebirth as a second stage | Refined below |
| Nov 29 | Business | Like a real seasonal Christmas business: start small, buy from a supplier, sell through the season, restock; grow to 1–3 warehouses making your own goods (better margins); production is automatic in the in-game year; solo or with others | **Holds** |
| Nov 29 | Players | Worried small kids get lost in complexity | **Holds** (pillar 4) |
| Nov 29 | Gameplay | Must be fun and hands-on, not just planning ("fun is what makes money") | **Holds** |
| Nov 29 | Supplies | Wrapping uses boxes, paper and ribbon: you start with plenty, they run out, it gets harder; supplies are also goods you sell | **Holds** |
| Nov 29 | Money | Called **Bucks**; carries over in some way; off-season buys big things (machines, warehouses) and plans production | **Holds** |
| Nov 29 | Quota | Meet a quota each year or go bankrupt; keep what's over ("tax collecting time") | **Holds**, now as loan payments (see 6) |
| Nov 29 | Goals | Store star rating: how well you're rated is how much business you get; bad reviews hurt | **Holds** |
| Nov 29 | Contracts, driving | Big-client contracts felt "wonky"; driving deliveries "might be overkill" | Parked |
| Nov 29 | Bankruptcy | "It's fine" to soften it | **Overridden** by the next line |
| Nov 29 | Roguelite | Going bankrupt is the point; permanent upgrades and unlocks; in-run buys with bonuses ("certain people like this"); the first run usually fails but could win | **Holds** |
| Nov 29 | Format | The fixed counter is out: walk around; customers come in; show them, wrap, go to shelves and stock; go outside; other buildings, a road; bigger. Like the "Empire" shop sims | **Holds** (replaces the counter design) |
| Nov 29 | Art | Current placeholders look bad; fix later with Blender | **Holds** |
| Nov 29 | Dates | Beta Dec 5–7 is possible | **Holds** |
| Nov 29 | Opening | Start menu: Start Solo or start with a partner (co-op). Solo gets a cutscene (an office or room, a note, a loan or business venture). The first big goal is paying back the loan, and the game may run on loans | **Holds** |
| Nov 29 | Reference | A sushi-shop game (physical shop, a street, walking, cosmetics; its butcher and hunting side is not what we're taking) | **Holds** as a reference |
| Nov 29 | Supplier | Ordered from a computer | **Holds** (replaces the depot idea) |
| Nov 29 | Wrapping | More physical. Pick up a good amount of wrapping at once and bring it with you; maybe staff wrapping in the back | **Holds** |
| Nov 29 | Process | Write the whole game bible first; keep running, don't stop between tasks | **Holds** |
| Nov 30 | Models | Keep most new models as replaceable placeholders until the owner provides the visual design | **Holds** |

## 3. References

| Game | What we take |
|---|---|
| **Barber Empire** (the lead reference, #2 trending Nov 28) | Serving with **tools** (its clippers, razor, scissors become our paper rolls, ribbon spools, scissors, tape). Hiring workers. Rare glowing customers. Co-op with a friend. |
| **Build a Bakery** | Customers buy only what's on display. Press-E stations. Build mode later. |
| **Run a Christmas Tree Lot** | Christmas theme. Order → stock → sell. Reputation brings shoppers. Hire workers. Six players per server. |
| **Warnetopia** | Staff roles (cashier, cleaner, technician), decorating, a city to walk around. |
| **The sushi-shop game** (owner's reference; not confirmed by name) | A physical shop on a street you walk, and cosmetics. |

## 4. The player journey

1. **Start screen:** **Start Solo** or **Start with a Partner** (invite a friend; you share one shop and one run).
2. **Opening cutscene** (about 15 s, skippable, solo only on the first run):
   - Night. A back office. A letter on the desk: "Your great-aunt's gift shop on Holly Lane is yours. It needs work. The bank has lent you **500 Bucks** to open. First payment due Dec 26."
   - The camera swings out through the window to the snowy street and down to the shop's front door, where the player stands.
3. **First two minutes** (the Dec 18 bar still holds: paid within 60 s, first upgrade within 90 s):
   - Walk in. The shelves are half stocked. A customer is already browsing.
   - They pick a toy and carry it to the wrap counter. A bubble shows the paper and ribbon they want.
   - Grab that paper roll and ribbon spool from the wrapping wall: each covers several wraps.
   - At the counter, use the paper, then the ribbon, on the gift. Hand it over: +20 Bucks and a star review.
   - The next customer comes in. A shelf empties: carry a crate from the backroom and stock it.
   - The computer glows: order more from the supplier, and a truck brings it to the back door.
4. **The season** (Nov 1 → Dec 24, about 15–20 minutes):
   - Customers keep coming, more of them with a better rating. Restock, rewrap supplies, buy in-season upgrades (shelves, a second wrap spot, helpers).
   - Events: **Black Friday** (a rush of customers) and **Christmas Eve** (the last rush, using today's Rush mode).
5. **Payment Day** (Dec 26): the bank takes the year's payment. Can't pay: **bankrupt**, and the run ends.
6. **Off-season:** a year-end summary, then the big decisions at the computer:
   - Take a bigger loan to buy a warehouse or a machine.
   - Choose what the warehouses make.
   - Open the next season.
7. **Bankruptcy:** a short scene (the bank's letter). Earn **Legacy** for how far you got, spend it on permanent unlocks, then start a new business.

## 5. Systems

### The world
- **Holly Lane**, one street per server: up to 6 shops (one per player or co-op pair), a road with a sidewalk, street lamps, snow, and a town square with a big tree.
- **Warehouse lots** behind the town square become your warehouses when you buy them. Each shop plot has three pads, so neighboring businesses can expand on the same street.
- **Size:** each shop is about 3× today's: sales floor, wrap counter, register, wrapping wall, backroom with a loading door and the computer.

### Customers
- **They come from the street.** They walk the sidewalk and pick a shop by rating and what's in stock. More stars bring more of them.
- **In the shop:** browse, take an item off a shelf, carry it to the wrap counter (most want it wrapped) or the register, wait, pay, leave a review.
- **Patience:** a meter on each customer. If it runs out they walk out with 1 star; an empty shelf is a walk-out too.
- **Types:** kids like toys, grandparents like cookie tins and scarves, couples like ribbon towers. Rare **golden customers** pay triple and leave glowing reviews. What you stock and how you decorate affects who visits. Each type is likelier for every liked line on the shelves. Golden customers are 6% of eligible arrivals.

### Stock and the computer
- **The computer** (backroom) holds the menus that stay menus: **Order** (supplier crates and wrapping supplies, delivered by truck to the loading door after a short wait), **Hire** (staff), **Bank** (loans), and **Business** (stats).
- **Crates** sit in the backroom. Carry one to a shelf and stock it; shelves show their contents.
- **What you sell:** gifts, plus supplies (boxes, paper, ribbon) that customers can buy and that wrapping uses up.

### Wrapping (physical)
- **The wrapping wall:** paper rolls and ribbon spools in each colour. Grab one and it goes in your hotbar as a tool with uses (a roll covers about 8 wraps). Carry several at once.
- **At the wrap counter:**
  1. The customer sets the gift down and the bubble shows the paper and ribbon they want.
  2. Equip the matching paper and click the gift; the paper folds on.
  3. Equip the ribbon and click; the bow snaps on.
  4. They pay as soon as the ribbon's on (Claude, Dec 1: a separate hand-over step added a press without adding a decision; easy to bring back).
- **Wrong roll:** the bubble shakes, nothing is used, and patience drops a little.
- **Big gifts take more paper.** The teddy uses three wraps' worth.
- **Wrapper staff** in the back take queued gifts and wrap slowly, using the backroom's supplies.

### Staff (hired at the computer, paid per season)
- **Stocker:** carries crates to empty shelves.
- **Wrapper:** wraps in the back, slowly.
- **Cashier:** handles register-only sales.
- Today's Apprentice becomes the first wrapper.

### Rating
- Average of the last 20 reviews, starting at 4 stars.
- Raised by quick wraps, full shelves and short waits; lowered by walk-outs and wrong rolls.
- Drives customer numbers and tips.

### Money: loans **(owner idea, built on real seasonal-business finance)**
- **The opening loan:** 500 Bucks, paid back with simple interest (550) by the first Payment Day. It's the first quota. Later years' payments grow 1.6× each (`Config/Shop.Run`), so a first run usually ends around year 2–3.
- **Credit line:** before or during a season, borrow against a limit to buy stock; repay from sales. Real seasonal shops do exactly this. Interest is small and simple. *(Built Nov 29: borrow 100 at a time at the computer, up to 300 in year one and 200 more each year paid; repaid with 10% on Payment Day, on top of the year's payment.)*
- **Expansion loans:** off-season, borrow big for a warehouse or machine; repay in yearly installments.
- **Payment Day:** each year's bill is what you owe (the installments plus whatever's still drawn on the credit line). Borrowing to grow raises next year's bill: that's the roguelite risk.
- **Credit grows:** paying on time raises your limits.
- **Missing a payment** means bankrupt, and the run is over.
- Keep it game-friendly: one bar on the HUD, "Owed by Dec 26: 1,240 Bucks", and plain words ("borrow", "pay back"). No percentages shown to young players.

### Season, calendar and events
- Nov 1 → Dec 24 over about 15–20 minutes of play; the clock runs only while you're in the game.
- **Black Friday** (Nov 28): double customers for one in-game day.
- **Christmas Eve:** a 60-second rush (today's Rush mode).
- A **"Payment Day in 3 weeks"** warning; upgrades can't spend money the payment needs.

### Production
- **Warehouses** (bought off-season, with a loan) make one gift line each, automatically, over the in-game year, at about a fifth of the supplier price.
- **Machines:** a wrapping-supply machine (makes paper and ribbon) and the bulk supplier deal.

### Runs and Legacy (meta)
- A run ends at bankruptcy, or when the player retires.
- **Legacy** is earned from how far you got: years survived, best rating, gifts wrapped. Spend it on **permanent unlocks**:
  - starting perks (an extra shelf, a stocker on day one, a bigger first loan at better terms);
  - new product lines and customer types;
  - wrapping-tool upgrades (more uses per roll, a faster wrap);
  - cosmetics.
- The first run usually fails around year 2–3. With unlocks, runs go further and a good run can keep going.

### Co-op
- Two players, one shop, one run: shared Bucks, rating and loan.
- Either can do anything; natural roles emerge (one wraps, one stocks).
- Both earn Legacy.
- **How it works (built Nov 29):** the owner starts **with a Partner**, which opens a **Help out** prompt on their front door. A Roblox friend in the same server uses it. Their own shop is put away while they help (nothing they held is lost), and they get it back by the door's **Back to my shop** or when either player leaves. Sales and orders use the owner's Bucks. Each player has their own hands (crate, rolls). One partner per shop.

### Cosmetics
- In-season computer upgrades include a cozy fireplace, a toy train, window lights and gold roll trim. Purchases carry through seasons in the same business and reset when a new business starts.
- A fireplace attracts grandparents and gives them more time in the queue. The train attracts kids and window lights attract couples. Gold trim preserves the wrap colors customers ask for.

### Money from players (fixed price only)
- Passes: 2x Bucks, a starting elf helper, cosmetic packs, a VIP shop sign.
- Products: a few direct cosmetics.
- Never Bucks packs, paid random items or luck boosts.
- Loans are a game system, never sold.

### Live events
The holiday update opens Dec 19 and ends Jan 3. The walkable shop has storefront garlands, a town-square sleigh, a countdown and holiday sound cues. Once the first new product is on display, a visitor can bring a Sleigh Parcel to the wrap counter. The order takes Cranberry paper and Gold Star ribbon, pays 30 Bucks before tips, and earns the sleigh display and Holiday Bell for the shop. Both rewards carry into future businesses.

## 6. What's built and what changes

| Built (server rules, tested) | In the new game |
|---|---|
| Stock economy (shelves, backroom, supplier crates, supplies used by wraps) | Kept: the shelves and crates become physical |
| Star rating (reviews, tips, busier with more stars) | Kept |
| Season calendar, Tax Day, off-season, warehouses, machines | Kept: Tax Day becomes **Payment Day** with loans |
| Bankruptcy with a soft reset | Becomes **end of run + Legacy** |
| Wrap matching (paper + ribbon), wrong-wrap feedback, the teddy | Kept as the rules behind physical wrapping |
| Saves, old-save safety, purchases, receipts, analytics, funnel, release-bar timings | Kept |
| Holiday mode, sounds, asset registry and swap rules | Kept |
| Fixed counter camera, ticket queue, tutorial ticket order, New Season | **Retired** |

## 7. Easy for kids

- Big glowing prompts, one new idea at a time:
  1. wrap;
  2. stock;
  3. order at the computer;
  4. loans and payments;
  5. warehouses.
- The cutscene is skippable and short.
- The first loan is generous, and losing a run feels like progress: Legacy and unlocks.
- Older players get depth from customer types, loans, warehouses and runs.

## 8. Build plan to the Dec 5–7 beta

The owner's Studio checks are the only way to see walking, customers and the camera. Each day's end has a short checklist in `docs/PLAYTEST.md`.

| Day | Build |
|---|---|
| Nov 29–30 | Holly Lane greybox (street, 6 bigger shops, lamps, square); walking; walk-up prompts; carry a crate and stock a shelf; the wrapping wall and tools |
| Dec 1 | Customers: walk in, browse, take an item, queue at the wrap counter, physical wrap, pay, review, walk out |
| Dec 2 | Computer: order (truck delivery), hire (stocker, wrapper); patience; walk-outs |
| Dec 3 | Start screen, cutscene, the opening loan, Payment Day, bankruptcy, Legacy and the first unlocks |
| Dec 4 | Co-op partner; fixes from Studio checks; phone controls; first-minute polish |
| Dec 5–7 | Beta |

## 9. Still open

- Title (Gift Wrap Rush still fits).
- The sushi game's exact name, if the owner wants it studied further.
- Whether the owner will record a clip of a reference game.

Sources:
- [Barber Empire (Roblox)](https://www.roblox.com/games/129516203408961/Barber-Empire)
- [Build a Bakery beginner guide](https://buildabakery.org/guides/getting-started/)
- [Warnetopia guide](https://warnetopia.wiki/)
- [Run a Christmas Tree Lot codes (PCGamesN)](https://www.pcgamesn.com/roblox/run-a-christmas-tree-lot-codes)
- [Seasonal line of credit for holiday inventory (Funding Circle)](https://fundingcircle.com/us/resources/4-financing-options-seasonal-business-peak-season)
- [Seasonal inventory financing (Crestmont Capital)](https://www.crestmontcapital.com/blog/financing-seasonal-inventory-for-retail-stores)
- [Business loan types (Citi)](https://www.citi.com/banking/small-business-guide/lending/types-of-business-loans)
- [Common small business loan terms (SoFi)](https://www.sofi.com/learn/content/business-loan-terms/)
