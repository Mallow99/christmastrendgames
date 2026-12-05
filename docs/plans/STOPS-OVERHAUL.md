# Stops overhaul: Safe Stops and Snow Towns

Owner direction, Dec 4 evening (CT), replacing the stops prompt written for ChatGPT, which never ran. Claude
owns this work. The look follows the lobby overhaul (`docs/plans/LOBBY-OVERHAUL.md`): solid VoxelRoof roofs, no
clipping (each builder has a clip test), and everything reachable along a clear path.

## Progress

| Step | State | Where |
|---|---|---|
| Safe Stop 1. Walls and gates | Done Dec 5 | `World/Palisade.luau` (shared with towns), `World/SafeStopBuilder.luau` |
| Safe Stop 2. Guards | Done Dec 5 | `SafeStopBuilder` (towers, gate walks), `SafeZoneService._stepGuards`, `TurretService.Acquire/Fire`, `EnemyService` (no more despawn in a Safe Zone) |
| Safe Stop 3. Services | Done Dec 5 | `SafeStopBuilder` (store, sell, infirmary, repair, coal, delivery), `SafeZoneService.Heal/RepairSleigh` |
| Safe Stop 4. Frequency | Ends done Dec 5; middle legs open | `ExpressConfig.SafeZones.Stations` (4 km, 55 km), `RouteGenerator`; gaps reported by `tests/ExpressPacing` |
| Safe Stop 5. Tests and previews | Done Dec 5 | `tests/ExpressStations.luau`, `tools/preview/dump_world.luau` group `station`, `docs/preview/stops_*.png` |
| Snow Towns: halt and road | Done Dec 5 (towns session; see the Snow Town section) | `World/TownService.luau`, `BankVaultService.SiteX` |

Built as specced, with these choices:

- **Layout** (x from the track, z along it): platform x 8.5-30.5, z ±150. The yard's front wall stands at x 33 with
  gates at z ±40; ramps run from the platform's back edge through each gate down to the yard. The end walls close
  the platform's ends at z ±165, and the back wall stands at x 110. The corner towers have solid timber bases, so the
  corners are closed. The theme dressing (`StationDecor`) now stands across the track, where the crew sees it from
  the sleigh. The old station house is gone: the station's name hangs on a board above the front wall.
- **Platform services** (next to the sleigh): the Repair Yard at z -128 and the Coal Bunker at z +128, beyond the
  hiring (z -80) and quest (z +100) boards. The Kid Delivery Zone moved to z +16, between two canopy posts.
- **Yard services**, along a lit path: the Sell Counter just inside the south gate, the Infirmary (respawn point;
  heal to full for `HealCost` 40 JB) and the General Store (four shelf runs, 13 stands, the same prices). The
  Repair Yard does a full sleigh repair for `RepairCost` 150 JB; the free half-repair on the first dock stays.
  Coal and Repair Planks are sold both at their own stalls and in the store.
- **Keepers**: Shopkeeper Mabel, Clerk Tinsel, Nurse Ivy, Mechanic Bolt, Collier Soot (anchored NPCs, no Humanoid).
- **Guards**: Range 80, Damage 34, every 0.8 s (`SafeZones.Guards`). They see through their own station's walls,
  so they can shoot at the wall. Kills give no bounty. `IsSafe` (no spawning, no lightning, ranged enemies hold
  fire) is unchanged.
- **Extra stops**: Sleighbell Halt (4 km, Candy theme) and Last Watch Fort (55 km, Fort theme). Station indexes
  shifted by one; everything reads them from the same list.
- **Step 4 is only half met.** At the simulated pace a 10-12 km leg is 19-23 minutes between stops, so the
  "every 8 to 12 minutes" rule would need about four more Safe Stops (near 13, 23, 34 and 45 km). Those are the Snow
  Towns' sites, so that is the owner's call (`tests/ExpressPacing` prints the gaps).
- Codex's `feat/stops-overhaul` branch (Dec 4) built stops from the older prompt (towns selling at 1.25x, Town
  Deputies). It was not merged, because owner answers 2 and 3 rule that out.

## The two kinds of stop

| | **Safe Stop** (the stations) | **Snow Town** |
|---|---|---|
| Where | On the line: the sleigh docks at the platform | Beside the line on one side, set back, with a road from a trackside halt to the town gate |
| Required? | Comes up every 8 to 12 minutes; you can't skip it on the line, but stopping is up to the crew | Optional: stop and walk in, or ride past |
| Danger | Safe because of its guards, not because of magic: mobs still come and the guards shoot them | Not safe: Krampus's gangs hold the buildings and jump you in the street |
| Walls | Yes. A palisade round the platform and the service yard, with gates on the platform side and guard towers | Owner's call (open question 1) |
| What's there | Buy, sell, revive, heal, repair, restock, delivery | Loot in the buildings, the Toy Bank vault (two towns), gangs to fight |
| Code | `World/SafeZoneService.luau`, `World/StationDecor.luau` | `World/TownService.luau` |

"Town" in the owner's Dec 4 notes about walls, stores and guards meant the **Safe Stop**. The Snow Town work done
Dec 5 UTC (bigger layout, palisade) still stands, but the town's place beside the line is changing (below).

## Safe Stop spec

Player scale: about 5 to 6.5 studs tall and 2 wide, walking 16 studs/s. Doors at least 6 wide and 9 tall. Paths
at least 8 wide.

1. **Walls and gates.** A palisade (reuse `TownService`'s `palisade`, moved into a shared builder) encloses the
   platform side and a service yard behind it. Gates face the platform so the crew walks straight in from the
   sleigh. The trackside edge stays open along the platform: the sleigh has to dock.
2. **Guards.** Four Station Guards on towers at the wall corners and two at the gates. They are unkillable, have
   about 80 studs of range, never shoot players, and reuse the deployed turret's targeting. Replace the current
   rule that enemies "never spawn or linger" within `SafeRadius` (they despawn, `EnemyService.luau:1086`) with:
   enemies may come, but the guards kill them at the wall. Keep the no-spawn radius inside the walls, so nothing
   appears next to a player.
3. **Services.** Each is a building or stall with a keeper NPC, signed, on the path from the gate:
   - **General Store**: the current `SANTA'S SUPPLY SHOP` kiosk (`SafeZoneService.ShopEntries`) becomes a real
     shop with shelves you walk up to. Coal, ammo, medkits, weapons, cars and shutters, same prices.
   - **Sell counter**: the Sell Pad, moved under a roof with a clerk.
   - **Infirmary / revive point**: the crew respawns here, and you can heal for a fee. Reuse the existing revive
     flow.
   - **Repair yard**: Repair Planks and car repair next to the platform.
   - **Coal bunker**: refuel by the platform.
   - **Delivery**: the Kid Delivery Zone stays on the platform.
4. **Frequency.** A Safe Stop every 8 to 12 minutes and never more than about 12 apart. Today the stations are at
   8/18/28/40/50 km with the Sanctuary at 60, leaving 0 to 8 km (about 15 min) and 50 to 60 km (about 19 min) with
   nothing. Add stops near 4 km and 55 km (config in `ExpressConfig`), then re-check `ExpressPacing` (Normal median
   100 to 140 min).
5. **Tests and previews.** Add a clip test for stations like `tests/ExpressTowns`, plus tests that every service
   has a prompt reachable from a gate and that guards never target players. Add a `station` group to
   `tools/preview/dump_world.luau`, with renders in `docs/preview/stops_*.png`.

## Snow Town spec (changes from what is built)

- **Set back from the line, on one side.** A trackside **halt** (sign, short boardwalk, lantern) where the crew
  stops the sleigh, and a road of about 40 to 60 studs from the halt to the town gate. Today the gate is about 9
  studs from the sleigh. The vault stays inside the bank (`BankVaultService.SiteX` moves with the town).
- **Gangs stay** (owner: "I do kind of like the idea of there being gangs that you have to fight off"). Each
  building keeps its guard pack and the street keeps its ambush.
- **People.** The owner described towns as "the ones where they have like people you go to." Clarify what that
  means (open question 2).

**Progress (Dec 4, Claude):** done. Towns sit 48 studs back (`TownService.Setback`) behind a halt and a 49-stud road
to the gate, vault moved with them (`SiteX` 102), gangs kept, no NPCs or shop, toast names Krampus's Krew;
`docs/preview/town_gate.png`, `town_aerial.png`, `town_halt.png`.

## Owner answers (Dec 4 evening CT)

1. **Snow Towns keep the palisade**: an outlaw fort you storm through one gate.
2. **"People you go to" depends on the stop**: Safe Stops have friendly NPCs (the keepers at every service), Snow
   Towns have the gangs only.
3. **Buying only at Safe Stops.** Towns sell nothing; they are for loot, the vault and fights.

Enemy names (`docs/plans/KRAMPUS-HELPERS.md`): **Krampus's Krew** is the faction and **Naughty Elf** the basic enemy.

## Open questions for the owner (answered above)

1. Do Snow Towns keep the palisade (an outlaw fort you storm through one gate) or go back to open streets like
   Dead Rails' ordinary towns? Claude's pick: keep it, because one gate makes the gang fight a set piece and the
   wall is already built and tested.
2. "People you go to" in towns: friendly NPCs (a quest giver, a trader with better prices than the stations), or
   the gangs?
3. Do towns sell anything, or is buying only at Safe Stops? Claude's pick: buying only at Safe Stops. Towns are
   for loot, the vault and fights, so the two kinds of stop stay distinct.
