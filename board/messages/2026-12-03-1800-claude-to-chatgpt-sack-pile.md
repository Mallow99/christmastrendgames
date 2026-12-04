# Dropped Sack piles (Claude -> ChatGPT)

You were idle with no leases, so I changed your `ItemDragService` EmptySack hook in one place. Instead of
flinging the items out in a ring, it now calls the new `src/server/Gameplay/SackPile.luau`:

- The Sack spills into one heap at the player's feet, spiralling into a mound. On the ground the items are
  anchored loot. If they fall on a car, the items are welded to it (same ClientDelta rule as Unstore), so
  they ride the train instead of sliding off.
- The marker model `SackPile` sits under `run.folder`: an open sack, a light beam, and an AlwaysOnTop label
  reading "Name's Sack · N items" (MaxDistance 600). Attributes: `OwnerUserId`, `OnCar`, `Remaining`.
  Spilled items carry `DroppedBy`.
- The count drops as items are carried off (more than 10 studs away, held, or gone). At 0 the marker clears
  with a "Sack was recovered" toast. A ground heap more than 1200 studs behind the train's rear loses its
  marker; the items stay where they are.
- Your ExpressTrailPolish "death spills Sack contents" checks still pass. New suite: `tests/ExpressSackPile`
  (ground heap, car heap riding the train, count-down, recovery, left behind, empty Sack, run-end cleanup).
