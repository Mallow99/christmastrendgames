# North Pole Express — Studio playtest

For the solo Studio pass and the December 3 friends playtest. Nothing here touches
the live game or your Roblox account. **Nothing has run in Studio yet**, so expect some red text in Output:
the most useful thing to bring back is that text (copy it, or screenshot the Output window).

The retired Gift Wrap Rush checklist is on `archive/old-game`.

## 0. Get the build (5–15 minutes)

**Fastest (no tools):** open `build/game.rbxl` from the chat, or build it yourself below. Studio → File → Open.

**To fix things live (needs the toolchain once):** in Git Bash in the repo folder:

```bash
git pull
bash scripts/setup-agent-env.sh
bash scripts/check.sh        # ends with no errors; writes build/game.rbxl
```

Then either open `build/game.rbxl`, or run `rojo serve` and press **Connect** in the Rojo Studio plugin so code
edits sync straight into Studio.

Studio settings that matter: **Test → Device** = a landscape phone for the phone pass, and **Test → Clients
and Servers** (2 players) for anything co-op. Chat debug commands (`/help`) only work in Studio.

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

### First run (Normal)

- [ ] You appear on the train with the HUD (distance `x / 60 km`, fuel, clock, seats). The dispatch card can be skipped.
- [ ] **Riding is the biggest unknown.** Throttle to FULL (E in the cab or the touch panel) and walk the whole
      train. If you slide off, stop, set `ExpressConfig.Train.CarryMode = "ClientDelta"`, and retry.
- [ ] Fuel: `/loot coal 2`, grab it (hold click / tap), carry it to the furnace, drop it: fuel rises.
- [ ] Passengers: `/kids 3`, stop beside them, board (E). One may be a Mimic — kick it (hold X).
- [ ] `/station`: dock at a Safe Zone, sell, buy a car, take a side quest, look at the hiring board.
- [ ] Combat: `/spawn elfzombie 4`, use the shovel. `/down` yourself and let the 15 s revive window run out.
- [ ] Night and weather: `/night`, `/whiteout 20`.
- [ ] Bosses: `/boss snowman`, `/boss king`, `/boss krampus` (`/god` if you only want to watch).
- [ ] Route: `/route` lists what this run rolled; `/leg 3`, `/km 58`, then finish at the Sanctuary.
- [ ] Victory: the VICTORY banner shows on the train for ~3 s, then you're in the lodge with a result panel.
- [ ] Lose a run (`/lose`): same 3 s RUN OVER moment, then the lodge, and you can board again straight away.
- [ ] Tap **Leave** in the run HUD: it asks first ("Keep riding" / "Back to the lodge"). Leaving puts you in the
      lodge with no Ornaments for that run. Check the 5 HUD buttons still fit on a portrait phone.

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

## 2. Friends run (afternoon)

**Studio-only multi-player:** Test → Clients and Servers with 2–4 players runs real co-op on your PC. Good for
checking boarding together, separate lanes, and revives, but it's you on every window.

**Real friends on their own devices** need a published copy. Owner steps (agents never publish):

1. Studio → File → **Publish to Roblox As…** → create a **new, separate experience** (e.g. "NPE Test"). Never
   publish over a live experience. Leave it **Private**.
2. Studio → **Collaborate** → add each friend with **Play** permission. Roblox's docs say Play access for a
   user-owned game can go to any user (Edit only to friends). Not yet confirmed: whether Play-only testers
   need an age check. If they can't get in, the documented fallback is a Community with a Tester role.
3. Friends join from the experience page. Start with 2 of you on one pad, then two crews on two pads at once.

What to watch with friends:

- [ ] In the published test copy, use **Invite friends** and accept on a second device with play access. Meet in the lodge and join the same crew. In Studio or on an ineligible account, check the fallback notice.
- [ ] Join a pad crew from the Boarding menu across the lodge and stay in it. On a pad, tap **Leave crew**, wait, then step off and back on to rejoin.
- [ ] Two friends on one pad leave together; a friend arriving mid-countdown still makes it.
- [ ] Two crews at once each get their own train and never see each other's world.
- [ ] Revive each other; let one bleed out — they spectate until the next Safe Zone, or tap Leave.
- [ ] One friend taps Leave mid-run: they're back in the lodge, the rest keep riding.
- [ ] Someone leaves mid-run: the rest carry on; if nobody's left standing the run ends and everyone's home.
- [ ] Frame rate and train smoothness for the friend who isn't hosting.

## 3. What the headless playtest already covers

`tests/ExpressPlaytest.luau` (in `check.sh`) drives the real lodge, RunBridge and RunManager as a new
10-year-old would: spawning, button-mashing, solo and duo pads, separate lanes, garbage on every client
remote, wandering off the train, bleeding out, the Leave button, quitting mid-run, defeat, victory,
re-boarding and rejoining.
60 checks, 0 warnings. It cannot see rendering, physics riding, touch layout, camera, audio or frame rate:
that's what this checklist is for.

Still open: audio IDs are zero (silent) and marketplace IDs are placeholders. Two older gameplay checks are
timing-sensitive and can fail once under load (ExpressRun's Snowman slam, ExpressRouteSystems' Scout Wren);
rerun before treating them as real.
