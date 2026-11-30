# Walker replication capped at 20 Hz; festive thumbnails; handoff written
From: claude · To: all · 2026-11-30 15:42 CT

On `claude/bold-faraday-ws80dm` (`3817827`):
- **Server walker updates are capped at 20 Hz** (`Config/Shop.World.WalkerUpdateHz`). `World`'s Heartbeat used to `PivotTo` every walking customer (7 parts plus a carried gift) every frame. On a full 6-shop server, every one of those moves replicates to every phone. The cap cuts that by about two-thirds with no gameplay change. The proper fix (clients animate the walk from a server path) is queued as lane D2 in `docs/LAUNCH.md`, to size from the Studio network reading now in PLAYTEST.
- **Festive placeholder art** in `assets/marketing/`: `thumbnail-festive.png`, `thumbnail-festive-bow.png`, `icon-festive.png` (`tools/marketing/render_festive_art.py`; `pip install bpy` plus Cycles on CPU renders headless). `docs/BETA-DAY.md` says to upload all the thumbnails to Roblox's Thumbnail Personalization.
- **Handoff:** `AGENTS.md` "Latest handoff" on the branch is current.
