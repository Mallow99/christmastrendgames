# Gift Wrap Rush

> **North Pole Express** (the active game) starts at [docs/README.md](docs/README.md): open work and how to verify
> are in [docs/plans/NEXT-STEPS.md](docs/plans/NEXT-STEPS.md), the approved lobby rebuild in
> [docs/plans/LOBBY-OVERHAUL.md](docs/plans/LOBBY-OVERHAUL.md). The text below describes the earlier gift-shop game.

A phone-first Roblox wrapping game set in a Christmas shop. The server owns the ticket, checks the paper and ribbon, and pays Coins once per successful wrap. The final spec and ordered backlog are in [DESIGN.md](docs/DESIGN.md) and [TASKS.md](docs/TASKS.md). Agents start with [AGENTS.md](AGENTS.md).

## Build and check

From a fresh checkout on a cloud development machine, Linux or macOS, run the following in Bash.

```bash
bash scripts/setup-agent-env.sh
bash scripts/check.sh
```

Setup restores the pinned tools, Wally packages and reference libraries. The check command runs Selene, StyLua, strict Luau analysis with Roblox definitions, Rojo, and each top-level Lune test in `tests/`. The place is `build/game.rbxl`. Run an individual test or a build from a shell with the tools on its path.

```bash
source scripts/agent-env.sh
lune run tests/Config
rojo build -o build/game.rbxl
```

## Open in Studio

Open the built `game.rbxl` in Studio and press Play. To sync source edits, run the following in the checkout, then connect the Studio Rojo plugin to `localhost:34873`.

```bash
source scripts/agent-env.sh
rojo serve default.project.json --address 127.0.0.1
```

The server and client Bootstrap scripts set their `Ready` attributes when their services finish starting. Use Studio device emulation for the phone layout. Use an isolated test experience with Studio API access for a persistence test that spans Play sessions. An unpublished local place can exercise the interactions in memory.

## Add a loop

Create a server module under `src/server/Loops/` with a stable save key, its per-player state and its allowed requests. Select the module in `src/server/Loops/Active.luau`. Put the client presentation in its controller. The lifecycle loads the selected loop after the data service, and the loop publishes each player's view privately. The example, payout hook and client subscription are described in [LOOPS.md](docs/LOOPS.md).

## Add an offer

Add a row to `src/shared/Config/Offers.luau` with a stable key, name, kind, placeholder ID, planning price and description. A consumable also specifies its charge key and amount. For an earned effect, read the cached pass ownership or consume the charge in the server's validated payout transaction. Gameplay amounts and timing belong in `src/shared/Config/Tuning.luau`.

The store looks up each player's platform price. The owner supplies the Creator Hub ID, tests the grant on a real device, and decides when to enable purchases. Keep an untested offer's ID at zero in the release config. The flags are in `src/shared/Config/FeatureFlags.luau`.
