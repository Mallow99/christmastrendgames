--!strict
-- What the route's other NPCs say (playtest 1: "give npcs dialogue", "less AI in the generic sense"). Plain data so a
-- later dialogue system can read it. Keep lines short enough for a phone toast. Keepers live in KeeperDialogue.

export type HandLines = { Talk: { string } }
export type PassengerLines = { Board: { string }, Deliver: { string } }

local NpcDialogue = {}

-- Hired hands, by display name: what they say when you talk to them at a camp or a board (F).
NpcDialogue.Hands = {
	["Stoker Sam"] = {
		Talk = {
			"Give me a shovel and a hungry stove and I'm a happy man.",
			"I can smell good coal from a kilometre off. That's not a joke, it's a medical condition.",
			"Hire me and your stove never goes cold on my watch.",
		},
	},
	["Sharpshooter Holly"] = {
		Talk = {
			"Elves at two hundred paces. Krampus at three.",
			"I don't miss. I just sometimes choose a different target.",
			"Put me on the roof and nothing reaches your presents.",
		},
	},
	["Nurse Noelle"] = {
		Talk = {
			"I've stitched up worse than you, and on a moving sleigh.",
			"Keep me aboard and I'll keep you upright.",
		},
	},
	["Tinker Tobias"] = {
		Talk = {
			"Bent rail? Busted shutter? I've got a spring for that.",
			"I built a clockwork reindeer once. It only went backwards.",
			"Take me along and your cars mend themselves between stops. Mostly.",
		},
	},
	["Scout Wren"] = {
		Talk = {
			"I've walked this line in a blizzard. Twice. Once on purpose.",
			"I'll tell you what's ahead before it tells you.",
		},
	},
	["Quartermaster Bertie"] = {
		Talk = {
			"Inventory is a battle, and I have never lost one.",
			"Every bullet counted, every sack labelled. Hire me and you'll never run dry.",
		},
	},
	["Engineer Ida"] = {
		Talk = {
			"That sleigh's running rich. I can hear it from here.",
			"Let me at the boiler and she'll run on half the coal.",
		},
	},
	["Blitzen the Reindeer"] = {
		Talk = {
			"*snorts and paws the snow*",
			"*nudges your pocket for a carrot*",
		},
	},
} :: { [string]: HandLines }

-- Passengers, by archetype id (PassengerRescueService.Archetypes): a line when they board and when they're dropped off.
NpcDialogue.Passengers = {
	LostKid = {
		Board = {
			"Are you Santa? You're very skinny for Santa.",
			"I wasn't lost. I was exploring. Can I sit by the window?",
			"Is this the sleigh? It smells like coal and reindeer!",
			"My mum is going to be SO mad. Go faster!",
		},
		Deliver = {
			"Thank you, sleigh people! I'm telling everyone!",
			"That was the best day of my whole life.",
			"Can I come again tomorrow?",
		},
	},
	InjuredElfEngineer = {
		Board = {
			"Careful with the leg... and the toolbox.",
			"Krampus's lot jumped my workshop. Get me out of here.",
		},
		Deliver = { "I owe you a gearbox. Several, probably.", "Back to the workshop. Thanks for the lift." },
	},
	RichCaroler = {
		Board = {
			"Fa-la-la... I'll pay double if you don't hit any bumps.",
			"Do you take tips? I only have gold coins.",
		},
		Deliver = { "Splendid service. Keep the change.", "I shall sing about you. Loudly." },
	},
	HotCocoaVendor = {
		Board = { "Mind the urn, it's still hot!", "Free cocoa for the crew if you get me to the station." },
		Deliver = { "Cocoa's on me next time.", "Warm hands, warm hearts. Thanks, crew!" },
	},
	LanternGrandma = {
		Board = {
			"Oh, what lovely young people. Is it far?",
			"I'll keep the lantern lit, dears. You keep it moving.",
		},
		Deliver = { "Bless you all. Wrap up warm.", "My grandson will never believe I rode Santa's sleigh." },
	},
} :: { [string]: PassengerLines }

-- Context lines the Safe Stop keepers can open with (SafeZoneService.Talk), by condition.
NpcDialogue.KeeperContext = {
	Night = {
		"Out in this dark? Stay under a roof when the storm crackles.",
		"Nights are worse every time. Lock your shutters.",
	},
	LowFuel = {
		"Your stove's nearly out. Coal heap's round the back.",
		"Running on fumes? Buy a sack before you leave.",
	},
	Hurt = {
		"You look awful. Nurse Ivy's in the infirmary, go on.",
		"You're bleeding on my floor. The nurse is next door.",
	},
} :: { [string]: { string } }

return table.freeze(NpcDialogue)
