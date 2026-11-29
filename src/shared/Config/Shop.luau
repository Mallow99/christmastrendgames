--!strict
-- The walkable shop (docs/BIBLE.md): shelf slots, wrapping rolls and the opening layout. Placeholder numbers,
-- tuned once the owner has walked it in Studio.

return table.freeze({
	ShelfSlots = 6, -- shelf units on the sales floor (Storefront.Shelves.Shelf1..6)
	-- Each shelf holds one gift line; the store opens with these on the first shelves.
	OpeningShelves = table.freeze({ "BoxedToy", "CookieTin" }),
	-- A paper roll or ribbon spool grabbed from the wrapping wall covers this many wraps, taken from the
	-- backroom's PaperRoll / RibbonSpool stock when grabbed. A player can carry several.
	UsesPerRoll = 8,
	-- Which supply line each tool kind draws from.
	RollSupply = table.freeze({ Paper = "PaperRoll", Ribbon = "RibbonSpool" }),
	-- The colours on the wrapping wall (keys of Config/Materials).
	Papers = table.freeze({ "Cranberry", "CreamSnow", "PinePlaid" }),
	Ribbons = table.freeze({ "GoldStar", "RedBow", "WhiteLoop" }),
	-- The Roblox side (src/server/Loops/Shop/World.luau and ShopController). Distances are in studs.
	World = table.freeze({
		StreetKey = "HollyLane", -- assets/Street/<key>
		StorefrontKey = "Storefront", -- assets/Shop/<key>
		CrateKey = "Crate", -- assets/Props/<key>
		RollKeys = table.freeze({ Paper = "PaperRoll", Ribbon = "RibbonSpool" }), -- assets/Props/<key>
		PromptDistance = 8, -- how close a walk-up prompt shows
		RespawnSeconds = 3, -- after a fall or reset, back outside the shop
		-- Plots beyond the street's (more players than Plots/Plot<n>) go in rows behind it, this far apart.
		OverflowRowSpacing = 60,
		-- A gift on a shelf fills this share of its cell in the shelf's Display grid.
		ShelfItemFill = 0.85,
		-- Backroom crates stand in a row inside the CratePile marker, this far apart.
		CrateSpacing = 3,
		-- Where a carried crate sits, relative to the character's root (forward is -Z).
		CarryOffset = table.freeze({ 0, -0.4, -1.8 }),
		NoticeSeconds = 2.5, -- how long a notice toast stays up
	}),
})
