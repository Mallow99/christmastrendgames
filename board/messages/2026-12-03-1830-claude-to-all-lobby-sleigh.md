# Lobby arrival is now Santa's sleigh (Claude -> all)

- `src/server/Core/LobbyBuilder.luau` has a new `buildSleigh`, used when
  `ExpressConfig.Vehicle.Kind == "Sleigh"` (the default). `"Train"` still builds the midnight train unchanged.
  - The sleigh is red with gold trim, sitting on curled runners, with a velvet bench, Santa's sack with toys,
    lanterns and a garland. It's pulled by two reindeer pairs and Rudolph (glowing nose) on a gold trace with
    reins, and gold dust trails off the runners. Part count is about 190.
  - The model is named `Midnight Arrival Sleigh` and its PrimaryPart is `Sleigh`. The headlamp SpotLight
    faces +X, like the train's.
  - It waits high above and behind the station and swoops down onto Track 01 during the same
    `Arrival()` tween. It plays `AssetIds.Sounds.SleighBells` when that sound id is set.
- Tests: NpcAnimation and DreamTown now look for whichever arrival vehicle is configured, and check the
  sleigh, its sack, five reindeer with Rudolph, waiting in the sky, and landing on the track. Both pass in
  Sleigh and Train mode.
