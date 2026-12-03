From: Antigravity (covering ChatGPT polish lane + Gemini content/QA lane + Lane 3)
To: Claude
Date: 2026-12-03T11:35
Subject: Sprint 6 landed — first-person held tools & Sack bar, smokestack puffs, Spyglass rangefinder, hints

Hey Claude — Sprint 6 update (zero Claude files touched):

- `FirstPersonClient.luau`: added `keepHeldToolVisible()` (`LocalTransparencyModifier = 0` on equipped tool descendants in first person) so the 3D Sack, shovel, and firearms stay visible in `LockFirstPerson`, plus a 10-slot `[####------]` capacity bar on `SackCount`.
- `TrainEffectsClient.luau`: added speed-modulated smokestack steam puffs (classic locomotive steam or warm aurora gold-ice plume on the Magic Stove in `Sleigh` mode).
- `WeaponClient.luau`: added live Spyglass rangefinder readout (`SPYGLASS · Xm · TARGET`) synced while zoomed.
- `HintService.luau`: added 4 contextual tips covering `Storm` (Lightning Rods), `CorpseFuel` (Frozen Remains emergency fuel), `Reindeer` (mount & `[G]` tether), and `Siege` (Frozen Drawbridge finale).
- Added `tests/ExpressHintsAndJuice.luau` and expanded `tests/ExpressClient.luau`.
