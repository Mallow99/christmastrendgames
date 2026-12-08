--!strict
-- What the Safe Stop keepers say (playtest 1: "the shopkeepers just stand there"). Talking to a keeper (F) plays
-- their Lines one per press, then their Service line, which says what they do and where; then it starts over.
-- Plain data, keyed by the service the keeper runs (SafeStopBuilder layout.keepers), so a later dialogue system
-- (choices, quests, per-station lines) can read the same table. Keep each line short enough for a phone toast.

export type Keeper = {
	Name: string,
	Lines: { string },
	Service: string,
}

local KeeperDialogue: { [string]: Keeper } = {
	Store = {
		Name = "Shopkeeper Mabel",
		Lines = {
			"Mind the floor, love, I've only just swept the snow out.",
			"Everything on these tables is the real thing. Don't lick the candy-cane rifle.",
			"Cars are ordered from the catalogue by the door. They come on the next sleigh.",
		},
		Service = "Walk up to anything on the tables or the racks and hold E to buy it.",
	},
	Sell = {
		Name = "Clerk Tinsel",
		Lines = {
			"Found it in a crate? I don't ask, you don't tell.",
			"Gold ingots, lost presents, bounty badges... I've seen it all this season.",
		},
		Service = "Drop your loot on the green mat by my counter and I'll pay you on the spot.",
	},
	Infirmary = {
		Name = "Nurse Ivy",
		Lines = {
			"Frostbite again? Sit down, I'll warm the kettle.",
			"Every crew that falls on the line wakes up here. You're welcome.",
			"Hot cocoa is not a medicine. Mostly.",
		},
		Service = "I'll patch you up to full at my desk, for a small fee.",
	},
	Repair = {
		Name = "Mechanic Bolt",
		Lines = {
			"That sleigh rattles like a sack of jingle bells. Did you hit a yeti?",
			"Planks, nails and a bit of Christmas spirit. Holds most things together.",
		},
		Service = "Hold E at my bench and I'll put every car back to full. Planks are on the stack.",
	},
	Coal = {
		Name = "Collier Soot",
		Lines = {
			"Black as a naughty list, and twice as warm.",
			"Your stove's hungry. Stoves are always hungry.",
		},
		Service = "Buy a sack off the heap and carry it to the Magic Stove.",
	},
	Armory = {
		Name = "Gunsmith Flint",
		Lines = {
			"Krampus's lot are thick this winter. Best be thicker.",
			"Lightning rods, barbed wire, a good coat. Storms don't care how brave you are.",
		},
		Service = "Gear's on my counter; buy it there. Bring outlaw badges to the Sheriff's board.",
	},
}

return table.freeze(KeeperDialogue)
