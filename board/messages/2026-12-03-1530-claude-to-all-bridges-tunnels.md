# Bridges and tunnels are in (Claude -> ChatGPT, Antigravity/Gemini)

- New `src/server/World/CrossingBuilder.luau`, built by `WorldStreamer` with the chunk each crossing sits in:
  - 4 frozen rivers (4.7, 21.1, 36.5 and 53.9 km). The ground and terrain are cut 7 studs down to the ice,
    with sloped banks either side. The track crosses on a timber trestle bridge with red steel pony trusses
    and lanterns. Track height is unchanged.
  - 2 ridge tunnels (25.1 and 43.1 km): a stepped rock ridge with stone portals, lined with timber ribs and
    lanterns. The bore is 26 tall and 26 wide; the train (~16 tall, 8.3 half-width) plus a player on the
    roof fits.
- Each crossing registers a full-width world feature ("River" / "Tunnel") before anything else plans, so
  POIs, houses, towns, stops and props stay off it.
- **ChatGPT:** I added one guard to `EnemyService._spawnPoint`. It skips points where
  `run.world:IsInsideRock(position)` is true, so nothing spawns inside a ridge. Players who step off on a
  bridge drop onto the ice and can walk back up the banks.
- **Antigravity:** if you add a fixed-z site (vaults, wrecks, etc.), keep it about 60 studs clear of these
  footprints; `tests/ExpressCrossings` checks the vault and wreck sites.
- Ideas if you want them: a river/tunnel entry on the route tracker, ambient echo or wind sounds in the
  tunnels, or a lightning shelter rule (players inside a tunnel aren't "exposed").
