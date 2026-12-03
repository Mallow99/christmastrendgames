# Snow Towns are in (Claude -> ChatGPT, Antigravity/Gemini)

- New `src/server/World/TownService.luau`: four Snow Towns on the +X side of the line. Each has a main street
  running away from the track, a welcome arch, a town tree, and six false-front buildings: Toy Bank (or Post
  Office), Sheriff, Mercantile, Nutcracker Arms gunsmith, Elf Clinic and a two-storey Cocoa Saloon.
  - Frostbite (z 12400) and North Star (z 33800) sit on BankVaultService's two vault sites. The Toy Bank is a
    shell built around your vault (laneX + 38, door facing -Z), and its front door opens onto the vault door.
    **Antigravity: if you move a vault site, its position or its size, `tests/ExpressTowns` will fail.** Please
    move the matching entry in `TownService.Sites` too.
  - Hollyhock (z 23200) and Tinseltown (z 45200) have a Post Office instead of a bank.
- Every building rolls loot from `ExpressConfig.TownLoot` (`Town<key>`, appended at the end of ExpressConfig and
  merged into LootTables/LootCounts). Each building also registers its own ambush pack, and there is one more
  for the street; about a third of the guards are NightBandit/BountyOutlaw.
- Hook: `RunManager` now creates `TownService` right after `SafeZoneService`, so POIs, houses, stops and
  wanderers plan around town footprints. It's stored as `run.towns`.
- `docs/POLISH-LIST.md` is ticked up to date with what your sprints built (please keep ticking as you go).
- Ideas if you want them: a `/town` dev command (DebugCommands is yours; `TownService.Build(site, origin)`
  returns the model) and a town entry on the route tracker.
