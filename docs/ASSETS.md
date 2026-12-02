# ASSETS

How art plugs into Gift Wrap Rush so it can be **replaced without touching code**. The visual style is not decided yet (see "Style status" below). Until it is, every model in the game is a placeholder that follows a contract, and the art pass swaps files, not code.

## The rule

1. Art lives in `assets/` and nowhere else. Code never builds art from scratch except throwaway debug visuals.
2. Code reaches art only through `src/shared/AssetRegistry.luau`, by **kind and key** (for example `AssetRegistry.Clone("Gifts", "BoxedToy")`). Keys come from config data, so new art can be a new file plus a data change.
3. Code depends only on the **contract** for that kind: the model's pivot, its size envelope, and a few named markers or attributes listed below. It never reads an art part's name, colour, material or position.
4. UI colours, fonts, corner radii and strokes live in `src/shared/Config/Theme.luau`. UI code reads the theme; it never hard-codes a colour or font.
5. Timings that shape the look (wrap animation length, pop durations) live in `Tuning`, like every other number.

If an art change forces a code change, the contract was too loose. Fix the contract in this file first.

## Layout and mapping

| Source | Instance at runtime | What it holds |
|---|---|---|
| `assets/Shop/<Key>` | `ReplicatedStorage.Assets.Shop.<Key>` | Whole shop shells (one per property) |
| `assets/Gifts/<Key>` | `ReplicatedStorage.Assets.Gifts.<Key>` | The unwrapped object a customer brings |
| `assets/Parcels/<Key>` | `ReplicatedStorage.Assets.Parcels.<Key>` | The wrapped shape that replaces it |
| `assets/Characters/<Key>` | `ReplicatedStorage.Assets.Characters.<Key>` | Customers and other non-player figures |
| `assets/Fixtures/<Key>` | `ReplicatedStorage.Assets.Fixtures.<Key>` | Upgrades that appear in the shop (Stock Rack and so on) |
| `assets/Decor/<Key>` | `ReplicatedStorage.Assets.Decor.<Key>` | Seasonal shop and street dressing. Keys are in `src/shared/Config/Decor.luau`. |
| `assets/Cosmetics/<Key>` | `ReplicatedStorage.Assets.Cosmetics.<Key>` | Express shop previews and equipped skin models. Keys are in `src/shared/Contracts/MonetizationConfig.luau`. |

`default.project.json` maps `assets/` to `ReplicatedStorage.Assets`, so both the server (which clones shops) and clients (which clone presentation models) can reach the templates. The file name is the key: `assets/Gifts/BoxedToy.model.json` and `assets/Gifts/BoxedToy.rbxm` both become `Assets.Gifts.BoxedToy`. Never keep both at once.

## Contracts

Every asset, whatever its kind:

- Is a `Model` with `PrimaryPart` set. Code moves it with `PivotTo` only.
- Has every `BasePart` anchored and contains no scripts, welds or constraints.
- Carries the attribute `Placeholder = true` while it is a stand-in. Final art removes it (or sets `false`). `lune run tests/Assets --report` lists what is still placeholder.
- Uses Roblox's built-in materials, fonts and shapes unless the owner has approved an upload (meshes, decals, textures and sounds all need the owner's Studio or account).

| Kind | Pivot | Size envelope | Facing | Required markers or attributes |
|---|---|---|---|---|
| Shop | Floor's top surface, plot centre | Within 14 × 14 studs, Y −1 to 10.5 | Open front toward +Z | `Markers` folder with invisible, non-colliding Parts `GiftZone`, `CustomerSpot`, `PlayerSpot`, `DisplayArea`, `CameraAnchor`. `CameraAnchor` may carry a `FieldOfView` number. |
| Gift | Bottom centre | Fits inside the shop's `GiftZone` (4.8 × 6 × 3) | Front faces the model's LookVector (−Z) | `CanCollide` off on every part |
| Parcel | Bottom centre | Fits inside `GiftZone` | Front faces −Z | Every part that shows paper has `WrapRole = "Paper"`; every part that shows ribbon has `WrapRole = "Ribbon"`. Code recolours them from the chosen materials. Other parts are left alone. |
| Character | Between the feet, on the ground | Within 4 × 6 × 2 (the body fills the `CustomerSpot` volume; arms may reach past it) | Faces −Z | `CanCollide` off. Optional `Pose` child models later. |
| Fixture | The shop's pivot (author it in shop-local coordinates) | Inside the shop plot and outside every marker volume | n/a | None yet |
| Decor | The shop's pivot (author it in shop-local coordinates) | Inside the shop plot, or in the outdoor strip seen through the window (X −7 to −14.5, Z −12 to 12, down to 2.5 below the ground). Outside every marker volume and clear of the camera's view of the gift and customer. | n/a | `CanCollide` off. Indoors it decorates walls, ceiling, door and window only, so it never clashes with fixtures. Plots line up along Z, 24 studs apart, so the outdoor strip never overlaps a neighbour's. |

Express cosmetic models:

| Key | Pivot | Size envelope | Required markers or attributes |
|---|---|---|---|
| `AuroraLocomotive` | Chassis center | Within 12 × 16 × 32 studs, nose toward +Z | Preview only. Match the lead locomotive's Aurora Line paint. |
| `AuroraLantern` | Existing Warmth Lantern handle center | Within 1.25 × 2 × 1.25 studs, grip stays at the pivot | The server welds the parts to the native handle. All asset parts have `CanCollide`, `CanTouch`, and `CanQuery` off. |

Shop markers in detail (from B9, positions relative to the shop pivot):

| Marker | Meaning | Default |
|---|---|---|
| `GiftZone` | Clear volume above the counter. Gifts rest on its bottom face, centred. The oversized teddy fills it. LookVector faces the camera. | Centre (−2, 6.2, −1.3), 4.8 × 6 × 3 |
| `CustomerSpot` | Customer body volume, feet on its bottom face, LookVector is the facing | Centre (−5, 2.5, −1.4) |
| `PlayerSpot` | Where the player's character is held | Centre (−0.4, 2.5, −3.6) |
| `DisplayArea` | Showcase shelf volume for mastered miniatures | Centre (3.9, 4.95, −6.05) |
| `CameraAnchor` | The fixed camera's CFrame | (−0.6, 9, 6.6), FieldOfView 54 |

Reserved shop zones for later fixtures (keep art out of them until those tasks land): Stock Rack behind the player under the sign; Wrapping Bench at the counter's right end; Express Counter pickup lane on the open front floor; Apprentice table by the right wall (it may replace the crate).

## The walkable shop (Nov 29, `docs/BIBLE.md`)

Three more kinds, used by `src/server/Loops/Shop/World.luau`. Keys are in `Config/Shop.World`. `tests/Storefront.luau` checks every name below on the built place, so a swap that drops one fails there.

| Kind / key | Pivot | Envelope | Code finds |
|---|---|---|---|
| `Street/HollyLane` | Authored in world coordinates (placed as built) | Any | `Plots/Plot<n>`: invisible Parts with `Slot = n`, at least 6, not overlapping. Each is a shop's pivot (sidewalk height, front toward +Z). `Lots/Plot<n>/Warehouse1`–`3`: independent invisible pads for the matching shop plot. `Markers/CustomerSpawnWest` and `CustomerSpawnEast`. |
| `Street/Warehouse`, `Street/WarehouseForSale` | Ground centre of each warehouse pad, front toward −Z | Within 24 × 18 studs. Keep the walkways around pads clear. | Owned warehouse has an invisible `Markers/OwnerSign` part for the owner's name. The sale sign is part of the replaceable asset. |
| `Shop/Storefront` | Floor's top, plot centre, front toward +Z | Inside its plot (40 × 30). Signs and awnings may overhang the sidewalk by 1 stud. | `Markers/` (invisible, non-colliding): `PlayerSpawn` (outside the front wall), `Entrance`, `Outside`, `CustomerSpot`, `CustomerSpot2`, `ClerkSpot`, `WrapSpot`, `WrapSpot2`, `Register`, `Queue1`–`3`, `CratePile` (crates stand on its bottom face), `Computer`, `LoadingDock`, `StockerSpot` and `WrapperSpot` (where hired staff stand). `Shelves/Shelf1`–`6` models, each with a `Display` Part (attributes `Rows` and `Columns`; gifts fill it as a grid, bottom row first, resting on each row's bottom face) and a `Front` Part (where the Stock prompt sits and customers will stand). `WrappingWall/`: one Part per paper and ribbon in `Config/Shop`, with attributes `Kind` (`Paper` or `Ribbon`) and `Material` (a `Config/Materials` key). |
| `Props/Crate`, `Props/PaperRoll`, `Props/RibbonSpool` | Bottom centre | Crate about 2.6 × 1.8 × 2.6. Rolls are hand-held. | Rolls mark the chosen material with `WrapRole = "Paper"` or `"Ribbon"` and cosmetic caps with `RollTrim = true` on separate parts. Every part is non-colliding. Code unanchors and welds props when they are carried or held. |
| `Decor/StorefrontHoliday`, `Decor/HollyLaneHoliday` | Match `Storefront` and `HollyLane` respectively | Storefront wall and window trim, and town-square display. Keep the entrance, prompt markers, sidewalks and road clear. | All parts are anchored and have `CanCollide`, `CanTouch` and `CanQuery` off. |
| `Decor/ShopFireplace`, `Decor/ShopToyTrain`, `Decor/ShopWindowLights` | Match `Storefront` | Keep decor against the front wall and clear of the entrance, bays, shelves and prompt markers. | Same non-colliding and query rules as the seasonal layers. Upgrades reference these keys in `Config/Shop.Upgrades`. |

Gifts on shelves are the same `Gifts/<key>` models as before, scaled down to fit a cell.

Customers reuse `Characters/Customer` as it is (still anchored). The world moves the whole model along the markers (sidewalk → `Outside` → `Entrance` → a shelf's `Front` → `CustomerSpot` or `Queue<n>` → back out), turning it to face where it walks, so its front must be its LookVector. It adds a `Holding` child (a gift or a wrapped parcel, about 1.6 studs) in front of the chest and a wish bubble 7.5 studs above the feet (`Config/Shop.World`). The gift on the wrap counter fills the `WrapSpot` marker: the `Gifts/<key>` model until the paper goes on, then the recipe's `Parcels/<key>` recoloured.

## Materials (paper and ribbon)

Paper and ribbon are **data**, not models: `src/shared/Config/Materials.luau` gives each one a stable key, a word, a symbol and a colour. Swatch buttons and parcel recolouring are drawn from that data. A future pattern (stripe, snowflake, plaid) is an optional extra field; if it needs an uploaded image, the owner uploads it and pastes the ID into that field.

## Sounds

Sounds are **data** too. `src/shared/Config/Sounds.luau` lists the cues with an `Id` and a `Volume`. `Id = 0` means silent. To add a sound, paste an asset ID the experience is allowed to play into the corresponding cue.

`src/shared/Shop/SoundCues.luau` maps confirmed actions to paper rustle, wrong roll, bow snap, register, quiet staff payout, upgrades, product unlocks, truck deliveries and the holiday sting. `SoundController` plays them locally. Studio's Output reports asset load failures. Sound reinforces visual feedback so the shop is playable muted.

## Swapping in final art

1. Build the replacement in Studio (or any tool) so it meets the contract for its kind. Keep the same key.
2. Export it as `<Key>.rbxm` into the same `assets/<Kind>/` folder and delete the old `<Key>.model.json`.
3. Run `bash scripts/check.sh`. The asset tests fail with the exact contract that was broken.
4. Nothing else changes. If something else has to change, update this file and the contract test first.

Scene lighting (dusk, chosen by the owner on Nov 29: "late-night Christmas Eve shopping") is `Lighting` in `default.project.json`. To restyle the UI, edit `Theme.luau`. To retime animations, edit `Tuning`. To change sounds, edit `Sounds.luau`.

## Style status

Undecided, on purpose: the owner will choose the visual style after the playable skeleton exists. Placeholders use the `DESIGN.md` palette so screenshots stay readable, but they commit to nothing. Explored so far (not adopted): a stop-motion "holiday special" look (felt and wood materials, round puppet customers, stepped 12 fps animation, painted night window, felt garland). It needs no uploads, so it stays an easy option. Whatever is chosen, styles must stay **original**: no characters, designs or names from existing specials or films.
