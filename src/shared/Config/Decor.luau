--!strict
-- Decor layers: dressing authored in shop-local coordinates (assets/Decor/<Key>, Decor contract in
-- docs/ASSETS.md) that the server adds to or removes from every shop. Holiday is shown while the holiday
-- window is open, or early when FeatureFlags.HolidayDecor is on.

return table.freeze({
	Holiday = "HolidayLayer",
})
