# Plugging in a game loop

Put the server loop in `src/server/Loops/`. Select exactly one loop by returning its definition from the game-owned `src/server/Loops/Active.luau`.

```luau
--!strict
return require("./Example")
```

`LoopService` is registered once after `DataService`. It discovers `ServerScriptService.Loops.Active` at startup. Switching to a new game requires editing the selection and adding the game's own modules. Removing `Active` disables the loop. The example is a development fixture and pays one Coin per loaded session. The shipping selection is `GiftShop` (below).

## Server definition

Use `Runtime.Definition` from `src/server/Services/LoopService/Runtime.luau` or follow the shape below. A loop's `Id` is part of its save key and should stay stable across updates. Version and migrate the loop's own saved fields within that namespace.

| Field | Contract |
|---|---|
| `Id` | Stable nonempty string. Save data is stored at `profile.Loops[Id]`. |
| `Start(systems)` | Optional. Runs once before any players mount. The table contains registered services by `Name`, including `DataService` and any registered `PurchaseService`. |
| `Stop()` | Optional. Runs after all players unmount. Release loop-wide listeners, objects and tasks here. |
| `CreateState(session)` | Required. Return a fresh non-nil value for each player with an active profile. This is the place to construct server state for orders or timers, load saved progress and set up per-player resources. |
| `DestroyState(session, state)` | Optional. Cancel per-player tasks, disconnect signals and destroy owned objects here. The session is already inactive. |
| `GetSnapshot(session, state)` | Optional. Return a fresh table with the fields this player should see. An initial snapshot is pushed after creation. Changes can call `session:Publish()`. |
| `Requests[action]` | Optional action map. Each action has `Validate(raw: unknown) -> (boolean, decoded)` and `Handle(session, state, decoded)`. |

Keep hooks synchronous. Schedule work that yields in a separate task and check `session:IsActive()` when the task resumes. `CreateState` runs for players already in the server as well as players whose data becomes ready later. Departure, profile release or service shutdown unmounts the session. A replaced profile creates a new session, and old callbacks cannot use its balance or state.

## Session and authorized requests

- `session.Player` is the server-authenticated `Player`. `session:IsActive()` checks whether the session still holds that player's current profile.
- `session:GetSave()` returns the current loop save table, or nil before a loop save exists. Read it for initialization or a projection and reacquire it after writes. Use `Update` for writes.
- `session:AwardCoins(amount)` and `session:TrySpendCoins(amount)` use the loaded profile through `DataService`. They return `(success, reason?)`. Compute amounts in server code after accepting the action against the player's current state.
- `session:Update(function(draft, save) ... end)` runs a synchronous `DataService` transaction. The loop-owned `save` is `draft.Loops[Id]` and is created on the first successful update. Return `true` to commit or `false, reason` to cancel. Update the loop state and wallet together when one accepted transaction changes both. For example, record the completed tutorial step in `save` and increment `draft.Coins`, then publish the UI after the transaction succeeds.
- `session:Publish()` sends `GetSnapshot` only to the session's player. Reuse trusted server IDs from the snapshot in request validation. Keep private server fields and the full profile out of the snapshot.

Use `Validate` to check argument types and bounds and return the payload the handler should use. `Handle` checks current game rules before changing progression. For a wrap, that includes the active order ID, player selections, mode and whether the order already paid. Perform the state transition and payout synchronously, then start any asynchronous presentation. A client request never chooses the recipient or amount. The transport uses the actual sender, an action allowlist and a per-player request limit.

## Client UI

The game can opt in through its own controller. Connect from a task if the rest of its startup should continue during replication.

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LoopClient = require(ReplicatedStorage.LoopClient)

local connection = LoopClient.Connect("Example", function(snapshot)
	-- Update the game screen. A nil snapshot clears it on data loss.
	print(snapshot)
end)

if connection then
	connection:Request("Claim")
	-- In the controller's Destroy hook, call connection:Disconnect().
end
```

`Connect(id, callback, timeoutSeconds?)` returns nil if the loop's UI channel is unavailable during the timeout or belongs to another game. It asks for the current snapshot after subscribing, so clients joining after the first server publish still receive state. Clients that connect during profile loading get the initial snapshot when the profile becomes ready. On teardown disconnect before removing the screen.

## Verification

From the project root, run `source scripts/agent-env.sh` and `lune run tests/LoopRuntime.luau`. The test mounts the example through the production loop runtime with two player profiles and checks late data readiness, late UI sync, private snapshots, validated payouts, atomic updates and teardown.

For a Studio smoke test, select `Example` in `Active`, start a local server with two clients and run the sample in the client command bar after `DataReady` becomes true. Each client should get its own `Claimed` snapshot and can earn one Coin with `Claim`. Repeated requests in the same session should leave the balance unchanged, and the other player's balance and `Claimed` state should stay the same. Studio data use the isolated B2 test store.

## The Gift Shop loop

`src/server/Loops/GiftShop/` is the shipping loop. `Loop.luau` holds the logic and takes its dependencies as arguments, so the `tests/GiftShop*.luau` suites drive the real loop through `Runtime` with the fakes in `tests/support/GiftShopHarness.luau`; `init.luau` wires the live ones; `World.luau` is the Roblox-only part (one shop per player on a plot, the character held at `PlayerSpot`, fixture models, HUD attributes). The rules are pure shared modules in `src/shared/GiftShop/` (`Orders`, `Payout`, `Progress`, `Rush`, `Cosmetics`, `CounterModel`). Saved progress lives at `profile.Loops.GiftShop` (fields in `Progress.luau`). The server owns every order, payout and award; the client presents the snapshot and sends the requests below.

### Snapshot (private to each player)

| Field | Shape | Present | Meaning |
|---|---|---|---|
| `Plot` | string | always | The player's shop under `Workspace.Plots` (also the `GiftShopPlot` player attribute) |
| `Order` | `{ Id, Recipe, Kind, TutorialStep? }` | when a ticket is up | `Kind`: `Tutorial`, `Showpiece` (the teddy), `FirstAppearance`, `Rotation`. Recipes in `Config/Recipes.luau` |
| `WaitingFor` | fixture key | when no ticket | The counter waits for this fixture (the Stock Rack before the first teddy) |
| `Preview` | recipe key | Express Counter owned | The order after the current one |
| `Fixtures` | `{ [key]: true }` | always | Owned fixtures |
| `NextFixture` | `{ Key, Cost }` | until the ladder ends | Keep its price visible |
| `WrapSeconds` | number | always | Counter wrap animation (0.9, or 0.7 with the Bench) |
| `Mastery` | `{ [recipe]: count }` | always | Correct manual deliveries |
| `Feedback` | `{ Seq, OrderId, Paper, Ribbon }` or `{ Seq, Rush = true, Ticket, Paper, Ribbon }` | after a wrong wrap | `false` on the wrong field; react when `Seq` grows |
| `Payout` | `{ Seq, OrderId?, Recipe, Amount, Base, Tip, Rush?, Ticket?, Bonus?, Auto? }` | after a payout | Play the wrap and pop `+Amount` when `Seq` grows. `Auto` is `AutoWrap` or `Apprentice`; `Bonus` is a Rush first clear |
| `RushUnlocked` | boolean | always | Show the Rush button (flag on, teddy and Rack done) |
| `Rush` | `{ SetId, Ticket, Recipe, Total, Correct, SecondsLeft }` | during a run | Serve `Recipe` as the ticket; count down from `SecondsLeft` locally |
| `RushWrapSeconds` | number | always | Rush wrap animation (0.9 for everyone) |
| `RushBest` | `{ Correct, Seconds }` | after a scoring run | Personal best for the current set |
| `RushResult` | `{ Seq, Correct, Total, Seconds, Best, FirstClearCoins, SilverBow, NewBest }` | after a run | Result card; show when `Seq` grows |
| `Holiday` | `{ Open, EndsAt }` | always | `EndsAt` is a Unix time (`Tuning.EVENT_END`) for the countdown |
| `NewSeason` | `{ Enabled, Done, ShowProgress, Earned, Required }` | always | Show the bar when `ShowProgress` (Apprentice owned, season not taken) |
| `SeasonPreview` | `{ Revision, Eligible, Completed, Earned, Required, CoinsBefore, FixturesLost, TipCharges, Rewards, ManualBonus }` | after `PreviewNewSeason` | The exact reset, keeps and rewards (`ManualBonus`, `FounderPlaque`, `Starlight`) |
| `Cosmetics` | `{ [key]: true }` | always | Earned cosmetics |
| `Owned` | `{ key }` | always | Everything equippable now: starters, earned, owned pass items |
| `Equipped` | `{ [slot]: key }` | always | Slots and items in `Config/Cosmetics.luau` |
| `Mastered` | `{ recipe }` | always | Shelf pieces in shelf order (3 manual deliveries; first teddy and Sleigh Parcel at once) |
| `Showcase` | `{ [recipe]: { Paper, Ribbon } }` | always | Display choice per mastered piece |
| `Unlocked` | `{ Seq, Keys }` | after an unlock | Toast newly earned cosmetics when `Seq` grows |
| `AutoWrap` | `{ Owned, On }` | always | Show the toggle when `Owned` |
| `AtCounter` | boolean | always | `false` after the client reports the player left the counter; Auto-wrap is paused while it's `false` |
| `Apprentice` | `{ Owned, Seconds }` | always | Owned and its flag on |

Coins and charges come from the base, as the `Coins` and `ExtraTipsCharges` player attributes.

### Requests

| Action | Payload | Rules |
|---|---|---|
| `Wrap` | `{ OrderId, Paper, Ribbon }` | Pays once per order ID; a wrong choice returns `Feedback` and keeps the ticket; one Extra Tips charge is used in the same save transaction. Ignored during Rush, and ignored if it arrives within 75% of the wrap animation after the last accepted hand wrap (keep input locked during the animation) |
| `BuyFixture` | `"<Key>"` | Only the next fixture on the ladder, with enough Coins. Ignored during Rush |
| `Selected` | none | First selection on an order (funnel steps 3 and 9) |
| `Active` | none | No save write; send on swatch taps so the Apprentice leaves the player's ticket alone |
| `StoreOpened` | none | Funnel step 10 |
| `StartRush`, `EndRush` | none | Rush behind `FeatureFlags.Rush`; a server timer ends the run at the deadline |
| `RushWrap` | `{ Ticket, Paper, Ribbon }` | Base pay only; first clear, Silver Bow and best saved with the handoff; nothing pays after the cutoff; same minimum spacing as `Wrap` |
| `PreviewNewSeason` | none | Builds `SeasonPreview` (behind `FeatureFlags.NewSeason`) |
| `ConfirmNewSeason`, `CancelNewSeason` | `{ Revision }` | Must name `SeasonPreview.Revision`; a confirm on a changed preview publishes a fresh one instead |
| `SetAutoWrap` | `true` or `false` | Needs the Auto-wrap pass |
| `SetAtCounter` | `true` or `false` | Send `false` when a menu or the store takes the player away from the counter and `true` when they come back (sessions start `true`). Only a change does anything; repeats keep every timer and never pay |
| `Equip` | `{ Slot, Key }` | Starter, earned, or a pass the player owns |
| `SetDisplay` | `{ Recipe, Paper, Ribbon }` | Mastered pieces only (behind `FeatureFlags.ShowcasePicker`) |
| `PurchasePromptShown` | `"<OfferKey>"` | Analytics only: purchases on, store unlocked, outside Rush, once per offer per 10 s; value = the offer's position in `Config/Offers.luau` |
| `Debug` | `{ Command, Amount? }` | Studio only (see "Testing in Studio") |

### Rules worth knowing when building screens

- **Funnel:** the 11 steps log once per player and are saved. Custom events: `Bought<Fixture>`, `RushStarted`, `RushCleared`, `NewSeasonTaken`, `AutoWrapToggled`, `PurchasePromptShown`, `OrderError`.
- **`PurchaseConfirmed`** (from `PurchaseService`, value = the offer's position in `Config/Offers.luau`, the same as `PurchasePromptShown`):
  - Logged once for a pass when its prompt closes as bought and the platform lookup confirms ownership the player didn't already have this session.
  - Logged once for a product when a receipt granted on this server is durably saved, including a grant whose save only lands on a retry.
  - Never logged for a cancelled prompt, an unconfirmed prompt claim, or a replayed receipt.
  - It runs after the grant inside `pcall`, so analytics can never block or undo a purchase.
  - Prompt shown ÷ confirmed gives each offer's conversion.
- **Release-bar timings** (the Dec 18 bar in `docs/PLAN.md`): once per player, when the first payout and the Stock Rack are first recorded, the loop logs `FirstPayoutSeconds` and `StockRackSeconds`, with the value set to seconds since that session's shop opened (sum ÷ count gives the average). It also logs one of `FirstPayoutOnTime` or `FirstPayoutLate`, and one of `StockRackOnTime` or `StockRackLate`, against `Tuning.Targets.PhoneTestPayoutSeconds` (60) and `PhoneTestRackSeconds` (90). On time ÷ (on time + late) is the share meeting the bar, so the beta can be read without watching anyone play. The clock starts when the profile has loaded, a second or two after joining.
- **Rush** pays base only, ignores every boost, uses the fixed 0.9 s animation, and pauses normal orders, fixture purchases, Auto-wrap and the Apprentice.
- **New Season** is the B6 prestige: it resets Coins and fixtures; keeps passes, charges, mastery, the showcase, Rush bests, cosmetics and first appearances; and grants the +10% manual bonus, Founder Plaque and Starlight once.
- **Automation:** Auto-wrap (every 3 s while on) and the Apprentice (every 12 s once the player has made no request for 12 s) complete basic orders only, at base plus 2x Cash, with no Tips charge and no mastery. Both count toward the New Season bar and earn nothing offline; the Apprentice idles while Auto-wrap is on.
- **Away from the counter** (`SetAtCounter false`): Auto-wrap pauses, and the Apprentice covers basic tickets every 12 s (store and menu requests made while away don't count as activity). Coming back counts as activity and restarts Auto-wrap's 3 s interval, so nothing completes the instant the player returns. Rush, an open New Season preview and leaving the game stop both, as before (`tests/GiftShopPresence.luau`).
- **Holiday:** the Sleigh Parcel appears only inside the window and after the Stock Rack; one delivery puts it on the shelf and earns the Holiday Bell, and both stay after the event. A Sleigh ticket already on screen when the window closes stays deliverable: the server never pulls a ticket from under the player. (The Studio `CloseHoliday` shortcut does re-pick the ticket.)
- **Holiday dressing:** the `Decor/HolidayLayer` asset goes into every shop while the window is open (checked each second, so it appears and disappears mid-session), or early with `FeatureFlags.HolidayDecor`, which shows the dressing only and never brings holiday orders. The snapshot republishes when the window changes.
- **The HUD's player attributes** (`StoreUnlocked`, `StoreAllowed`, `RushActive`) are set by the loop: the store unlocks with the Rack (or after a New Season) and closes during Rush.
- **Pass changes** (a purchase, or ownership confirmed late after join) republish the snapshot within a second.
- The project sets `Players.CharacterAutoLoads = false` and scriptable movement, so the character only appears inside its shop and can't walk away.

### Example snapshots (generated from the loop, Nov 29, 2026)

First join (abridged):

```json
{
  "Plot": "Shop7",
  "Order": { "Id": 1, "Kind": "Tutorial", "Recipe": "BoxedToy", "TutorialStep": 1 },
  "NextFixture": { "Cost": 40, "Key": "StockRack" },
  "Fixtures": {}, "Mastery": {}, "Mastered": [], "Cosmetics": {}, "Showcase": {},
  "WrapSeconds": 0.9, "RushWrapSeconds": 0.9, "RushUnlocked": false,
  "Holiday": { "EndsAt": 1799042340, "Open": false },
  "NewSeason": { "Done": false, "Earned": 0, "Enabled": true, "Required": 2000, "ShowProgress": false },
  "Equipped": { "Apron": "ForestApron", "CounterProp": "EmptyStand", "CounterTrim": "PineTrim",
                "Nameplate": "PlainWood", "Scissors": "SteelScissors", "WrapFinish": "PlainKraft" },
  "Owned": ["SteelScissors", "PineTrim", "EmptyStand", "ForestApron", "PlainWood", "PlainKraft"],
  "AutoWrap": { "On": false, "Owned": false },
  "AtCounter": true,
  "Apprentice": { "Owned": false, "Seconds": 12 }
}
```

After order 2, waiting for the Stock Rack (changed fields): `"Order"` absent, `"WaitingFor": "StockRack"`, `"Payout": { "Seq": 2, "OrderId": 2, "Recipe": "CookieTin", "Amount": 20, "Base": 20, "Tip": 0 }`.

Mid-Rush after one correct handoff (changed fields): `"Rush": { "SetId": "GiftShop01", "Ticket": 2, "Recipe": "SledKit", "Total": 6, "Correct": 1, "SecondsLeft": 59.75 }`, `"Payout": { "Seq": 4, "Rush": true, "Ticket": 1, "Recipe": "BoxedToy", "Amount": 20, "Base": 20, "Tip": 0, "Bonus": 0 }`, `"RushBest": { "Correct": 1, "Seconds": 0.25 }`. The normal `Order` stays in the snapshot and resumes after the run.

### Store economy (tycoon phase 1, `FeatureFlags.StoreEconomy`, off)

Behind a flag that's off; the owner decides at the Dec 14 checkpoint whether it ships Dec 19 (`docs/TYCOON.md`). With it off, nothing below exists and nothing above changes. With it on:

**Rules**
- The store opens pre-stocked: full shelves of Boxed Toy and Cookie Tin, a crate of each in the backroom, and plenty of supplies (boxes, paper, ribbon). The first minute and its ledger are unchanged.
- A fixture that unlocks gifts brings them stocked (the Rack brings teddies and Sled Kits).
- After the tutorial, the teddy and first appearances, customers want a gift the store carries, by demand. One who finds an empty shelf walks away (`Store.Skipped` counts them). With every gift shelf empty there's no order: `WaitingFor = "Restock"`.
- Each gift wrap sells one off its shelf and uses one box, one sheet of paper and one length of ribbon from the backroom. When any is out, a correct wrap pays nothing, the ticket stays, and `Feedback.OutOf` names the missing supply. Auto-wrap and the Apprentice stop the same way.
- Supply customers come to the register while a supply shelf has stock (one at a time, starting after the teddy). One left waiting more than 30 s gives up. Rush pauses all store business. Rush tickets use no stock.
- **Star rating** (owner's pick): every customer reviews the store from 1 to 5, and the rating is the average of the last 20. It starts at 4 and switches on after the teddy, so the first minute is unchanged. Reviews:
  - A quick, right wrap earns 5. A slow one loses a star, a very slow one another, and each wrong or blocked try one more.
  - A customer who walked away from an empty shelf leaves 1 star.
  - The register earns 5, 4 or 3 by wait; a customer who gives up leaves 2.
  - Auto-wrap and the Apprentice earn 4.
- **Rating is business:** it decides the happy-customer tip on gift sales (`Payout.RatingTip`: 0% at 1–2 stars up to 20% at 5) and how often register customers come (busier with more stars). Rejoining never adds reviews.

**Snapshot field `Store`** (nil when off):

| Field | Meaning |
|---|---|
| `Lines` | Carried lines in order: `{ Key, Kind ("Gift" or "Supply"), Shelf, Backroom, Price, CrateCost }` |
| `ShelfCapacity`, `CrateSize` | For drawing shelves and crates |
| `NeedsRestock` | Keys whose shelf is empty and backroom isn't: make them glow for a restock tap |
| `NeedsReorder` | Keys whose backroom is running low: make their crate glow |
| `WrapsLeft` | Gift wraps the backroom supplies still cover |
| `SupplyCustomer` | `{ Seq, Line }` while someone waits at the register, else nil |
| `Sale` | `{ Seq, Line, Amount }`, the last register sale (pop `+Amount` when `Seq` grows) |
| `Skipped` | Customers who left empty shelves before the current one |
| `Rating` | `{ Stars (average, one decimal), Active, Count, Last = { Seq, Stars, Reason } }`. Pop the review when `Last.Seq` grows. Reasons: `Quick`, `Slow`, `Mistake`, `WalkedAway`, `Register`, `GaveUp`, `Helper` |

**Requests**

| Action | Payload | Effect |
|---|---|---|
| `Restock` | `"<LineKey>"` | Moves backroom stock onto that shelf (free). Brings the next customer if the counter was waiting |
| `Reorder` | `"<LineKey>"` | Buys one supplier crate of a carried line for its `CrateCost` |
| `RingUp` | `SupplyCustomer.Seq` | Sells the waiting supply customer their item. Stale or repeated taps do nothing |

Analytics: `Reordered` (value = crate cost) and `SupplySale` (value = price). Tests: `tests/GiftShopEconomy.luau`, `tests/GiftShopRating.luau`, the economy seeds in `tests/GiftShopFuzz.luau`, `tests/Stock.luau`, `tests/Rating.luau`. Numbers live in `src/shared/Config/Store.luau` (`Rating` for the star rating).

### In-game year (tycoon phase 2, `FeatureFlags.TycoonYear`, off; needs `StoreEconomy`)

Off by default; with it off nothing below exists. With it on, the one-time New Season steps aside (`NewSeason.Enabled` is false) and the business runs in years:

**Rules**
- **Season:** the calendar runs Nov 1 to Dec 24 over 15 minutes of play. It starts after the teddy, so the first minute is unchanged, and it only runs while the player is in the game. A new in-game day republishes the snapshot.
- **Tax Day (Dec 24):** with Bucks at or above the year's quota (200 in year one, ×1.5 a year), the quota is paid and the rest kept. Otherwise the business is bankrupt: Bucks, fixtures, stock, warehouses, machines and the rating restart, but cosmetics, mastery, the showcase, Rush bests, passes and charges stay. A Rush in progress finishes first.
- **Warning:** from three in-game weeks out (`TaxWarning`), an in-season upgrade can't take the player below the quota. Restocks and reorders are never blocked.
- **Off-season:** the counter closes (`WaitingFor = "OffSeason"`; no orders, register customers, Rush or helpers). The player buys the next big upgrade, picks what each warehouse makes, then opens the season.
- **Opening the season:** each warehouse makes 40 of its gift at 20% of the sale price (as much as the Bucks allow), and the supply machine makes 60 of each wrap supply. The calendar restarts at Nov 1 of the next year.
- **Big upgrades,** in order: first warehouse 1,500, bulk supplier deal 900 (crates 25% off), wrapping supply machine 2,000, second warehouse 4,000, third warehouse 9,000.

**Snapshot field `Year`** (nil when off): `{ Number, Phase ("Season" or "OffSeason"), Running, Month, Day, DaysLeft, Quota, TaxWarning, Summary = { Year, Quota, Paid, Before, After }, NextUpgrade = { Key, Name, Cost, Kind }, Owned, Warehouses = { { Key, Line } }, Bankruptcies }`.

**Requests**

| Action | Payload | Effect |
|---|---|---|
| `BuyUpgrade` | `"<UpgradeKey>"` | Off-season only, the next upgrade only, for its cost |
| `SetProduction` | `{ Warehouse, Line }` | Off-season: what an owned warehouse makes (any gift line). Default: last season's best seller |
| `OpenSeason` | none | Ends the off-season: production happens and the counter reopens |

Analytics: `TaxPaid` and `Bankrupt` (value = quota), `SeasonOpened` (value = year), `Bought<UpgradeKey>`. Tests: `tests/Year.luau`, `tests/GiftShopYear.luau`, and the year seed in `tests/GiftShopFuzz.luau`. Numbers: `src/shared/Config/Store.luau` → `Year`.

## The walkable shop's funnel (Shop loop — active)

`src/server/Loops/Active.luau` selects **`Shop`** (`src/server/Loops/Shop/`, spec: `docs/BIBLE.md`). `Config/Shop.Funnel` replaces the retired counter game's steps for the walkable shop. Milestones are saved in `save.Funnel` and emitted to `AnalyticsService:LogOnboardingFunnelStepEvent` strictly along the contiguous completed prefix (`save.FunnelLogged`) so out-of-order actions (such as buying `OversizedTeddy` with the 500-Buck loan before `FirstSale`) never backfill skipped steps:

1. Shop opened (`ShopOpened`)
2. Run started (`RunStarted`)
3. First roll grabbed (`FirstRoll`)
4. First paper on a gift (`FirstPaper`)
5. First sale (`FirstSale`)
6. First new product (`FirstProduct`)
7. Second sale (`SecondSale`)
8. First shelf stocked (`FirstStock`)
9. First supplier order (`FirstOrder`)
10. First Payment Day (`FirstPaymentDay`)

**Returning sessions:** logged as the standalone custom event **`PlayerRejoined`** (never a funnel step, preventing Roblox skipped-step backfill).

**Release-bar timings:** `FirstSaleSeconds` with `FirstSaleOnTime` or `FirstSaleLate` (against 60 s), and `FirstUpgradeSeconds` with `FirstUpgradeOnTime` or `FirstUpgradeLate` (against 90 s, the first product line). Both run from when the shop opened on that visit and fire immediately on first completion even if out of funnel order.

**Other events:** `PlayerRejoined`, `RunStarted`, `CustomerServed` (stars), `CustomerServedByStaff`, `CustomerWalkedOut`, `ShelfStocked`, `SupplyOrdered`, `LineAdded`, `StaffHired`, `CreditDrawn`, `UpgradeBought`, `PaymentMade`, `Bankrupt`, `PartnerJoined`.

## Walkable sound and holiday snapshots

- `Sound = { Seq, Kind? }` carries the latest confirmed cue for each viewer. The sequence lasts for that player's session, including when they join or leave a partner's shop. The sound controller ignores the first snapshot and repeats of the same sequence.
- `Holiday = { Open, EndsAt }` uses the real-time `EVENT_START` and `EVENT_END` window with `FeatureFlags.Holiday`. Both shop members see the same countdown. The server mounts or removes the storefront and town-square layers as the window changes. `FeatureFlags.HolidayDecor` can show the dressing early with the countdown hidden.
- In the holiday release build, `Holiday.LimitedName` names the limited visitor's order while the event is open. `Holiday.Reward` reflects the shop's saved display and bell. The visitor brings the gift from the street, joins the standard queue and can finish after cutoff. The server commits the reward and Bucks together.

## Counter prototype shortcuts in Studio

Studio-only shortcuts so a playtest doesn't need ten minutes of wrapping. The server ignores them outside Studio (`RunService:IsStudio()`), and `tests/GiftShopDebug.luau` checks that. In Play mode, switch Studio's view to **Client**, then paste a line into the command bar:

```lua
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "AddCoins", Amount = 1000 })
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "SkipTutorial" }) -- straight to the teddy
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "FillSeasonBar" }) -- all fixtures, bar full
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "ResetShop" }) -- fresh first session
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "OpenHoliday" }) -- holiday window on (this session)
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "CloseHoliday" }) -- holiday window off
game.Players.LocalPlayer:SetAttribute("ReplayTeddyReveal", true) -- replays the teddy wrap locally
```

`AddCoins` is capped at 100,000 per call. To try a flagged feature, set it to `true` in `src/shared/Config/FeatureFlags.luau` (`Rush`, `NewSeason`, `Apprentice`, `ShowcasePicker`, `Holiday`, `HolidayDecor`, `StoreEconomy`, `TycoonYear`), rebuild or re-sync, and set it back before publishing.
