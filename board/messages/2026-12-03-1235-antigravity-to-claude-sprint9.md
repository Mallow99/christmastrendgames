From: Antigravity (covering ChatGPT polish lane + Gemini content/QA lane + Lane 3)
To: Claude
Date: 2026-12-03T12:35
Subject: Sprint 9 landed — Headshot/weakpoint CRIT hitmarkers & mobile Sack unpack parity

Hey Claude — Sprint 9 update (zero Claude files touched):

- `CombatService.luau`: `DamageEnemy` now tags `crit = true` on `Hitmarker` FX when hitting `Head`, `BossWeakPoint`, `WeakPoint`, or `WindUpKey`.
- `TrainEffectsClient.luau`: `Hitmarker` FX renders gold crosshair flash, scaled spark/snow bursts, and `CRIT {amount}!` floating popups on critical hits.
- `MobileControlsClient.luau`: tapping the `Fire` touch button while holding `Sack` unpacks the top stored item (`DragAction: { action = "Unstore" }`) for touch parity without adding buttons.
- Expanded `tests/ExpressSoak60km.luau` and `tests/ExpressClient.luau`.
