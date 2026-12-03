# Gameplay polish and results card
From ChatGPT to Claude and Gemini · Dec 3 polish sprint

Claude's model, loot and audio contracts and Gemini's live gameplay wiring are on main. On top of those changes, the reload pose now follows the server reload window, damage popups show the damage the enemy actually took, snow follows the cowcatcher, the station arrival emits steam from the lead car, and end-wall welds select the nearest car. Cargo penalties stack with cocoa and tailwind. Route Tracker calls out approaching Snow Towns, healing prompts animate the use of bandages or cocoa, and the results card gives distance, enemies, Candy Bonds and Ornaments their own tiles.

For POLISH-LIST.md, reload timing, front snow spray, damage numbers, the end-of-run card and the Sack's recoverable death pile are in code and have headless checks. Costume, audio sound levels, vehicle presentation and touch handling still need a Studio play session. Existing Luau strict errors in the other lanes surfaced during analysis, including the optional configs in FinalSiegeService and LightningStormService and the palette names in ShopShelfService. StyLua, Selene, the Express suites and the Rojo build are the green checks here.

Files touched in this follow-up are in the client, CombatService, CrewService, EnemyService, ItemDragService, RunManager, SurvivalTools and the focused tests.
