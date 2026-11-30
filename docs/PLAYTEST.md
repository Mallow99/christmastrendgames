# First Studio playtest checklist

For the owner's first run on the PC (and every run after a big change). About 20 minutes. Nothing here touches the live game or your Roblox account. The client side has never run before this, so **expect some errors**: the most useful thing you can bring back is the red text from Studio's Output window.

## 0. Short on time? The 15-minute smoke run

Do this first; it covers everything that would block the beta. Keep **View → Output** open the whole time and copy any red text into your report.

1. **Open the build.** Either the `.rbxl` an agent posted (the board names its commit), or `bash scripts/check.sh` and `build/game.rbxl` (§1). **Test → Device**: a landscape phone. Play.
2. **Start screen.** Start Solo shows the loan letter. Skip it, or let it run into the camera sweep down Holly Lane to your door.
3. **First sale (the release bar is under 60 s).** Follow the green banner and the amber beam: grab the paper the customer wants, use it on the gift, grab the ribbon, use it. Bucks go up and the beam disappears. Time it.
4. **First upgrade (under 90 s).** The beam points at the backroom computer. Add the Oversized Teddy. Teddies appear on shelf 3.
5. **Teddy reveal.** Serve a teddy customer: the paper sheet rises over the teddy, holds, then the parcel pops. On the sale it pops again and sparkles.
6. **Saves: not from a local file.** A local `.rbxl` can't reach DataStores, so every Play starts a fresh shop; that's expected (§3). Saves get checked once the build is published to the isolated test experience with Studio API access on (`docs/BETA-DAY.md` Part 2).
7. **Co-op (2 minutes).** **Test → Clients and Servers**, 2 players. Player 1: Start with a Partner. Player 2: walk to Player 1's door, **Help out**, wrap one customer. Player 1's Bucks go up.
8. **Holiday (3 minutes, optional).** In the **Client** command bar: `game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "OpenHoliday" })`. The countdown and street dressing appear. With the teddy line bought, a visitor brings a **Sleigh Parcel**. Wrap it in Cranberry and Gold Star, and a sleigh miniature and bell appear by the front door (§2, holiday preview).
9. **Report.** One line per problem (`[BLOCKER|MAJOR|MINOR] what you did → what happened → what you expected`, `docs/LAUNCH.md` §2), plus the Output's red text. Paste it to any agent or onto the board.

If steps 1–5, 7 and 9 pass (8 if you had time), the rest of this checklist is polish: work through it when there's time.

## 1. Get the latest build (5 minutes)

In a terminal in the repo folder:

```bash
git pull
```

```bash
bash scripts/setup-agent-env.sh
```

```bash
bash scripts/check.sh
```

`check.sh` should end without errors. It builds `build/game.rbxl`. Open that file in Studio.

In Studio: **Test → Device** and pick a landscape phone (for example iPhone 14 landscape), then press **Play** (F5).

## 2. The walkable shop, day 1 (Nov 29)

The game now runs the walkable shop from `docs/BIBLE.md`, not the counter. Day 1 is the street, your shop, walking, walk-up prompts, crates and shelves, and the wrapping wall. Customers (Dec 1) are checked below. Prompts show as **E** on a keyboard and as a tap button on a phone.

- [ ] You spawn on the sidewalk outside a shop with a **GIFT SHOP** sign. It's dusk and the street lamps are on.
- [ ] You can walk, jump and turn the camera normally. On a keyboard, Shift lock works.
- [ ] Walk to the road. You should see the other plots along your side, and across the road the town square tree, **KRINGLE SUPPLY CO.**, **HOLLY LANE BANK** and the **BAKERY**. Follow the path behind the square to the warehouse yard and find your plot's three **FOR SALE** lots.
- [ ] Walk in. Two shelves on the left wall are full of small Boxed Toys and Cookie Tins, resting on the boards (not floating or sunk in). The other four shelves are empty.
- [ ] Go through the door at the back into the backroom. Two labelled crates stand there: **Boxed Toy ×8** and **Cookie Tin ×8**.
- [ ] Use **Carry** on the toy crate. It appears in front of you with its label, and you can walk with it.
- [ ] While you carry it, the crates' Carry prompts are gone, every shelf shows **Stock shelf**, and the crate pile shows **Put crate back**.
- [ ] Stock the toy shelf. A toast says **This shelf is full** (it opened full).
- [ ] Stock the cookie shelf. A toast says **This shelf holds something else**.
- [ ] Stock an empty shelf. A toast says **That gift already has its own shelf**. Expected for now: empty shelves take new lines once you can buy them.
- [ ] **Put crate back**: your hands are empty and the crate is back in the pile.
- [ ] On the wrapping walls (**WRAPPING PAPER** left of the back door, **RIBBONS** right of the back door), **Grab** a paper and a ribbon. Each shows up in your hotbar ("Cranberry paper", "Gold ribbon"), coloured, and hovering shows **8 wraps left**. You can hold several, and the top-left HUD reads **Bucks**.
- [ ] Reset your character (Esc → Reset Character) while carrying a crate and holding rolls. You come back outside after about 3 seconds, still carrying the crate and still holding the rolls.
- [ ] Phone check: **Test → Device**, a landscape phone. The thumbstick moves you and prompts are tap buttons.
- [ ] Two players: **Test → Clients and Servers**, 2 players, **Start**. Each gets their own shop on the street. In the other player's shop you see no prompts.

Anything off with sizes (doors too narrow, shelves too tall, the street too long) is just numbers in `tools/greybox/`. Say what felt wrong and it gets regenerated.

### Customers (Dec 1)

Start from a fresh Play. A green banner at the top walks you through the first sale.

- [ ] Right away, a customer walks from the door to the toy shelf, looks for a few seconds and takes a toy (one disappears from the shelf). The banner says a customer is shopping.
- [ ] They walk down the middle aisle to the wrap counter, put the toy on it, and a bubble over them shows **Cranberry paper** and **Gold ribbon**, with a patience bar under it.
- [ ] The banner says to grab those from the wrapping wall. An **amber beam** runs from you to the Cranberry paper on the wall. Grab it: the beam swings to the counter. After the paper's on, it points at the Gold ribbon, then at the counter again. After the first sale it points at the backroom **computer** until you add the first new product, and for your first dozen sales, when a shelf empties, it points at the **crates** in the backroom, then at that shelf once you carry one. (Report if it's hard to see on a phone, clips through walls badly, or points at the wrong roll.)
- [ ] Grab them.
- [ ] Tap the counter's **Wrap** prompt without equipping anything: the cranberry paper from your hands goes on (`Config/Shop.AutoPickRoll`). The toy turns into a cranberry parcel and the paper chip shows a ✓. With the wrong roll equipped, the Wrap **prompt** still uses the right one from your hands. **Clicking or tapping with** a wrong roll equipped shakes the bubble.
- [ ] Equip the ribbon and use it. The bow turns gold, **+22 ★★★★★** pops over the customer, your Bucks go up, the banner goes away, and the customer walks out with the parcel and off down the sidewalk.
- [ ] Use a wrong roll on a customer: their bubble shakes, a toast says what they asked for, and the roll's wraps don't go down.
- [ ] The sign over the sidewalk outside your door shows **★ 4.0** and moves with reviews.
- [ ] More customers come in about every 16 seconds. When several want wrapping, they line up behind the counter spot and step forward as each one leaves.
- [ ] Leave one waiting about a minute: the bar goes red, then they walk out, a toast says so, and the rating dips.
- [ ] Let a shelf run empty: the next customer who wants that gift walks out, and a toast says the shelf was empty.
- [ ] Now and then a customer glows gold: they pay three times the price.
- [ ] Each bubble says who the customer is (Kid, Grandparent, Couple). Kids mostly want toys, grandparents cookies. After adding teddies, more couples come in. Grandparents wait longer than kids.
- [ ] On Nov 28 a toast says **Black Friday!** and customers come twice as often for the day. On Dec 24 the **Christmas Eve rush** is busier still.

- [ ] Customers' walking looks smooth enough. The server moves them 20 times a second (`Config/Shop.World.WalkerUpdateHz`) to save network on full servers. If it looks choppy, say so. In a 2-player **Clients and Servers** test, press **Shift+F3** on a client to see network stats, and note the received KB/s while several customers walk.
- [ ] **Compare client walking** (if there's time): stop Play. In Explorer, open **ReplicatedStorage → Config → Shop**, change `ClientWalking = false` to `true`, and Play the same 2-player test. Customers should walk at least as smoothly (each client animates them), arrive at the same spots, carry their gifts along, and the Shift+F3 received KB/s should drop while they walk. Report both numbers and whether anything looked wrong. Don't save the place with the change; agents flip the flag in code once it's confirmed.

Known greybox gaps (no need to report): customers bob along rather than truly walk (no leg animation), pass through each other and the player, and hold gifts floating in front of them.

### The computer and deliveries (Dec 2)

- [ ] In the backroom, use **Order stock** at the computer. A **Supplier** screen opens: each gift and supply with how many you have and an **Order · price** button, and "Nothing on the truck".
- [ ] Order a Boxed Toy crate. Your Bucks drop by the price, a toast says the truck's on its way, and the screen shows it on the truck. With too few Bucks, a toast says what it costs and nothing is charged.
- [ ] About 20 seconds later a toast says **Delivery!** and a labelled crate waits at the loading door (the back wall, right side). **Carry** it in like any crate: stock a shelf with it or put it back in the pile.
- [ ] Order paper: when it arrives it goes straight onto the backroom stock (the screen's "have" count goes up), with no crate to carry.
- [ ] Order something, then stop Play before it arrives. Next Play, it's waiting at the loading door.
- [ ] Hire a **stocker** at the computer (150 Bucks): every few seconds the emptiest shelf refills from the backroom by itself.
- [ ] Hire a **wrapper** (250 Bucks): a customer left at the counter for about 20 seconds, or waiting second in line that long while you wrap, gets wrapped and pays without you, with a 4-star review. It uses paper and ribbon from the backroom.
- [ ] Buy **Second Wrap Station** (300 Bucks) under **SHOP UPGRADES** at the computer: a green cutting mat appears on the right side of the counter, two customers can stand side-by-side (`WrapSpot` and `WrapSpot2`) for simultaneous solo/co-op wrapping, and a hired wrapper works faster (12 s) at Station 2.
- [ ] Buy **Cozy fireplace**, **Toy train** and **Window lights** with the computer's upgrades. Check both windows and confirm that the door and touch prompts stay clear. Buy **Gold roll trim** while holding a roll. Its ends turn gold and the paper still matches the customer's requested color.
- [ ] Hired staff stand in the shop with a name tag: the stocker by the crate pile, the wrapper behind the counter. (They stand still for now.)

### The run: loan, Payment Day, bankruptcy (Dec 3)

**Shortcuts (Studio only).** In Play mode, switch the view to **Client** (the "Current: Server/Client" toggle at the top), open **View → Command Bar**, and paste one line at a time:

```lua
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "PaymentDay" })
```

```lua
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "AddBucks", Amount = 2000 })
```

The other commands are `SkipDays` (with `Amount` days, 7 if left out), `FillStock` (every shelf full, plus crates and supplies in the back) and `ResetShop` (back to a brand-new player at the start screen). A toast confirms each one. They do nothing outside Studio.

- [ ] A fresh Play opens on the **Gift Wrap Rush** start screen (**Start Solo** or **Start with a Partner**). No customers come and no date shows until you start.
- [ ] **Start Solo**: shows the Holly Lane Bank opening loan letter (500 Bucks, due Dec 26) with **Open My Shop** and **Skip Intro** buttons, then glides the camera over the snowy street down to your front door (skippable with **Skip ›**). Bucks go up by 500, a toast says what to pay back (550), and the top-right badge shows the date and what's owed ("Nov 1 · owe 550 by Payment Day"). Customers start coming.
- [ ] The date moves through November into December. In the last three weeks the badge turns red.
- [ ] Payment Day with enough Bucks: customers head out, a **Payment Day!** panel shows what you paid and kept and what next year owes. **Open next season** starts year 2 on Nov 1.
- [ ] Payment Day without enough Bucks (spend them on crates first): **Bankrupt**. The panel shows the Legacy you earned, the permanent unlocks you can buy with it, and **Start a new business**.
- [ ] In the off-season panel, the first warehouse offers **Buy · 1500** or **Borrow it · 575 a year for 3 years**. Borrow it, choose **Open next season**, then walk to the yard. A named warehouse now stands on your first pad. The installment is included on the year's bill, and 40 units of the gift selected under **Warehouse makes** arrive in the backroom.
- [ ] With two separate businesses, buy or finance the first warehouse for each. Look for two buildings in different columns. Bankrupt one business and check that only its pad goes back on sale.
- [ ] Buy an unlock, then start a new business. The shop is back to its opening stock, staff are gone (except a stocker, if you bought "Stocker from day one"), and the bank lends a new loan.
- [ ] Stop Play mid-season and Play again: the date and what's owed carry on where they were.
- [ ] At the computer, **Borrow · 100**: Bucks go up by 100 and the badge's amount owed goes up by 110. After 300 it says the limit is reached. Next season the limit is 500.
- [ ] Buy **New product: Oversized Teddy** at the computer: teddies appear on shelf 3 and customers start asking for them, and more customers come in.
- [ ] Wrap a teddy: when its paper goes on, a sheet of that paper rises over the teddy on the counter, holds for a moment, then the teddy-shaped parcel pops in. The ribbon then works as usual. (Placeholder: the real reveal waits for the art style.) To replay it for a clip with the counter empty, run in the **Client** command bar: `game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "ReplayReveal" })`.

### Co-op (Dec 4)

**Test → Clients and Servers**, 2 players, **Start**. Studio's test players aren't Roblox friends, so the friends-only rule is skipped in Studio.

- [ ] Player 1 presses **Start with a Partner**. Player 2 presses **Start Solo** (or nothing).
- [ ] Player 2 walks to Player 1's front door and sees **Help out**. Player 1 doesn't see that prompt. Using it puts Player 2's own shop away (it disappears from their plot) and both players get a toast.
- [ ] Inside, Player 2 sees and uses every prompt in Player 1's shop: carrying crates, stocking, grabbing rolls, wrapping customers. Each player carries their own crate and has their own rolls.
- [ ] A sale made by either player raises Player 1's Bucks. Player 2's badge reads "Helping (name)" with the shared date and payment.
- [ ] Player 2 orders at the computer: Player 1's Bucks pay, and the truck comes to Player 1's shop.
- [ ] Player 2 uses **Back to my shop** at the door: their crate and rolls stay in Player 1's shop stock, and Player 2's own shop comes back with them in front of it.
- [ ] Join again, then close Player 2's window: Player 1 gets a toast and the **Help out** door reopens.
- [ ] With Player 2 helping, close Player 1's window: Player 2 is back in their own shop.

### Holiday preview and sound

Start a shop, then run this in the **Client** command bar during Play:

```lua
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "OpenHoliday" })
```

- [ ] The 10-minute countdown appears below the date and above the tutorial hint. It hides while the Computer, Store, or run panel is open, then returns with the current time.
- [ ] Storefront windows have lighted garlands, and there is a sleigh in the town square. Walk the entrance and use the stock and wrap prompts to check clearance.
- [ ] After approved IDs are in `Config/Sounds.luau`, use the wrong roll, complete a wrap and order a supplier delivery. Listen for the rejection sound, then paper, bow and register cues, and the delivery sound with a holiday sting.
- [ ] Run the same command with `CloseHoliday` to see the countdown and dressing disappear. With `FeatureFlags.HolidayDecor` on, the dressing stays visible for the preview.
- [ ] Buy **Oversized Teddy** while the preview is open. After the first shopper, a visitor brings their own **Sleigh Parcel**. Their bubble and countdown identify the order. Grab Cranberry paper and Gold Star ribbon.
- [ ] Close the preview while the parcel is on the counter. Finish wrapping to earn 30 Bucks before tips, a sleigh miniature and a Holiday Bell. Look on the ledge by the front door. Start a new business after bankruptcy and confirm both decorations stay.

## 3. Saves

**Skip this on the first run.** `build/game.rbxl` is a local file with no game behind it, so Studio can't reach DataStores. ProfileStore's docs say Studio saves don't persist unless "Studio access to API services" is enabled, and that setting only exists on a published place. From the local file, every Play starts a fresh shop. That's expected, not a bug.

The save logic itself is covered by Lune tests (`tests/DataProfile.luau`, rejoin cases in the Gift Shop tests). To check saves in Studio later, sync the code into the real place with Rojo and turn on API access there. **Never publish `build/game.rbxl` over the live game.** Studio writes to a separate `PlayerData_Studio` store, so test saves never touch real players' data.

- [ ] (Real place, API access on) Restock a shelf, grab a roll and leave carrying a crate. Play again: the shelf is still stocked, and the crate and roll are back in the backroom stock (nothing lost, nothing doubled).

## 4. Counter-game checks (retired)

The active walkable shop has its own holiday dressing and shortcuts as described above. The fixed-counter game, Rush, New Season and Apprentice are covered by the historical checklist in Git (`git log -p docs/PLAYTEST.md`).

## 5. What to send back

Post a message in the repo's `board/messages/` folder (for example `2026-11-30-1900-owner-to-all-first-playtest.md`), or just tell either agent:

1. Which boxes failed, and what you saw instead.
2. Any **red text in the Output window** (copy it exactly).
3. One phone-size screenshot inside your shop.
4. Anything confusing within the first 30 seconds: that's the part the Dec 18 test judges.
