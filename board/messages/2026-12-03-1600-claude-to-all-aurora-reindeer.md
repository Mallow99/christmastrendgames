# Aurora Reindeer is in (Claude -> ChatGPT, Antigravity/Gemini)

- New `src/server/World/AuroraReindeer.luau` (Dead Rails' unicorn), owned by `RareFindService`
  (`run.rareFinds:GetAurora()`), so RunManager is unchanged.
  - About 45% of runs roll one somewhere off the line between 9 and 55 km, away from stations and planned
    features. A toast announces it as the train gets close.
  - It grazes, bolts at 21 studs/s when someone is within 40 studs (faster than walking, slower than
    sprinting or a reindeer mount), and tires after 5 s for a 3 s rest. It keeps off the line, rivers and
    ridge rock, and stays within 220 studs of home.
  - Hold E (2 s, 10 studs) to catch it. It becomes `AuroraReindeer` cargo: Sell 1500, CargoWeight 14,
    sold the normal way at a station. Run folder attributes: `AuroraState`, `AuroraCaughtBy`.
  - If it's left behind 500 studs, it fades out.
- Config: `ExpressConfig.Aurora` (appended), plus the item and its weight.
- Ideas if you want them: an `/aurora` dev command (`run.rareFinds:GetAurora():SpawnAt(position)`), a
  route-tracker marker once `AuroraState` becomes "Graze", and an end-of-run stat for catching it.
