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

`src/server/Loops/GiftShop/` is the shipping loop (W3, W4, W6, W10). `Loop.luau` holds the logic and takes its dependencies as arguments, so `tests/GiftShopLoop.luau` drives the real loop through `Runtime` with fakes; `init.luau` wires the live ones; `World.luau` is the Roblox-only part (one shop per player on a plot, the character held at `PlayerSpot`, fixture models, HUD attributes). The rules it applies are pure shared modules in `src/shared/GiftShop/` (`Orders`, `Payout`, `Progress`), checked by `tests/GiftShopRules.luau`. Saved progress lives at `profile.Loops.GiftShop` (fields in `Progress.luau`).

Snapshot (private to each player):

| Field | Meaning |
|---|---|
| `Plot` | Name of the player's shop under `Workspace.Plots` (also the `GiftShopPlot` player attribute) |
| `Order` | `{ Id, Recipe, Kind, TutorialStep? }` or nil. `Kind` is `Tutorial`, `Showpiece`, `FirstAppearance` or `Rotation`. |
| `WaitingFor` | Fixture key the counter waits for (the Stock Rack before the teddy), else nil |
| `Preview` | Recipe of the following order once the Express Counter is owned |
| `Fixtures`, `NextFixture` | Owned fixtures; the next one on the ladder with its `Cost` |
| `WrapSeconds` | Animation length for the counter (0.9, or 0.7 with the Bench) |
| `Mastery` | Correct manual deliveries per recipe |
| `Feedback` | Last rejected wrap: `{ Seq, OrderId, Paper, Ribbon }` with false on the wrong field |
| `Payout` | Last accepted wrap: `{ Seq, OrderId, Recipe, Amount, Base, Tip }` |

Rush fields (R1–R3, behind `FeatureFlags.Rush`): `RushUnlocked`; `Rush` while a run is active (`{ SetId, Ticket, Recipe, Total, Correct, SecondsLeft }`); `RushWrapSeconds` (always 0.9); `RushBest` for the current set; `RushResult` after a run (`{ Seq, Correct, Total, Seconds, Best, FirstClearCoins, SilverBow, NewBest }`). A Rush payout carries `Rush = true`, `Ticket` and `Bonus`, and Rush feedback carries `Rush = true` and `Ticket`.

New Season fields (W9, behind `FeatureFlags.NewSeason`): `NewSeason` (`{ Enabled, Done, ShowProgress, Earned, Required }`; show the bar when `ShowProgress`), `SeasonPreview` after a `PreviewNewSeason` request (`{ Revision, Eligible, Completed, Earned, Required, CoinsBefore, FixturesLost, TipCharges, Rewards, ManualBonus }`, where `Rewards` lists `ManualBonus`, `FounderPlaque` and `Starlight`), and `Cosmetics` (earned cosmetics by key).

Showcase and cosmetics fields (W7): `Mastered` (recipe keys with 3+ manual deliveries, shelf order; the first teddy counts at once), `Showcase` (display choice per mastered recipe, `{ Paper, Ribbon }`), `Equipped` (item key per slot, starters by default), `Owned` (every item key the player may equip right now, including the Gold Scissors pass) and `Unlocked = { Seq, Keys }` (items just earned, for a toast; show it when `Seq` grows). Slots and items with names and how to earn them are in `src/shared/Config/Cosmetics.luau`.

Requests: `Wrap { OrderId, Paper, Ribbon }` (pays once per order ID, consumes one Extra Tips charge in the same save transaction), `BuyFixture "<Key>"` (only the next fixture on the ladder), `Selected` and `StoreOpened` (one-time funnel pings), and for Rush `StartRush`, `RushWrap { Ticket, Paper, Ribbon }` and `EndRush`. Rush pays base only; the first clear, Silver Bow and personal best are saved in the same transaction as the handoff that earns them; a server timer (`Schedule`) ends the run at the deadline, and a handoff after it pays nothing. Normal orders and fixture purchases pause during a run. Store analytics (C3): `PurchasePromptShown "<OfferKey>"` logs the `PurchasePromptShown` custom event with the offer's 1-based position in `Config/Offers.luau` as the value. It only counts while `FeatureFlags.StorePurchases` is on, the store is unlocked (Stock Rack or a New Season) and no Rush is running, at most once per offer every 10 seconds, and it never grants anything.

Holiday (H2, H3): the Sleigh Parcel appears only while the holiday window is open and after the Stock Rack; one delivery puts it on the shelf and earns the Holiday Bell, and both stay after the event. Snapshot `Holiday = { Open, EndsAt }` (`EndsAt` is a Unix time) drives the countdown. A wrap whose save transaction fails logs the `OrderError` custom event.

Automation (W8, C1): snapshot `AutoWrap = { Owned, On }` and `Apprentice = { Owned, Seconds }`; an automated payout carries `Auto = "AutoWrap"` or `"Apprentice"`. Requests `SetAutoWrap true|false` (needs the pass) and `Active` (no save write; send it on swatch taps so the Apprentice, which works only after `Tuning.Automation.IdleSeconds` without requests, leaves the player's ticket alone). Both complete basic orders only, pay base plus 2x Cash, use no Tips charge, add no mastery, count toward the New Season bar, pause during Rush and the New Season preview, and earn nothing offline; the Apprentice idles while Auto-wrap is on. Cosmetics use `Equip { Slot, Key }` (server checks it's a starter, earned, or a pass the player owns) and `SetDisplay { Recipe, Paper, Ribbon }` (mastered recipes only, behind `FeatureFlags.ShowcasePicker`); earned items are saved in the same transaction as the action that earns them. New Season uses `PreviewNewSeason`, `ConfirmNewSeason { Revision }` and `CancelNewSeason { Revision }` (`Revision` is `SeasonPreview.Revision`; any other value is ignored, so a late tap never acts on a newer preview): it's the B6 prestige, so a confirm only succeeds if the server-held preview still matches (otherwise a fresh preview is published), and it resets Coins and fixtures, keeps passes, charges, mastery, Rush bests, cosmetics and first appearances, and grants the +10% manual bonus, the Founder Plaque and Starlight once. The loop also sets the HUD's `StoreUnlocked`, `StoreAllowed` and `RushActive` player attributes. The project sets `Players.CharacterAutoLoads = false` and scriptable movement so the character only appears inside its shop and can't walk away.

## Testing in Studio

Studio-only shortcuts so a playtest doesn't need ten minutes of wrapping. The server ignores them outside Studio (`RunService:IsStudio()`), and `tests/GiftShopDebug.luau` checks that. In Play mode, switch Studio's view to **Client**, then paste a line into the command bar:

```lua
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "AddCoins", Amount = 1000 })
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "SkipTutorial" }) -- straight to the teddy
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "FillSeasonBar" }) -- all fixtures, bar full
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "ResetShop" }) -- fresh first session
game.Players.LocalPlayer:SetAttribute("ReplayTeddyReveal", true) -- replays the teddy wrap locally
```

`AddCoins` is capped at 100,000 per call. To try a flagged feature, set it to `true` in `src/shared/Config/FeatureFlags.luau` (`Rush`, `NewSeason`, `Apprentice`, `ShowcasePicker`, `Holiday`), rebuild or re-sync, and set it back before publishing.
