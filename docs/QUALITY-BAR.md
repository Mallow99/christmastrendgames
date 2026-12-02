# QUALITY BAR

What "good enough to ship" means for North Pole Express, and the mistakes that keep showing up in AI-built Roblox games. This is distilled from a friend's Roblox R&D pack (shared with the owner on Dec 2, 2026). The pack is private, so this repo keeps only the lessons, in our own words. It covers their studio's own launched and in-progress games plus their research digests. Art, animation and lighting rules are in `docs/MODELING.md`; this file covers everything else. Section 6 checks Express against these rules, using evidence from the code.

Treat third-party numbers (retention medians, CCU peaks, revenue claims) as rough. The friend's pack marks official Roblox guidance separately, and so does this file: **[Official]**.

## 1. Standing rules

**General**
- Prove a problem with evidence before fixing it: measure, print, or reproduce first. Don't fix a hallucinated bug.
- Mechanics before polish; reuse existing systems before writing new ones.
- Keep Studio testing short and targeted, with a written checklist (`docs/PLAYTEST.md`). Verify offline first: compile, lint, headless sims, renders.
- Original or licensed audio only, even for placeholders; audio is the most-policed takedown asset, and sound-alikes get flagged too. No ripped meshes, textures or skyboxes from other places.

**UI**
- Never cover the middle of the screen during play. Menus dock to an edge, fold away, and show one thing at a time.
- Tutorial tips are contextual, shown once, and never on top of another full-screen moment. The friend's playtesters said explainer text in the UI was unnecessary, and it was cut.
- Scale, not Offset. Design at 1280×720 with one `UIScale` per cluster (never full-screen, never inside a list layout). Under a parent `UIScale`, set a `ScrollingFrame`'s canvas by hand: `AutomaticCanvasSize` breaks there.
- Keep the bottom-left and bottom-right corners clear for the thumbstick and jump [Official]. Touch targets ≥ 44–48 px. No hover-only UI.
- One font family (two at most), one icon style, and a press reaction on every button (squish to about 0.92, release to 1.05, tweens 0.1–0.25 s).
- Spell out every offer exactly: what it multiplies, whether it is permanent, how it stacks. Show Owned, pending and unavailable states, and current → after ("x2 → x3").

**Audio**
- Music, SFX, UI and ambience on separate `SoundGroup`s, with player toggles.
- 3–4 variants plus pitch jitter on any sound that repeats often.
- One sound layer per event: a generic sting stacked on an effect's own sound plays every cast twice.

## 2. Common bugs (check for each one)

| Area | Mistake | What it causes | Check / fix |
|---|---|---|---|
| Data | Saves without a session lock; a failed load overwritten | Rollbacks and dupes. The friend's code review of one game found a rejoin loading a stale save, and a player leaving mid pass-check leaving their save locked on every server. | ProfileStore only (we do); never overwrite on a failed load; revalidate after every yield |
| Remotes | A rate limiter that silently drops input | Clicks "don't work" with no reason | Every rejected action gives visible feedback |
| State | Gameplay-critical state set as a client attribute | The server never sees it reliably (a block state in the friend's PvP game) | Critical state goes through a server-authoritative remote or table |
| State | Panel-close not resetting state | One-click exploit on a reset button | Reset state on every close and every death, respawn or area change |
| Spawning | Character placed before it finishes loading | Spawning in the wrong place | Place after the character and its parts exist |
| Network | `GetNetworkOwner()` from a LocalScript | Error | Server only |
| Cutscenes | An anchored HumanoidRootPart left over from a cutscene | Frozen players | Unanchor on every handoff |
| Multiplayer | Core interaction only tested solo | Hauling and physics bugs show up with 2 players | Test the core interaction with 2 players early |
| Animation | `LoadAnimation` on every play | 256-track limit, leaks | Cache one track per Animator |
| Animation | Wrong avatar type on the place | No walk or run animation | Check Avatar Settings after every publish or group move |
| Assets | Uploaded under a different owner than the experience | Sound or animation silent in live servers | Upload under the experience's owner (user vs group) |
| VFX | Effect parts left unanchored and collidable | Players shoved up or tripped | See `docs/MODELING.md` §5 |
| Studio | The command bar caches `require`d modules | Edited layouts or configs ignored | Clone the module before re-running |
| Studio | File → Import Roblox Model lifts inserted models | Markers land 50+ studs up | Restore CFrames from source data after import |
| Studio | A plugin's pick mode left on | The Explorer ignores every click | Turn the plugin off first |
| Studio | Saving a test place over the real place | Lost maps and settings | Never; keep them separate |
| Idle | Ignoring Roblox's ~20-minute idle kick | AFK rewards that never pay out | Design AFK and offline rates around it |

## 3. Combat feel (Express has weapons, turrets, enemies and bosses)

All of these land in the same few frames; clarity beats spectacle.

| Layer | Do | Tuning |
|---|---|---|
| Hitstop | Freeze the attacker's and victim's animations (`AdjustSpeed(0)`) | ~3–8 frames; longer for finishers and boss kills |
| Screen shake | Brief, fast falloff, in the hit direction | Small for light hits; a comfort setting |
| Flash | 1–2 frame Highlight on the victim | Must work at the lowest quality level |
| Sparks | Short pooled burst at the contact point | One emitter per effect type |
| Sound | Whoosh, thud, a different sound on block | Same frame; 3–4 variants plus pitch jitter |
| Knockback | Velocity plus a hurt reaction | Push for light hits, launch for finishers |
| Anticipation | Wind-up / active / recovery | Readable enemy wind-ups make fights fair |

- Hit detection uses spatial queries (`GetPartBoundsInBox`, `GetPartsInPart`, shapecasts) swept from last frame to this one, never `.Touched`. Once per target per swing; slightly generous.
- Hitboxes are active only in the active frames, driven by animation markers.
- Many projectiles: send *attacks*, not bullets (`{attackId, seed, startTime}`); every client computes positions from `workspace:GetServerTimeNow()`, moves pooled visuals with `BulkMoveTo`, and the server re-checks at 15–20 Hz.
- Cosmetic, high-frequency messages go on `UnreliableRemoteEvent` (~900 B cap). Aim for < 50 KB/s per client in, and test at 150–250 ms of simulated latency.

## 4. Engineering (mostly already ours; listed so nothing regresses)

- Server-authoritative everything; remotes carry intent; validate type, range, `math.isfinite`, ownership and distance; rate-limit every remote and prompt (token bucket).
- One server entry and one client entry, data-driven modules, `task.*` only, no obfuscation, no free models with `require(assetId)` backdoors.
- Performance: < 1,000 draw calls and < 1M triangles on a low-end phone (community aim < 500 draws). Keep unused maps and models in ServerStorage, use streaming for big maps (and never assume a part exists on the client), one Heartbeat loop, pooled objects, `BulkMoveTo`. Test on a real low-end phone, because the emulator lies about memory and speed.
- Measure with the MicroProfiler and Dev Console. LuaHeap, InstanceCount or PlaceScriptMemory climbing over a run means a leak.
- Private debug overlay (hitboxes, ping, state, server FPS) and a command console early (we have `DebugCommands`).

## 5. Discovery, first session, retention, money

**Store page**
- Premise = familiar verb + recognisable object + one surprising twist, drawable in three big shapes. Title: 2–6 plain words, action first, no keyword spam, and a stable name.
- Icon 512×512, readable at ~150 px: one subject, one action. Thumbnails 1920×1080 (< 3 MB): player → interaction → consequence, a face or character with emotion, nothing vital at the bottom, and everything shown must exist in the game.
- Run 2–5 thumbnails with personalization (the pack cites about +8.5% qualified play-through) and wait at least 7 days between changes. Judge by qualified play-through, not clicks.
- Misleading thumbnails, clones, duplicated metadata and "free Robux" bait get demoted [Official].

**First session**
- Get players to the fun within 5 minutes [Official]. In the friend's games the target was a first reward in < 60 s and a first upgrade at about 2 min.
- **No popups (buy, like, join group, favorite) before the first reward.** Prompt to favorite *after* it.
- A next goal is always on screen; end the first session on a "moment of joy" with the next target visible.
- Log every onboarding step as a funnel [Official] (`AnalyticsService:LogOnboardingFunnelStepEvent`, which AGENTS.md already requires).

**Retention**
- Roblox judges value over roughly 28 days: play-through, early bounce, play days, playtime, intentional co-play, fair spend.
- D1 = core loop, first session, performance; D7 = goals and variety; D30 = small updates every 2–4 weeks, bigger ones every 2–3 months, plus social systems [Official horizon guidance].
- Benchmarks disagree. GameAnalytics' median D1 is about 10% (top 10%: 15%), while genre blogs claim 20–35%. Use the dashboard's similar-experience band. D1 mostly measures the thumbnail and first impression; watch D2–D3.
- Standard hooks: daily streak, playtime gifts, group-join reward, group-gated codes, favorite prompt after the first reward, invite prompt plus a friend boost, private servers, leaderboards, live events.
- But logins and streaks with nothing new to do are slop. **Retention comes from news:** new legs, events, limited seasonal items.
- Fun with rewards off: if nobody would ride a run for 10 minutes without payouts, progression won't save it.

**Money (kid-safe)**
- Passes for permanent perks; developer products for repeatables through one idempotent `ProcessReceipt` (we do).
- The ladder that worked in the friend's games: a cheap first multiplier (~9–50 R$), then larger tiers, with the end still reachable for free players.
- No fake scarcity or fake countdowns [Official]. No pay-to-win in PvP. Don't make 2x-everything or pay-to-skip the whole business.
- Paid random items need every outcome's odds before purchase plus `PolicyService` checks [Official]. Our rule is stricter: fixed-price items only (AGENTS.md).

## 6. Express against this bar (Dec 2, 2026, checked in code)

| Item | Status | Evidence / next step |
|---|---|---|
| Onboarding funnel events | **Missing for Express.** Only the retired shop loop logs them. | `LogOnboardingFunnelStepEvent` appears only under `src/server/Services/AnalyticsService/`, and nothing in `src/server/Core` or `src/server/Gameplay` calls it. AGENTS.md requires it. |
| Favorite prompt after the first reward | Missing | No `PromptSetFavorite` in `src/` |
| Invite prompt plus friend boost | Missing | No `PromptGameInvite` / `CanSendGameInviteAsync` |
| Music/SFX settings and SoundGroups | Missing | No `SoundGroup` or settings code in `src/` |
| Per-biome lighting presets | **Done (Dec 2)** | `Config/BiomeLighting.luau`, blended in `TrainEffectsClient`; night is cold blue and brighter |
| Custom animations | **Done for NPCs (Dec 2)** | Stock R6 rig, 33 generated clips played by the client `NpcAnimator`; `docs/MODELING.md` §7 |
| Hitstop / hit flash on combat | **Done for enemies (Dec 2)** | `AnimSignal.Hit` → white flash, 60 ms hitstop, flinch (`NpcAnimator`) |
| Emit counts scaled by graphics quality | Missing | `:Emit(` in `TrainController` and `SeasonalLobby`, no quality check |
| `CollisionFidelity` on decor | Not set anywhere | Parts only for now; required once meshes land |
| Session-locked saves, BindToClose, idempotent receipts | Done | `ProfileStore`, `DataService`, `MonetizationService` |
| Daily / Advent rewards, codes, group bonus, leaderboards | Done | `DailyRewardConfig`, `PromoCodesConfig`, `GroupBonusService`, `LeaderboardService` |
| Fixed-price offers, no paid randomness | Done | AGENTS.md rule; `MonetizationConfig` |
| Private servers, native leaderboard link, maturity questionnaire, thumbnails | Owner steps | Creator Hub |

These are findings, not tasks anyone has agreed to yet. The owner decides which go into `docs/TASKS.md`.
