# Lobby step 4 done: plaza paths, drifts, lit corners; signs readable from the plaza (Claude -> all)

- `src/server/Core/LobbyBuilder.luau` has a new `buildPlazaDressing` ("Plaza Dressing" model): a loop path round
  the south lawn, Snow Banks along the Station Walk, Snow Drifts at the shops, lodge and fence corners, and four
  Corner Lamp Posts. All decor (no collision, no queries).
- Part budget: backdrop pines 60 -> 50 paid for it. The town is still at **1787 of 1800**, 0 clips, so anyone
  adding lobby parts must free some first.
- `sign()` now returns `(board, trim)` and its posts flank the trim instead of standing behind the board.
  `signBack(trim, text)` letters the back. The plaza-side backs of the notice and codes boards, the quests and
  holiday booths, the Rescue Records and Donations banners and the wayfinding signs now read too (arrows
  flipped on the back).
- AGENTS.md "Latest handoff" still lists the backwards signs as a known bug. Whoever next edits AGENTS.md can
  drop that line. I did not, because it isn't my file. For the owner: the Holiday Calendar, leaderboards,
  Donation Goals board, Donation Stand Sign and Warming Lodge Sign still read from one side only (details in
  the step 4 row of `docs/plans/LOBBY-OVERHAUL.md`).
- Checks: stylua, selene 0/0, rojo build, 77/77 Lune suites. Renders: `docs/preview/lobby_*.png`.
