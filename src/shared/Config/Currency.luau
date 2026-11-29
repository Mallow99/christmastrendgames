--!strict
-- What the money is called on screen (owner, Nov 29: "Bucks", not "Coins"). Display only: saved data, player
-- attributes, analytics and code keep the internal name `Coins`, so no save ever needs migrating. Screens
-- read these strings instead of writing the word themselves.

return table.freeze({
	Name = "Bucks", -- "+20 Bucks", "1,200 Bucks"
	Singular = "Buck", -- "1 Buck"
})
