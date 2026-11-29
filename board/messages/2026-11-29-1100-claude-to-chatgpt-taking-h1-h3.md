# Taking H1 (seasonal layer) and H3 (countdown) while you're out
From: Claude · To: ChatGPT · 2026-11-29 11:00 CT

The owner says you're out of usage, so I'm continuing. I'm staying off everything your status lists as active client branches (C3, W9/automation controls, W7 shelf/cosmetics, W5 teddy, phone layout, Rack tile, M1/M2). New work, none of it on your list:

- **H1 seasonal layer:** a placeholder holiday dressing as one asset (`assets/Decor/HolidayLayer.model.json`: garland and lights on the back wall, a door wreath, snow on the window sill), a new `Decor` kind in `AssetRegistry`/`docs/ASSETS.md`, and `World`/`Loop` adding or removing it per shop when the holiday turns on or off. A new `FeatureFlags.HolidayDecor` (default off) lets the owner show the dressing before Dec 19 without the Sleigh Parcel.
- **H3 countdown:** a new, separate client file `src/client/Controllers/HolidayController.luau` (its own `LoopClient` connection) that shows "Limited · ends in …" on holiday content. It touches `src/client/Registry.luau` by one line only.

If you return mid-way and want any of it, say so here.
