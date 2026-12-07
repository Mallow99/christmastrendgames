# North Pole Express — playtest day

Today's loop: **(1) your solo walkthrough in Studio → (2) send me your notes and screenshots, I fix → (3) friends
run in a published test copy (the December 3 friends playtest) → (4) their notes, I fix.** Nothing here touches a
live game or your Roblox account. Nothing has run in Studio yet, so expect some red text in Output: screenshot it
(View → Output), that's the most useful thing to bring back alongside your own notes.

The retired Gift Wrap Rush checklist is on `archive/old-game`.

## 0. Get the build (5–15 minutes)

**Fastest:** in Studio, use File → Open and select `C:\Users\poyob\Documents\NorthPoleExpress.rbxl`.

**To pull fixes live between rounds (needs the toolchain once):** in Git Bash in the repo folder:

```bash
git pull
bash scripts/setup-agent-env.sh
bash scripts/check.sh        # verifies and rebuilds the canonical NorthPoleExpress.rbxl
```

Then either reopen the canonical `NorthPoleExpress.rbxl`, or run `rojo serve` and press **Connect** in the Rojo Studio plugin so my
fixes sync straight into the open place.

Studio settings that matter: **Test → Device** = a landscape phone for the phone pass, and **Test → Clients
and Servers** (2 players) for anything co-op.

**Saves in Studio are throwaway:** every Studio play session starts as a brand-new player (Studio uses a mock save
store). Use the commands below to jump to any point of progression instead of grinding. Shop buttons in Studio
grant the item for free ("Studio test purchase granted"), so you can test every purchase flow there.

## Dev commands (type in chat)

`/help` lists them all. Run commands need you on a train; **save commands work anywhere, including the lodge.**
End any save command with `@name` (part of a name is enough) or `@all` to do it to other players.

| Want to… | Type |
|---|---|
| See someone's save | `/data`, `/data @all` |
| Unlock everything + 5,000 Ornaments, tokens, credits, tickets | `/kit` (or `/kit @all` for the friends) |
| Currency | `/ornaments 500`, `/ornaments set 0`, `/tokens 3`, `/carcredits 2`, `/tickets 2` |
| Classes | `/class all`, `/class elfmedic`, `/class lock all` (back to Traveler only) |
| Train liveries | `/livery all`, `/livery lock all` |
| Game passes (test ownership, no Robux) | `/pass all`, `/pass doubleornaments`, `/pass revoke all` |
| Advent calendar | `/calendar open today`, `/calendar open 2026-12-10`, `/calendar open all`, `/calendar reset` |
| Pretend it's another day (calendar, daily quests, dated codes) | `/time 2026-12-24`, `/time +1d`, `/time reset` |
| Daily quests | `/quests complete` (ready to claim), `/quests reset` |
| Milestones / titles / lore | `/milestones all`, `/milestones reset`, `/lore all`, `/lore reset`, `/stat farthestkm 40` |
| Replay first-time stuff | `/onboarding reset`, `/codes reset`, `/starterpack reset` (+ `/runs 1` so it can show) |
| Wipe a save to brand new | `/reset confirm` (or `/reset confirm @all` between friends rounds) |
| Let a friend use commands this session | `/allow @name`, `/deny @name` |
| On a run | `/km 30`, `/leg 3`, `/station`, `/boss krampus`, `/spawn frostwolf 4`, `/give snowglobe`, `/loot coal 3`, `/kids 3`, `/fuel`, `/bucks 500`, `/god`, `/heal`, `/down`, `/night`, `/whiteout 20`, `/win`, `/lose` |
| Dead Rails sprint test | `/reindeer`, `/rudolph`, `/armor`, `/storm`, `/bounty`, `/siege`, `/shelf`, `/vault` |
| Gear kits for this run (`/kit` above is the save) | `/loadout starter`, `/loadout gunner` (guns + armor), `/loadout demo` (bombs, mines, turret, flamer), `/loadout survival` (lantern, cocoa, rope, spyglass), `/loadout all`; `/gear` works too |
| Enemies | `/enemies` (ids and names), `/spawn naughty 5`, `/spawn brute 2 here` (around you), `/spawn nutcracker 3 elite`, `/wave 10` (mixed pack around you), `/clear`, `/peace` (no natural spawns; toggle) |
| Safe Stops | `/stops`, `/stop 1` (Sleighbell Halt) … `/stop 7`, `/stop fort`; then `/tp gate`, `/tp store`, `/tp sell`, `/tp infirmary`, `/tp repair`, `/tp coal`, `/tp tower`, `/tp platform` |
| Try the services | `/hurt 60` then heal at the Infirmary, `/damage 50` then repair at the Repair Yard, `/bucks 1000` for the store |
| Snow Towns and moving around | `/town` (next town's halt), `/town 2`, `/speed 40` (`/speed` resets) |

There is no spin wheel in the game. The daily thing is the **Advent calendar** (one date a day, Missed Day
Tickets for gaps), which is what `/calendar`, `/tickets` and `/time` cover. If you meant something else by
"spins", tell me and I'll add it.

## 1. Solo pass (you, ~45 minutes)

Play it as a new kid first, no debug commands, for 10 minutes. Then use the commands to reach the rest.

### Lodge (Midnight Dream Town)

- [ ] You spawn inside the Warming Lodge, facing the station. The 3-step welcome card appears once.
- [ ] Tap **Hide** on the lodge side menu, then **Show menu**. Boarding, invitations and both shops are reachable again.
- [ ] Crew Classes (Elf) is on the left, Train Shop (Conductor) on the right; both prompts open their panels.
- [ ] Daily reward, Quests, Holiday & Codes, Gift Postbox, Donation Spot and the How-to-Play board all open.
- [ ] Step on **Boarding Pad 1** and **don't touch anything**. The panel opens; the pad sign counts down from
      15 s; the train pulls in (5 s) and you leave alone. *(Changed today: pads used to wait forever for 4 players.)*
- [ ] Step on a pad, open the panel, pick **1 (Solo)**: the countdown drops to 8 s. Step off: the crew is gone.

### Progression and shop (new today, ~10 minutes, use the commands)

- [ ] `/ornaments 2000`, then buy a class in Crew Classes and select it: the lodge and your next run use it.
- [ ] `/class lock all`: the panel shows them locked again and you're back to Traveler.
- [ ] Liveries come from calendar dates: `/livery all`, equip one in the Train Shop, board: the train wears it.
- [ ] `/carcredits 2`, then on a run spend one to couple an extra car. `/pass armoredcaboose` and
      `/pass startingpassengercar`, then board: the run starts with those cars.
- [ ] Calendar: `/calendar open today` (or open it by hand); `/time 2026-12-10`, reopen the calendar: older dates
      need a Missed Day Ticket (`/tickets 2`), today's is free. `/time reset` when done.
- [ ] Quests: `/quests complete`, claim each one, Ornaments go up. `/time +1d`: a new set rolls.
- [ ] Codes: redeem `NORTHPOLE`; `/codes reset`; redeem again.
- [ ] Milestones: `/milestones all` (titles and milestone classes unlock), `/lore all` (codex fills).
- [ ] Starter Pack: `/runs 1` then check the offer shows once; buy it (free in Studio); it doesn't come back.
- [ ] `/reset confirm`: you're a brand-new player again; the welcome card shows.

### First run (Normal)

- [ ] You appear on the Starting Depot platform with the HUD (distance `x / 60 km`, fuel, clock, seats).
      Skip the dispatch card. A fresh Traveler has 200 JB. Buy coal for 35 JB and pick it up from the counter.
- [ ] Hold click on a present and release it over a car deck, or tap it and use **Drop** on a phone.
      The cargo should stay aboard. Try a quick click and release under simulated latency and check that it
      leaves no item stuck in your hands.
- [ ] Carry coal into the Magic Stove in the cab and watch the fuel rise on contact.
      With two players, have one fuel the stove first. The guide should still ask the crew to load a present.
      Once both jobs are done, it should prompt you to drive. Repeat with the jobs reversed.
- [ ] **Riding is the biggest unknown.** Throttle to FULL (E in the cab or the touch panel) and walk the whole
      train. If you slide off, stop, set `ExpressConfig.Train.CarryMode = "ClientDelta"`, and retry.
- [ ] Passengers: `/kids 3`, stop beside them, board (E). One may be a Mimic — kick it (hold X).
- [ ] `/station`: dock at a Safe Zone, sell, buy a car, take a side quest, look at the hiring board.
- [ ] **Safe Stop walk (new Dec 5).** `/stop 2`, step off onto the platform, walk through a gate and down the ramp.
      Check the Sell Counter (drop loot on the green pad), the Infirmary (`/hurt 60`, heal at the desk), the General
      Store shelves, the Repair Yard (`/damage 50`, repair at the bench) and the Coal Bunker. Look for the six guards
      on the towers and gate walks, then `/spawn naughty 6 here` from `/tp tower` and watch them shoot.
- [ ] **Snow Town (new Dec 5).** `/town`, walk the road from the halt to the gate, mind Krampus's Krew inside.
- [ ] Combat: `/spawn elfzombie 4`, use the shovel. `/down` yourself and let the 15 s revive window run out.
- [ ] Night and weather: `/night`, `/whiteout 20`.
- [ ] Bosses: `/boss snowman`, `/boss king`, `/boss krampus` (`/god` if you only want to watch).
- [ ] Route: `/route` lists what this run rolled; `/leg 3`, `/km 58`, then finish at the Sanctuary.
- [ ] Victory: the VICTORY banner shows on the train for ~3 s, then you're in the lodge with a result panel.
- [ ] Lose a run (`/lose`): same 3 s RUN OVER moment, then the lodge, and you can board again straight away.
- [ ] Tap **Leave** in the run HUD: it asks first ("Keep riding" / "Back to the lodge"). Leaving puts you in the
      lodge with no Ornaments for that run. Check the 5 HUD buttons still fit on a portrait phone.

### Enemy models and animation (new Dec 2, ~10 minutes)

Enemies are built from welded parts on a stock R6 rig and animate from generated clips (no uploads). See
`docs/preview/enemies.png` and `docs/preview/clips.png` for what they should look like.

- [ ] `/spawn elfzombie 4`: they shamble (limp, arms reaching) toward you, rake with a claw when close, flash white
      and flinch when you hit them, and slump to their knees when they die. Nothing slides or T-poses.
- [ ] `/spawn nutcracker 2`: they march; a musket shot raises the gun for half a second first.
- [ ] Ride at speed with an enemy aboard a car: it should stand idle, not run in place.
- [ ] Bosses are giants now (King 3.3x, Krampus 4x, Snowman 4.6x a passenger; `docs/preview/bosses.png`). Each
      giant footstep shakes the camera and kicks up snow. Check they fit their arenas and can still reach you.
- [ ] `/boss snowman`: he knuckle-walks on his long arms like a gorilla; a roar on arrival; the ground slam's fists
      land when the red ring explodes (slam radius is now 19).
- [ ] `/boss krampus`: hunched, goat legs and hooves, horns, chains, switches, and a sack on his back with a kid's
      boots sticking out. At half health he roars and the sack's tie glows gold: that is the weak point now (it
      used to be mid-back). Shoot it from behind; nothing should block it. His chain sweep (radius now 15) spins
      with the red ring; when stunned he slumps.
- [ ] `/boss king`: the sabre comes down as the volley lands; the brass wind-up key on his back takes extra
      damage from weak-point gear.
- [ ] `/leg 5` and the other legs: each biome tints the light differently (caves darker and teal, Sugarplum pink);
      `/night` is cold blue and still readable.
- [ ] Performance: `/spawn elfzombie 20` near the train on the phone emulator; watch the frame rate.

### Variety pass: elves, wolves, gear, train (new Dec 2, ~10 minutes)

- [ ] `/spawn elfzombie 8`: you should see a mix of Naughty Elf outfits (switch carrier, chain dragger, coal thrower, sack thief), all animating
      the same way. `docs/preview/elf-variants.png` shows them.
- [ ] `/night` then `/spawn frostwolf 4`: a pack runs on all fours, faster than elves, leaps onto cars, bites,
      and collapses onto its side when it dies. Check it doesn't look like it's floating or sinking.
- [ ] `/give snowglobe 2`: throw one at a group. An ice dome grows, the enemies inside tint blue and stop dead for
      3.5 seconds, and your hits on them do 1.5x. Bosses only slow down. Is it fun, and is 160 the right price?
- [ ] `/give` lists every weapon and tool: give yourself a few and check each one sits right in the hand (grip at
      the palm, barrel pointing forward). This is the one thing the offline renders can't check.
- [ ] Walk the train: garland and lanterns, the locomotive's domes, bell and nameplate, the tender's coal, the
      caboose chimney. Nothing you can bump into or that blocks shooting.
- [ ] Lodge: the Elf and the Conductor stand on their mats by their stalls. Start a run and watch the arrival
      train pull in: locomotive, tender and a lit coach, headlight pointing ahead.

### Lobby and player animation (new Dec 2)

- [ ] The Elf Quartermaster bobs and scribbles in its ledger; the Chief Conductor sways his lantern and checks his
      pocket watch. Walk up to either: they wave. Both prompts (Crew Classes, Train Shop) still open their panels.
- [ ] The lawn snowman rocks gently.
- [ ] Your own character: idle, walk, run and jump play (Roblox's default Animate). Swing the Snow Shovel: your
      arm slashes. Board a run: your character waves. A boss appears: you point at it. Win: you cheer.
      (Emotes only play while you stand still; that's the default Animate's rule.) Try it on both an R6 and an
      R15 avatar if the experience allows both (Creator Hub > Avatar settings).

### Phone pass

Check the cranberry and evergreen buttons in both landscape and portrait. Invite friends, Show menu and the close button should be legible at phone scale. Hold Boarding to see its gold rim thicken. With reduced motion enabled, the rim should change while the label stays still.

Repeat the lodge, boarding, driving, grabbing and the revive screen on the emulated phone: touch panel,
tap-to-grab, prompts, text readability, nothing overlapping the route tracker or the boss bar.

### Five-minute first-session check

Start a timer at spawn with a first-time player on a phone. Leave the calendar, shop and rewards alone. Watch when they first make the train move and what they try when the fuel runs low. Let them choose whether to keep playing at five minutes. Hold a throttle button, drag off it and release, then tap it normally. Look for an immediate press cue, a canceled first action and one gear change on the tap.

December 2 headless checks start at the Warming Lodge spawn with a fresh, ready profile. The scenarios drive the client button callbacks and server boarding logic. Tap times are scripted. The renderer, device hit testing and Roblox invite dialog need a phone.

| Five-minute scenario | Observed result |
| --- | --- |
| Stay in the lodge | Finished the welcome guide, hid and restored the side menu, tried an unavailable invite, browsed classes and train upgrades, switched calendar seasons, checked quests, created and left a private two-seat crew, and reopened the guide. Back in the lodge with its menu visible at 5:00. |
| Explore, then board | After browsing, tapped Boarding at 2:33, Create crew at 2:40 and Depart now at 2:48. Aboard at 2:53. Skipped dispatch and tapped Throttle at 3:00. Reached 3.29 km at 5:00. |
| Go straight to the train | Skipped the welcome guide at 0:02, opened Boarding at 0:04, created the default solo crew at 0:06 and requested departure at 0:08. Aboard at 0:13 and driving at 0:15. |

The three scenarios emitted zero mock-engine warnings. No purchases or reward claims were needed. A separate button-state check exercised 25 press/release cycles and reduced motion. In the private phone session, watch what a first-time player chooses without prompting, whether they find Boarding, and whether a real friend can accept the invite.

## 2. Fix round

Send me your notes and screenshots (Output errors included) in whatever form is fastest. I'll fix, push, and
tell you which ones are done; `git pull` + `rojo serve` (or reopening the rebuilt `NorthPoleExpress.rbxl`) picks them up. Anything
you want changed before friends see it, flag as **before friends**.

## 3. Friends run

**Studio-only multi-player:** Test → Clients and Servers with 2–4 players runs real co-op on your PC. Good for
checking boarding together, separate lanes, and revives, but it's you on every window.

**Real friends on their own devices** need a published copy. Owner steps (agents never publish):

1. Studio → File → **Publish to Roblox As…** → create a **new, separate experience** (e.g. "NPE Test"). Never
   publish over a live experience. Leave it **Private**.
2. Studio → **Collaborate** → add each friend with **Play** permission. Roblox's docs say Play access for a
   user-owned game can go to any user (Edit only to friends). Not yet confirmed: whether Play-only testers
   need an age check. If they can't get in, the documented fallback is a Community with a Tester role.
3. Friends join from the experience page. Start with 2 of you on one pad, then two crews on two pads at once.

**Commands in the published copy:** you (the experience owner) get them automatically; friends don't unless
you type `/allow @name`. Saves there are real (that test experience's own DataStores, separate from any future
live game), so progress sticks between sessions. Shop buttons won't work there (no product IDs yet): give
things with `/kit @all`, `/pass ... @all`, `/ornaments 1000 @all` instead. Between rounds, `/reset confirm @all`
puts everyone back to new-player.

What to watch with friends:

- [ ] In the published test copy, use **Invite friends** and accept on a second device with play access. Meet in the lodge and join the same crew. In Studio or on an ineligible account, check the fallback notice.
- [ ] Join a pad crew from the Boarding menu across the lodge and stay in it. On a pad, tap **Leave crew**, wait, then step off and back on to rejoin.
- [ ] Two friends on one pad leave together; a friend arriving mid-countdown still makes it.
- [ ] Two crews at once each get their own train and never see each other's world.
- [ ] Revive each other; let one bleed out — they spectate until the next Safe Zone, or tap Leave.
- [ ] One friend taps Leave mid-run: they're back in the lodge, the rest keep riding.
- [ ] Someone leaves mid-run: the rest carry on; if nobody's left standing the run ends and everyone's home.
- [ ] Frame rate and train smoothness for the friend who isn't hosting.

### Depot trading post (Studio or published)

- [ ] The run starts at the depot with 50 fuel and the difficulty's starting cash (Normal is 200 JB). No coal is lying
      around.
- [ ] At the **Coal Bin** (beside the sleigh), hold E on the coal sack to buy one for 35 JB. It drops into the bin.
      Carry it into the Magic Stove: fuel rises by 25.
- [ ] At the **Outfitter counter**, walk along it. Only one "Buy" prompt shows at a time, and each price tag is readable.
- [ ] Drop any loot on the gold **Sell Pad** at the far end of the platform. It sells, and a toast shows the payout.
- [ ] Leave without buying coal and the train runs dry around 2.8 km, short of Sleighbell Halt. Buy one sack and you
      make it.

### Reserved run servers (published copy only)

A published lobby sends each departing crew to its own reserved server (`ServerMode`, `RunTeleport`,
`RunServer`). Studio Play Solo and Clients and Servers keep the old one-server lanes, because teleports don't work
in Studio. Check these in the private published copy with three accounts:

- [ ] Solo: board a pad. You see the **Boarding the North Pole Express...** screen, land standing **on** the depot
      platform (a brief freeze while the ground loads is expected), and get the notice "All aboard! This train is
      reserved for your crew." Press F9: the client log shows `Arrived on a Run server`. If you ever fall through,
      a reindeer courier sets you back down and the run continues.
- [ ] Accounts A and B board one pad. Both see the **Boarding the North Pole Express...** screen and arrive in the
      same new server. The run starts as soon as both have loaded, or after 20 seconds with whoever arrived.
- [ ] Account C boards a different pad and lands in a different server from A and B.
- [ ] Nobody else can get into either run. Joining A from the Roblox friends list either fails or bounces back
      to a lobby with "This train is reserved for another crew."
- [ ] Buy something during the run, such as a revive or an extra car. It is granted in the run server.
- [ ] Win or lose. The report appears, then A and B land together in a lobby with the report open again, and
      their Ornaments and stats are saved. Rejoin to confirm.
- [ ] Tap **Leave** mid-run. That player goes back to a lobby and the others keep riding.
- [ ] If anything here fails, set `GameConfig.ReservedRunServers = false`, rebuild, and set a small max players
      per server in Creator Hub. That ships the shared-server lanes instead.

## 4. What the headless playtest already covers

`tests/ExpressPlaytest.luau` (in `check.sh`) drives the real lodge, RunBridge and RunManager as a new
10-year-old would: spawning, button-mashing, solo and duo pads, separate lanes, garbage on every client
remote, wandering off the train, bleeding out, the Leave button, quitting mid-run, defeat, victory,
re-boarding and rejoining.
60 checks, 0 warnings. It cannot see rendering, physics riding, touch layout, camera, audio or frame rate:
that's what this checklist is for.

Still open: audio IDs are zero (silent) and marketplace IDs are placeholders. Two older gameplay checks are
timing-sensitive and can fail once under load (ExpressRun's Snowman slam, ExpressRouteSystems' Scout Wren);
rerun before treating them as real.

**Before launch:** set `ExpressConfig.Debug.CreatorCommands = false` (it gives the owner these commands in any
published copy) and keep `AllowedUserIds` empty.

## 5. Dead Rails Polish & Finale Checklist (Dec 3)

- [ ] **Sleigh / Train Feel**: pull throttle to full and stop at stations — verify cowcatcher snow puffs, speed-scaled chuff/sleigh bells, brake sparks + squeal at STOP, and the platform `SAFE ZONE` arrival bell/banner.
- [ ] **Combat Juice**: shoot/swing at a Naughty Elf — verify muzzle/reload grip motion, golden sparks + snow puff, pop-up damage numbers, enemy knockback/flinch stagger, and `Frozen Remains` / `Coal` / `BanditRifle` drops.
- [ ] **Emergency Corpse Fuel**. Carry dropped `Frozen Remains` into the Magic Stove for +10% fuel.
- [ ] **Bandages, Cocoa & Armor**: equip `KnitHelmet` / `PaddedCoat` (`ARMOR %` badge appears mid-left below `$JB`), use `HotCocoa` while `Frosted` to heal and thaw, and hold `F` (`1.6s`) on a `Bandage Roll` near a downed teammate to revive them.
- [ ] **Candy Bonds & Mounts**: redeem `Candy Bond` (`BONDS xN` badge + Ornaments), mount a wild Reindeer or glowing Aurora Rudolph (`MOUNTED` badge), and corral Rudolph into a Safe Zone for a 450 JB + 30 Ornament bounty.
- [ ] **Storms & Barricades**: weld `Barbed Wire Coil` / `Plank` / `Steel Shutter` anywhere on a car, weld a `Lightning Rod` near a snow turret during `CracklingStorm` to supercharge the turret, and survive the Frozen Drawbridge Final Siege (`GateCrank` at the Sanctuary approach).
- [ ] **Station Shelves & Sheriff Bounty Boards** (`/shelf`): buy gear & `AmmoBox` directly from the Outfitter Counter Shelf with floating `$JB` tags, and turn in `OutlawBadge`s at the `SheriffBoard` (`1.5x` JB + Ornaments).
- [ ] **5-Digit Toy Bank Combo Vaults** (`/vault`): find the hidden `VaultClueNote` nearby, spin the 5 physical `Dial1..Dial5` wheels to match the code, open `VaultHandle` (`F`) without tripping the wrong-combo alarm, and collect `GoldIngot`, `CandyBond`, and `FrostChestplate`.
- [ ] **Abandoned Derailment Spurs** (`/wreck`): spot off-track tilted locomotive wrecks at 16.2 km / 29.4 km / 46.8 km, clear lurking guards, loot spur crates (`CoalCrate`, `GoldIngot`, `BarbedWire`), and pry open the `SalvageChest` (`E`).
