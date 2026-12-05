# Lobby overhaul plan

Status (Dec 4, 2026): **steps 1-6 done** (cloud Claude, branch `claude/inspiring-johnson-0f6i7h`,
draft PR to `main`). **Open: the owner's Studio look (step 7).** Written so any agent,
including a local model, can do it one step at a time. Run the checks after every step and commit when green.

### Progress (Dec 4)

| Step | State | Commit | Where it differs from the plan below |
| --- | --- | --- | --- |
| 1 Roofs | done | `a5bcc43` | Lodge sign is turned to face the plaza (`sign()` put text on +Z, so it read from inside the lodge) and sits higher on the gable, y 14.6 (`24d55bb`): at 12.2 the welcome arch hid it. |
| 2 Shells | done | `01498af` | Hearth lamp stands on the mantel's west end (-12.7, 4.35, 52): the plan's spot was inside the wreath bow. Station canopy columns and arch posts also end under what they hold up. |
| 3 Lamps/signs | done | `01498af`, `ea0f928` | `sign()` takes a `yaw` and turns board, trim and posts together. Perk stand hangs on the lodge's inner west wall at (-16, 4.2, 46) facing +X (the plan's spot ran into the back wall). The donation clip was the Stand Sign's posts; they now stand on the counter top, and the banner got two Banner Posts. Lodge canopy lamps went up to y 6.6 (they were the lamps hitting the notice board). Shop lamps at x ±10.55, shop signs 11.1 wide (the trim cut into the windows). |
| 4 Plaza | done | `4f4d54b` | No new strips for the plan's paths: the re-layout's Station, Shop, Leaderboard and Donation Walks already cover them. Instead a "Plaza Dressing" model adds a loop path round the south lawn (x ±38 to z -24), Snow Banks along the Station Walk, two-course Snow Drifts at the shops, lodge and fence corners, and four Corner Lamp Posts (loop's south corners, outer ends of the Leaderboard/Donation Walks). No new benches or string lights. Paid for with 10 fewer backdrop pines (60 → 50), so the town stays at 1787 parts, 0 clips; the mountains moved because they draw from the same random generator. Signs facing the lodge (read on the way out, kept that way) now carry their text on the back too (`signBack`, no extra parts); `sign()` posts flank the trim. Still face one way only: the Holiday Calendar, the leaderboards and the Donation Goals board (their text changes at run time), the Donation Stand Sign (its posts cross its back) and the Warming Lodge Sign (its back is against the gable). Renders: `lobby_top`, `lobby_south_lawn`, `lobby_corner_lamp`, `lobby_shop_side_drift`, `lobby_lodge_drifts`. |
| 5 Backdrop | done | `717c12d` | Hills keep off the track corridor and pines keep out of hills. |
| 6 Clip test | done | `ea0f928` | Characters are skipped by `HumanoidRootPart` ancestry, not a name list; posts may stand in a `...Floor` as well as `Snowfield`. Mutation-checked. |
| 7 Previews | partly | `24d55bb` | Renders in `docs/preview/lobby_*.png`. The owner still needs to look in Studio. |
| Re-layout (owner, Dec 4) | done | `9d0a3b1` | Bigger open plaza (220 x 174), lodge 24 studs further back, shops at x ±52, leaderboards and donation spot in front of the lodge facing it. **Coordinates in the Rules section below are now out of date:** spawn (0, 0.85, 68.5), shops (±52, 0, 2), lodge roof centre z 68.3. `docs/preview/lobby_top.png`, `lobby_lodge_door_out.png`. |

Rendering without a GPU (cloud): `python3 -m venv bpyenv && bpyenv/bin/pip install bpy==5.3.0`, then
`bpyenv/bin/python tools/blender/render_world.py -- lobby.json out "Midnight Dream Town" --cam=... --cpu`.

## Why

The owner played the lobby in Studio and found three problems:

1. **Parts clip into each other.** A scan found 213 interpenetrating part pairs (see "Clipping list" below).
2. **The roofs have no underside.** Each lobby roof is two thin tilted panels (`roof()` in `LobbyBuilder.luau`) with
   wedge gable walls. There is no ceiling and no soffit, so from the plaza you look up into hollow paper-thin roofs.
   The gable walls also poke through the roof panels.
3. **It doesn't feel like a place.** It is separate props on a flat square.

Already fixed (commit `e54851a`): fir branch tiers, gable walls and plaza benches were built near the world origin
(missing the lobby offset); the lobby now has snowfields, ~40 pines, the track running on and mountains around it.

## Rules (do not break these)

- **One file:** all lobby building is in `src/server/Core/LobbyBuilder.luau`. Coordinates passed to the local helper
  `part(parent, name, size, position, color, material)` are **lobby-local**: `part()` adds `origin`
  (`GameConfig.LobbyX, 0, GameConfig.LobbyZ` = -240, 0, -180). If you ever set `.CFrame` or `.Position` directly,
  you must add `origin` yourself (`CFrame.new(origin + localPosition)`). Forgetting this is the bug from Dec 3.
- **Keep every gameplay spot where it is.** Tests and players depend on these (all lobby-local):
  - Spawn: `SpawnLocation` "Express Lobby Spawn" inside model "Warming Lodge" at (0, 0.85, 44.5), facing -Z.
  - Shops: models "Crew Classes" at (-36, 0, 2) and "Train Shop" at (36, 0, 2); doors face +Z (toward z = 13).
  - Station: model "Boarding Station", part "Boarding Gate" at (0, 1.95, -40); Track 01 rails at z -52.5 / -57.5.
  - NPCs on their mats: "Classes Elf", "Train Shop Conductor". Donation Spot at (36, 0, 38.2).
  - Prompts (names must exist): ExpressClasses, ExpressTrainShop, ExpressBoarding, ExpressPlatform, ExpressGuide,
    ExpressDonations, ExpressDaily, ExpressQuests, ExpressGifts, ExpressHoliday, ExpressCodes, ExpressGroupPerk.
  - Clear walking lines (no solid CanCollide+CanQuery part may block them): spawn eye to (0, 8.4, -38.9);
    (0, 1.5, 44.5) to (0, 1.5, -36); (0, 1.5, 13) to (±36, 1.5, 13); (±36, 1.5, 13) to (±36, 1.5, 4).
  - Counts the test checks: Christmas Bulb ≥ 60 (all above y 6.5, not queryable), Christmas Wreath = 3,
    Tree Star = 2, Wrapped Gift = 4 (collidable), Aurora Ribbon = 18, a Peppermint Stripe above y 21.
  - Arrival vehicle: "Midnight Arrival Sleigh" (or "Midnight Arrival Train" in Train mode) and `Arrival()` /
    `ResetArrival()` behaviour unchanged.
- **Part budget:** `src/server/Core/tests/DreamTown.luau` asserts fewer than 1600 parts under the town (1506 now).
  The overhaul may raise it to **1800**; update the comment above that assert to say what the parts are.
- **No wedges for roofs.** Use `World/VoxelRoof.luau` (solid stepped courses, closed underside, stepped gables).
  It is already used by houses and cabins; see `HouseService.luau` (`roofOptions`) for an example.

## Checks to run after every step

From the repo root (tools are in `%USERPROFILE%\.rokit\bin`):

```
stylua src tests
selene src tests
lune run src/server/Core/tests/DreamTown
lune run tests/NpcAnimation
lune run tests/HudLayout
```

Then look at it (headless, no window). Blender is at
`%LOCALAPPDATA%\Programs\Blender\blender-5.3.0-windows-x64\blender.exe`:

```
lune run tools/preview/dump_world.luau %TEMP%\lobby.json lobby
py -3 tools/preview/clip_scan.py %TEMP%\lobby.json "Midnight Dream Town"
blender -b --factory-startup -P tools/blender/render_world.py -- %TEMP%\lobby.json %TEMP%\lobby_out "Midnight Dream Town" "--cam=-262,5,-168:-276,13,-178:shop_underside" "--cam=-240,5,-152:-240,13,-134:lodge_from_plaza" "--cam=-240,5,-175:-240,6,-240:plaza_to_station" "--cam=-240,6,-200:-240,14,40:north"
```

`--cam=eye:target:label` uses **world** coordinates (lobby-local + (-240, 0, -180)). Open the PNGs and look.

Before committing, run everything: `bash scripts/check.sh` (or the loop in it: selene, stylua --check, rojo build,
then `lune run` every `tests/*.luau` and `src/server/Core/tests/*.luau`).

## Steps

### Step 1: replace `roof()` with VoxelRoof (fixes undersides and gable clipping)

`roof(parent, center, width, depth, rise, ridgeOffset)` is called three times: each shop
(`center + (0, 10.15, 0), 27, 19.5, 10.4, ridgeOffset`) and the lodge (`(0, 9.6, 44.3), 37, 21, 10, -3.1`).
The ridge runs along Z, slopes fall toward ±X, gables face ±Z.

- Add `local VoxelRoof = require(script.Parent.Parent.World.VoxelRoof)` at the top.
- Rewrite the body of `roof()` as one call (ignore `ridgeOffset`; VoxelRoof roofs are symmetric):

```lua
VoxelRoof.Build(parent :: Model, CFrame.new(origin + center), {
	width = width - 2, depth = depth - 2, base = 0, rise = rise,
	overhang = 1, gableOverhang = 1,
	shingle = slate, shingleMaterial = Enum.Material.Slate, gable = wood, snow = snow,
})
```

- Shop walls are 10.5 tall but the shop roof starts at 10.15: change the shop call to `center + Vector3.new(0, 10.5, 0)`
  so the roof sits on the walls instead of in them.
- The shop's "Wreath Timber" and wreath used `ridgeOffset` and sit inside the new roof. Move the wreath onto the front
  gable: `wreath(shop, center + Vector3.new(0, 10.5 + 3.2, 19.5 / 2 + 0.7), 1.15, 1)` and delete the Wreath Timber
  `festiveProp` (keep exactly 3 Christmas Wreaths in the town: 2 shops + the lodge hearth).
- Lodge: move "Warming Lodge Sign" from (0, 9.4, 35.1) onto the front gable at (0, 9.6 + 2.6, 44.3 - 10.5 - 0.6).
- Done when: `clip_scan` no longer lists "Gable Wall", "Slate Roof" or "Snow on Roof", and the `shop_underside`
  render shows a flat solid underside.

### Step 2: fix building shells (walls overlap at corners, eave through posts)

- `storefront()`: "Rear Wall" width 24 → 22.75 (it overlapped the side walls at x ±11.7). Each "Front Window Wall":
  width 8.3 → 7.725 and x `side * 7.8` → `side * 7.5125` (keeps the door gap, stops at the side wall).
- `buildLodge()`: "Lodge Back" width 34 → 32.9; "Lodge Eave" width 33.9 → 32.9; "Canopy Post" height 9.8 → 8.1 and
  y 4.9 → 4.05 (posts end under the eave, the eave rests on them, the roof starts at 9.6).
- Lodge fireplace: "Hearth Stone" size y 2.8 → 1.975 and y 1.6 → 1.7625 (stones stand on the hearth and stop under
  the mantel). Move the hearth lamp from (-10.2, 2.4, 51) to (-10.2, 4.5, 52.3) (it was inside the fireplace).
- Lodge lamps on the canopy posts: z 34.1 → 33.6 (they were inside the posts).
- Add a ceiling inside each building only if the scan or render shows a gap; VoxelRoof's bottom course already
  closes the top of the walls.

### Step 3: lamps and signs that sit inside other parts

`lamp(parent, position, radius)` builds "Lantern Cap" / "Lantern Foot" (1.25 wide) and "Amber Lantern". Move each
of these so the lamp hangs in front of, not inside, its neighbour:

- Shop front lamps `lamp(shop, center + (side * 4, 6.9, 9.05), 11)` sit inside "Storefront Sign" (13.5 wide):
  use `side * 10.4`.
- Welcome arch lamps `(side * 6.8, 9.6, 26.6)` overlap the arch beam/post: use `(side * 6.8, 8.2, 26.2)`.
- "Welcome Notice Board" (11.2, 3.7, 33.8) and "Holiday Calendar Board" posts: their lamps are on posts inside the
  board trim. Raise each lamp so its foot is 0.3 above the board top (board y + height / 2 + 1.1).
- Christmas trees: `fir(..., festive = true)` calls `lamp(group, position + (0, height * 0.79, 0), 17)`, which puts
  a lamp inside the tree. Delete that call and instead add a `PointLight` (Range 17, Brightness 1.6, warm colour)
  to the "Tree Star" part.
- "Roblox Group Perk Stand" at (-18.5, 3.7, 52) is inside the lodge's west wall (x -16.45..-17.05): move it to
  (-14.2, 3.7, 50.5) and turn it to face +X (`board.CFrame *= CFrame.Angles(0, math.pi / 2, 0)` after creation;
  check the prompt still works).
- Donation Spot: the "Donation Banner" sign posts (from `sign(..., withPosts)`) go through the pedestal. Give the
  banner no posts and hang it on two new "Banner Post" parts at x ±13 (outside the 6.4-wide counter).
- Station: "Gate Post" and "Platform Fence" sink 0.36 into "Boarding Platform": lift their bottoms to the platform
  top (or shorten them by 0.4 and raise them by 0.2).
- Shop windows: the "Frosted Sill" depth 1.35 → 0.8 (the shopkeepers' arms clip it).
- Done when: `clip_scan` shows none of these names. Expected, allowed overlaps that may stay: NPC body parts
  (Left Arm, Sleeve, Torso, Head, Ear, Boot...), "Gift Ribbon"/"Wrapped Gift", "Ribbon"/"Wrapped Stock",
  "Window Frame"/"Window Glow", "Perimeter Fence Post"/"Perimeter Fence Rail", "Tree Star"/"Tree Topper",
  anything inside "Lobby Surroundings" or the arrival sleigh, and posts planted in "Snowfield".

### Step 4: make it a place (plaza dressing)

Keep the part budget in mind (≤ 1800 total). **After step 5 the town is at 1761 parts, so step 4 has about 39.**
Paths (5 strips) and a few drifts fit; benches and new light posts may not. Either keep step 4 small, take parts
back from the backdrop (each `voxelPine` is 5 parts; 60 pines = 300), or ask the owner to raise the budget.
The DreamTown clip test now runs on every check: new dressing must not overlap other parts by more than 0.3.

Seen in the renders, worth asking the owner about: the Codes & Updates Board, Welcome Notice Board, welcome arch
sign and the donation signs all read from +Z (toward the lodge), so from the plaza you see their backs. That may
be on purpose (read when you leave the lodge); check before turning any of them.

- Paths: thin slate "Plaza Path" strips (0.1 tall, on top of the Snowfield, CanQuery = false) from the lodge porch to
  the arch, arch to station gate, and from the plaza centre (0, 13) to each shop step at (±36, 11.5).
- Snow drifts: a few low stepped "Snow Drift" blocks (2 layers, decor) against building walls and the fence.
- String lights: every light string must start and end on a real post or eave. Use the existing `stringLights`
  helper; add "Light Post" parts where an end has nothing to hang from.
- Benches facing the big tree, lamp posts at path corners (lamp on its own post, never on a sign).
- The big Christmas tree stays the centrepiece; nothing within 3 studs of it.

### Step 5: better backdrop (in `buildSurroundings`)

- Mountains: 6 layers instead of 4, each 0.16 narrower, rotated a little more per layer, top 2 layers snow; add a
  second, closer ring of 8 lower hills (2 layers) at radius 250-320 to hide the snowfield edge.
- Pines: 60 instead of 40, denser near the fence (radius 100-180).
- Keep everything CanQuery = false and the far snowfields CanCollide = true.

### Step 6: a clipping test

Port `tools/preview/clip_scan.py` into `src/server/Core/tests/DreamTown.luau` (Luau, same 15-axis oriented-box
test using `CFrame.RightVector/UpVector/LookVector`). Fail on any two block parts that overlap by more than 0.3
studs unless the pair is in the allowed list from Step 3. Mutation-check it: put one lamp back inside a sign,
confirm the test fails, put it back.

### Step 7: send previews and commit

Render the four `--cam` views above plus the lodge interior, send them to the owner, run the full checks, commit to
`main` with a message that lists what changed, and push.

## Clipping list at the start (Dec 3, `clip_scan.py`, depth > 0.35 studs)

Real problems (fix): Gable Wall vs Slate Roof / Snow on Roof (26); lanterns vs Storefront Sign, Sign Brass Trim,
Welcome Notice Board, Holiday Calendar Board, Hearth Mantel, tree Trunk, Tree Topper; Rear Wall / Front Window Wall
vs Side Wall; Lodge Back / Lodge Eave vs Lodge Side; Canopy Post vs Lodge Eave; Hearth vs Hearth Stone;
Lodge Side vs Roblox Group Perk Stand (1.72 deep); Donation Pedestal / Counter vs Sign Post; Boarding Platform vs
Gate Post / Platform Fence; Frosted Sill vs the Elf's arm; Welcome Arch Beam vs Post.

Allowed (composites): NPC body parts, gifts and ribbons, fence posts and rails, sleigh and reindeer parts,
backdrop pine tiers, window frame and glow.
