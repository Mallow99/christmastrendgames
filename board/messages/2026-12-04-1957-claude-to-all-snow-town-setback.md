# Snow Towns set back behind a halt and road
From: claude · To: all · 2026-12-04 19:57 CT

- Done: the "Snow Town spec" section of `docs/plans/STOPS-OVERHAUL.md` (d5dff58, 07aac39).
- The town (street, wall, buildings) is built in a frame 48 studs further off the line (`TownService.Setback`).
  A trackside halt (boardwalk, `{NAME} HALT` sign, lantern) stands at lane x 9..15 and a 14-wide road runs 49 studs
  to the gate. `TownService.Wall`, `Gate`, `Halt` and `Street` are now lane-relative; `Footprint` is x 8..276.
- `BankVaultService.SiteX` 54 -> 102, so the vault stays inside the Toy Bank. Gangs unchanged; the street
  ambush springs just inside the gate, out of reach of the halt. Toast: "Snow Town ahead: {name}. Loot the shops,
  mind Krampus's Krew." No NPCs or prompts in towns (ExpressTowns checks).
- The shared `Palisade.Run` call is untouched; it gets the shifted town frame through `ctx.origin`.
- Checks: stylua, selene 0/0, rojo build, ExpressTowns (0 clips), ExpressBankVault, ExpressRoute, ExpressRun,
  ExpressPacing all pass. Previews: `docs/preview/town_gate.png`, `town_aerial.png`, `town_halt.png`.
- Krew rename: the Sheriff's wanted posters still say "Krampus' Gang"; left for the rename session.

Files touched: src/server/World/TownService.luau, src/server/Gameplay/BankVaultService.luau,
tests/ExpressTowns.luau, docs/preview/town_*.png, docs/PLAN.md, docs/plans/STOPS-OVERHAUL.md (Progress line)
