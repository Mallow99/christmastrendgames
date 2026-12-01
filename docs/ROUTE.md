# North Pole Express — the Route

The 20 km line from the Last Stop Depot to the North Pole Sanctuary. Code: `src/server/World/RouteGenerator.luau`
(rolls the plan), `src/server/World/WorldStreamer.luau` (biome scenery, leg signs, leg announcements). Numbers:
`ExpressConfig.Route` and `ExpressConfig.Biomes`. Test: `tests/ExpressRoute.luau`.

## Decision (Dec 1, 2026): fixed spine, rolled slots

Neither fully procedural nor a fixed track. The **structure never changes**: four legs, each with its own biome, the
three stations at 5/10/15 km, the Abominable Snowman at 9.7 km, Krampus at 19.7 km and the Sanctuary at 20 km.
**What fills each leg is rolled**: every slot along the line rolls one structure from a weighted table, then each
leg's limits are enforced so no run is starved or flooded.

Why: players learn the route ("the Snowman is at 9.7, stock up at the depot before him, the Ridge is where the line
gets blocked"), which gives the run a shape and makes progress feel like progress. The rolled slots keep run 10
different from run 1. Dead Rails, the reference for this genre, works the same way: towns at regular intervals, randomized
buildings and landmarks between them.

## The line

```
 0 km        5 km             10 km              15 km                 20 km
 |  LEG 1     |  LEG 2          |  LEG 3            |  LEG 4               |
 |  Pinewood  |  Frozen Lakes   |  Icefang Ridge    |  Krampus's Blackwood |
 |  Foothills |                 |                   |                      |
Depot     Candy Cane      Snowman  Gingerbread     Frostbite          Krampus  Sanctuary
          Junction        (9.7)    Crossing        Station            (19.7)   (20.0)
```

| Leg | Biome | Character | Slots | Limits per leg |
|---|---|---|---|---|
| 1 Pinewood Foothills | Dense pines | Teaching leg. First passenger always at 0.7 km, first cabin at 1.25 km. No blockades. | 8 (2 fixed) | Stops 3–5, Loot 2–4, Blockades 0 |
| 2 Frozen Lakes | Sparse trees, frozen ponds | Open ice, whiteouts ×1.5 more likely. One Rare slot. Guaranteed Supply POI at 9.25 km before the Snowman. | 8 (1 fixed) | Stops 3–5, Loot 2–4, Blockades 0–1 |
| 3 Icefang Ridge | Canyon walls, more rocks | Narrow canyon. Three Rough slots, so the line is usually blocked at least once. | 8 | Stops 3–5, Loot 2–4, Blockades 1–2 |
| 4 Krampus's Blackwood | Dead trees, red lanterns, dark pines | Haunted slots, whiteouts ×1.25. Guaranteed Supply POI at 18.85 km before Krampus. | 7 (1 fixed) | Stops 3–5, Loot 2–4, Blockades 1–2 |

Whole route: Stops 12–18, Blockades 2–3, Sleigh Crash Sites 1–2.

Averages over 3,000 seeds: 14.1 passenger stops, 11.9 loot POIs, 2.3 blockades, 1.4 crash sites, 1.3 quiet slots.
That matches the old evenly spaced layout (about 15 stops, 12 POIs, 2–3 blockades, 1–2 crash sites), so the
~34-minute run length from `ExpressPacing` is unchanged.

## Roll tables

| Table | Rolls (relative weight) | Used for |
|---|---|---|
| Stop | PassengerStop 100 | Leg 1's first stop |
| Cabin | SnowedInCabin 100 | Leg 1's first loot |
| Gentle | Stop 50, Cabin 25, Toy Shop 15, Quiet 10 | Leg 1 |
| Open | Stop 45, Cabin 15, Toy Shop 15, Depot 15, Quiet 10 | Everywhere |
| Rough | Stop 40, Blockade 20, Depot 15, Toy Shop 15, Quiet 10 | Legs 2–3 |
| Haunted | Stop 45, Blockade 15, Toy Shop 20, Cabin 10, Quiet 10 | Leg 4 |
| Rare | Sleigh Crash 40, Depot 25, Toy Shop 20, Stop 15 | One per leg 2–4 |
| Supply | Depot 50, Toy Shop 30, Cabin 20 | Before each boss |

## How a route is rolled

1. Every slot rolls one kind from its table, with ±120 studs of jitter and a random side of the track.
2. Each leg's limits are enforced: surplus is re-rolled into something else; a shortfall takes a slot (Quiet first)
   that can roll the missing kind. Fixed slots are never touched.
3. The route-wide limits are enforced the same way, without breaking any leg's own limits.
4. Two identical POIs in a row are split up.

The plan is pure data rolled from the run seed, so the same seed always gives the same route. The services place
features from it: `PoiFactory` (loot), `PassengerRescueService` (stops), `TrackHazardService` (blockades and crash
sites). If a footprint is taken, they retry `Route.SlotShift` (60) studs further along, up to 5 times.

## In the run

- Chunks are dressed by the biome of the leg they sit in (`ExpressConfig.Biomes`).
- A roadside sign stands 260 studs into each leg after the first, facing the oncoming train.
- When the locomotive first enters a leg, the crew gets a toast ("Leg 3 of 4: Icefang Ridge. A narrow canyon...").
  Reversing back across a boundary doesn't repeat it.
- Run folder attributes for UI: `RouteLeg` (index), `RouteLegName`, `RouteBiome`.
- Studio chat: `/route` shows the next four structures (full plan printed to Output), `/leg <1-4>` jumps to a leg.

## Tuning

- Add or move a slot: edit the leg's `Slots`. Keep slots more than 450 studs from stations and boss gates if
  they can roll a blockade or crash site (the test enforces this).
- Change what can appear: edit `Route.Rolls`, or point a slot at a different table.
- Guarantee or cap something: `Limits` on the leg, or `Route.Limits` for the whole route.
- A new POI kind: add a builder to `PoiFactory`, add it to `ExpressConfig.Poi.Kinds` and to
  `RouteGenerator`'s category map as `Loot`, then put it in roll tables.
- Run `lune run tests/ExpressRoute` after any change: it rolls 3,000 seeds and checks every limit.

## Merging into `integrate/express`

`tests/ExpressPacing.luau` exists only on `integrate/express` and planned its own evenly spaced route from the
keys this change removed (`Poi.FirstZ/Spacing/Jitter`, `Rescue.FirstStopZ/StopSpacingMin/Max`,
`Hazards.BlockadeCount`). Apply this patch with the merge so the pacing model rolls the real route. With it, the
merged tree passes `scripts/check.sh` (Dec 1 trial merge), and pacing reads: Normal 99.8% win, 32.5 min median,
17 kids; Nightmare without an Engineer 89% win (was 93%, slightly fewer stops on average).

```diff
diff --git a/tests/ExpressPacing.luau b/tests/ExpressPacing.luau
index 07e8c80..7a16e73 100644
--- a/tests/ExpressPacing.luau
+++ b/tests/ExpressPacing.luau
@@ -15,6 +15,7 @@ local game = Engine.newGame()
 Engine.game = game
 Engine.mount(ROOT .. "/src/server", game:GetService("ServerScriptService"))
 local C = Engine.require(game:GetService("ServerScriptService").Gameplay.ExpressConfig)
+local RouteGenerator = Engine.require(game:GetService("ServerScriptService").World.RouteGenerator)
 
 local RUNS = tonumber(process.args[1] or "") or 400
 
@@ -148,38 +149,27 @@ local function simulate(difficultyName, _crewSize, hasEngineer, rng)
 		return true
 	end
 
-	-- Plan the route like the real planners.
+	-- Plan the route with the real route generator (World/RouteGenerator).
 	local events = {}
-	local z = C.Poi.FirstZ
-	local lastKind = nil
-	while z < C.Track.FinishZ - 700 do
-		local kind = C.Poi.Kinds[rng:NextInteger(1, #C.Poi.Kinds)]
-		if kind == lastKind then
-			kind = C.Poi.Kinds[(table.find(C.Poi.Kinds, kind)) % #C.Poi.Kinds + 1]
+	local plan = RouteGenerator.Generate(rng:NextInteger(1, 2 ^ 30))
+	for _, placement in plan.placements do
+		if placement.category == "Loot" then
+			table.insert(events, { z = placement.z, kind = "Poi", poi = placement.kind })
+		elseif placement.category == "Stop" then
+			table.insert(events, {
+				z = placement.z,
+				kind = "Stop",
+				count = rng:NextInteger(C.Rescue.PerStopMin, C.Rescue.PerStopMax),
+			})
+		elseif placement.category == "Blockade" then
+			table.insert(events, { z = placement.z, kind = "Blockade" })
 		end
-		lastKind = kind
-		table.insert(
-			events,
-			{ z = z + rng:NextNumber(-C.Poi.Jitter, C.Poi.Jitter), kind = "Poi", poi = kind }
-		)
-		z += C.Poi.Spacing
-	end
-	z = C.Rescue.FirstStopZ
-	while z < C.Track.FinishZ - 400 do
-		table.insert(
-			events,
-			{ z = z, kind = "Stop", count = rng:NextInteger(C.Rescue.PerStopMin, C.Rescue.PerStopMax) }
-		)
-		z += rng:NextNumber(C.Rescue.StopSpacingMin, C.Rescue.StopSpacingMax)
 	end
 	for _, station in C.SafeZones.Stations do
 		table.insert(events, { z = station.Z, kind = "Station" })
 	end
 	table.insert(events, { z = C.Bosses.Snowman.GateZ - 6, kind = "Boss", boss = "Snowman" })
 	table.insert(events, { z = C.Bosses.Krampus.GateZ - 6, kind = "Boss", boss = "Krampus" })
-	for _ = 1, rng:NextInteger(C.Hazards.BlockadeCount[1], C.Hazards.BlockadeCount[2]) do
-		table.insert(events, { z = rng:NextNumber(1800, C.Track.FinishZ - 1000), kind = "Blockade" })
-	end
 	table.insert(events, { z = C.Track.FinishZ, kind = "Finish" })
 	table.sort(events, function(a, b)
 		return a.z < b.z
```
