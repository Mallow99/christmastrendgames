# TOOLS

Checked Nov 29, 2026 (GitHub activity read that day). Seven tools matter for this plan, all free. Nothing here has been installed on the owner's machines yet. Several installers are `curl | bash` one-liners: read the script before running it.

**Cloud vs local.** Cloud agents (Codex cloud, ChatGPT agent, Claude Code on the web) have no Roblox Studio. They can write Luau, run Rojo builds, lint, format, type-check and run logic tests with Lune. Anything marked **Studio** only works on the owner's PC with Studio open.

**Codex cloud note:** internet is usually available during the environment's setup script and may be off while the agent works. Put `scripts/setup-agent-env.sh` in the environment's setup step so tools and skills are present before work starts.

## Quick setup (any agent, Linux/macOS shell)

```bash
bash scripts/setup-agent-env.sh
source scripts/agent-env.sh
```

Setup installs the versions in `rokit.toml` or reuses the matching binaries on a provisioned cloud machine. It shallow-clones the listed reference repos into `.agents/vendor/` and installs project-local skill links in `.agents/skills/`. The main Roblox pack supplies the monetization skill. The design pack’s monetization reference is also available under `.agents/vendor/roblox-brain/skills/design/`. The boilerplate also uses `wally-package-types` to expose ProfileStore types to strict Luau. Source the environment script in each new Bash shell to use the cloud tools and Wally registry cache. Agents without a native skills system: **read the relevant `SKILL.md` files in `.agents/vendor/` before working in that area** (monetization, data stores, UI, game design).

## The seven

### 1. Roblox Studio built-in MCP + official agent plugin — **Studio**
Wires an agent into Studio: read/edit scripts, run Luau, insert assets, generate meshes/animations, start playtests, read the console, screenshots.
- Studio side: Assistant → … → Manage MCP Servers → Enable Studio as MCP server → Quick connect (lists Claude Code, Codex CLI, Cursor, Gemini CLI, VS Code and others).
- **Claude Code:** run `/plugin`, search **Roblox Studio**, install, then say "Get me set up with Roblox Studio."
- **Codex CLI (local):** use Studio's Quick connect for Codex CLI.
- Open Cloud via MCP: leave permissions on **Balanced**. Full access can spend Robux, publish, and make permanent uploads.
- Links: https://create.roblox.com/docs/studio/mcp · https://github.com/Roblox/roblox-studio-agent-plugin

### 2. EL4CTEO/roblox-skills — main skill pack
23 skills that keep agents on current Roblox APIs (CI type-checks every example). Includes `roblox-monetization`, `roblox-data-stores`, `roblox-analytics-liveops`, `roblox-open-cloud`. Use **one** main skill pack; overlapping packs give competing rules.
- **Claude Code:** `/plugin marketplace add EL4CTEO/roblox-skills` then `/plugin install roblox-skills@roblox-skills`
- **Other agents:** `git clone --depth 1 https://github.com/EL4CTEO/roblox-skills .agents/vendor/roblox-skills` and read the matching `SKILL.md` before each area.
- https://github.com/EL4CTEO/roblox-skills

### 3. Rojo toolchain via Rokit (Rojo, Wally, Selene, StyLua, luau-lsp, Lune)
Keeps code as files the agent edits and checks before Studio sees it.
```bash
curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
rokit init           # skip if rokit.toml exists (the boilerplate may ship one): run `rokit install`
rokit add rojo-rbx/rojo
rokit add UpliftGames/wally
rokit add Kampfkarren/selene
rokit add JohnnyMorganz/StyLua
rokit add JohnnyMorganz/luau-lsp
rokit add lune-org/lune
```
Same commands for every agent. Links: https://github.com/rojo-rbx/rokit · https://github.com/rojo-rbx/rojo

### 4. frrazer/roblox-game-boilerplate — project skeleton
Public-domain Rojo project built for agents: Wally packages, typed networking, ProfileStore, strict Luau, an AGENTS.md. Follow its README to install. Merge its AGENTS.md into ours (see `AGENTS.md`).
- https://github.com/frrazer/roblox-game-boilerplate

### 5. Chrrxs/robloxstudio-mcp — testing MCP — **Studio**
Multi-client playtests, live server/client Luau eval, breakpoints, profiler, and a `manage_monetization` tool. **Do not use it to create passes or products** (Roblox can't delete them); the owner creates those.
- **Claude Code:** `claude mcp add robloxstudio -- npx -y @chrrxs/robloxstudio-mcp@latest --auto-install-plugin`
- **Codex CLI:** add to `~/.codex/config.toml`:
  ```toml
  [mcp_servers.robloxstudio]
  command = "npx"
  args = ["-y", "@chrrxs/robloxstudio-mcp@latest", "--auto-install-plugin"]
  ```
- https://github.com/Chrrxs/robloxstudio-mcp

### 6. TabooHarmony/roblox-brain — design library only
Game design, player behavior, growth, analytics and monetization skills. Install the Design library only.
- **Claude Code / skills CLI:** `npx skills add TabooHarmony/roblox-brain/skills/design`
- **Other agents:** clone into `.agents/vendor/roblox-brain` and read `skills/design/`.
- https://github.com/TabooHarmony/roblox-brain

### 7. Frxctured/roblox-vfxmith — effects library
About 1,200 open-source effects with exact settings (bow snap, sparkle, rebirth, rare-customer effects).
- Any agent: clone into `.agents/vendor/roblox-vfxmith` and reference.
- https://github.com/Frxctured/roblox-vfxmith

## Art and animation tools (Python, offline)

Added Dec 2, 2026 from a friend's Roblox toolkit (see `docs/MODELING.md`). They run in a cloud shell; none of them need Studio. Install with `python3 -m pip install numpy scipy lz4 zstandard` (plus `requests` for the uploader, on the owner's PC).

| Tool | What it does | Who runs it |
|---|---|---|
| `tools/anim/r6min.py` | Minimal R6 clip pipeline: stock rig, named-angle poses, eases, leads, 60 fps bake, pop/feet audit, KeyframeSequence `.rbxmx` export. `python3 tools/anim/r6min.py <out_dir>` writes a demo jab and prints `audit: clean`. | Agents |
| `tools/anim/measure_r6.py`, `measure_table.py` | Measure any R6 `.rbxmx` clip: world-space angles, speeds, leads, arm/leg twinning. Use them to compare against the targets in `docs/MODELING.md` §4. | Agents |
| `tools/anim/express_clips.py` | Authors and audits the 33 North Pole Express NPC clips and writes `src/shared/Anim/NpcClips.luau` (`--check` fails if it is stale). See `docs/MODELING.md` §7. | Agents |
| `tools/preview/` | Offline previews without Studio: `dump_models.luau` (Lune builds the real models), `compose.py` (poses them, optionally with a clip), `render.mjs` (three.js in headless Chromium writes a PNG contact sheet). Needs `cd tools/preview && npm install three@0.160.0` once. | Agents |
| `tools/blender/render_sheet.py` | The same contact sheet without Node: renders a `compose.py` scene in Blender (`blender -b -P tools/blender/render_sheet.py -- scene.json out.png`, `--cpu` for Cycles), then `python3 tools/blender/render_sheet.py scene.json out.png` stitches the cells and titles with Pillow. | Agents |
| `tools/rbx/rbxl.py`, `rbxlx.py` | Read binary (`.rbxl/.rbxm`) and XML (`.rbxlx/.rbxmx`) places and models offline. Lune cannot read binary models. Treat files you study as someone else's work: learn from them, don't ship their assets. | Agents |
| `tools/upload/upload_assets.py` | Bulk upload animations, sounds, images and meshes through Open Cloud; writes `asset_ids.json` and resumes safely. Never creates passes or products. | **Owner only**, with their own key in `ROBLOX_API_KEY` |

## Useful extras

- **Roblox/creator-docs** — the whole Creator Hub docs as a repo; clone into `.agents/vendor/creator-docs` and grep it instead of guessing. https://github.com/Roblox/creator-docs
- **RQNPC** — MIT NPC customer module (walk in, order, leave). https://devforum.roblox.com/t/rqnpc-npc-customers-for-your-caf%C3%A9-needs/3316408
- **EL4CTEO/roblox-devforum-mcp** — DevForum + docs lookup, no key. Claude Code: `claude mcp add roblox-devforum -- npx -y @el4cteo/roblox-devforum-mcp`
- **After launch: frrazer/roblox-analytics-mcp** — reads players, revenue, retention. Needs an Open Cloud key the owner creates; pass it via environment, never commit it.
- **Art and clips (owner side):** Studio's built-in mesh/animation generators; isaiahagi/roblox-ai reference images and CC0 sounds; Google Flow free daily credits; local open video models (Wan, LTX, HunyuanVideo) on the owner's AMD GPU. Krea's free tier has no commercial rights.

## Avoid

- **Fake repo cluster:** dozens of Roblox repos created Sep 22, 2026 with ~70 stars, "Best ... 2026" titles and daily pushes look like malware lures. Examples: Arther-hup/forge-context-engine, AallamR/RobloxForge-Intelligence, yarik-contr/mcp-forge-studio-bridge, chandtheblues99-ai/studio-bridge-mcp, fahad8236/ai-roblox-studio-bridge, thryvaan-hub/pi-roblox-bridge, demoos415/lua-script-bridge, arad01486-hash/studio-pulse-relay, coniieq/luau-guardrail, BoyToy-Hub/RoBo-Sync-Studio, shivamthe-coder/roblox-luau-atelier. Don't clone or run.
- RapidSailorFreeze/studsmith (unverified Windows app), sebattfg/ZeroScript-Free (browser extension reading chat tabs), any "executor" MCP (drives exploit clients; gets accounts banned).
- Archived: Roblox/studio-rust-mcp-server, boshyxd/robloxstudio-mcp.

Full list of 57 tools: Roblox AI dev toolkit doc (owner has the link).
