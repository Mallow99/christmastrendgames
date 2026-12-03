--!strict
-- Which clips (src/shared/Anim/NpcClips.luau) each NPC kind uses. Models carry their set's key in the
-- `AnimSet` attribute (EnemyModels sets the enemy kind; passengers and crew NPCs use "Passenger").
-- Idle and Move are the locomotion loops; the rest are one-shot actions the server triggers through AnimSignal.

export type AnimSet = {
	Idle: string,
	Move: string,
	Attack: string, -- melee swing (players and train cars)
	Lob: string?, -- lobbed attack (Yeti snowball, Ice Witch frost ring)
	Shoot: string?, -- musket shot
	Land: string?, -- arriving from a leap onto a car
	Special: string?, -- boss signature (Snowman slam, King's command, Krampus' chain sweep)
	Summon: string?, -- calling minions
	Roar: string?, -- boss entrance and phase changes
	Wave: string?,
	Cheer: string?,
	Death: string?, -- overrides the shared Death (bodies that aren't upright, like the wolf)
	Flinch: string?, -- overrides the shared Flinch
}

local Default: AnimSet = { Idle = "Idle", Move = "Walk", Attack = "Claw", Land = "Land" }

local Sets: { [string]: AnimSet } = {
	Default = Default,
	LobbyElf = { Idle = "ElfIdle", Move = "Walk", Attack = "Claw", Wave = "Wave", Cheer = "Cheer" },
	LobbyConductor = { Idle = "ConductorIdle", Move = "Walk", Attack = "Claw", Wave = "Wave" },
	Passenger = { Idle = "Idle", Move = "Walk", Attack = "Claw", Wave = "Wave", Cheer = "Cheer" },
	ElfZombie = { Idle = "ZombieIdle", Move = "Shamble", Attack = "Claw", Land = "Land" },
	MimicHorror = { Idle = "ZombieIdle", Move = "Run", Attack = "Claw", Land = "Land" },
	FrostWalker = { Idle = "Idle", Move = "Lumber", Attack = "Claw", Land = "Land" },
	NightBandit = { Idle = "SoldierIdle", Move = "Run", Attack = "Chop", Shoot = "Shoot", Land = "Land" },
	BountyOutlaw = { Idle = "SoldierIdle", Move = "Walk", Attack = "Chop", Shoot = "Shoot", Land = "Land" },
	Nutcracker = { Idle = "SoldierIdle", Move = "March", Attack = "Chop", Shoot = "Shoot", Land = "Land" },
	GingerbreadBrute = { Idle = "BruteIdle", Move = "Lumber", Attack = "Chop", Land = "Land" },
	IcicleImp = { Idle = "Idle", Move = "Scurry", Attack = "Claw", Land = "Land" },
	Yeti = { Idle = "BruteIdle", Move = "Lumber", Attack = "Smash", Lob = "Throw", Land = "Land" },
	ToyDrummer = { Idle = "Drumming", Move = "DrumMarch", Attack = "Claw", Land = "Land" },
	IceWitch = { Idle = "WitchIdle", Move = "Glide", Attack = "Cast", Lob = "Cast", Land = "Land" },
	FrostWolf = {
		Idle = "WolfIdle",
		Move = "WolfRun",
		Attack = "WolfBite",
		Death = "WolfDeath",
		Flinch = "WolfFlinch",
	},
	ShadowElf = { Idle = "Idle", Move = "Scurry", Attack = "Claw", Land = "Land" },
	NutcrackerKing = {
		Idle = "SoldierIdle",
		Move = "March",
		Attack = "Chop",
		Special = "Command",
		Roar = "Roar",
	},
	AbominableSnowman = {
		Idle = "GorillaIdle",
		Move = "KnuckleWalk",
		Attack = "Smash",
		Lob = "Throw",
		Special = "Slam",
		Roar = "Roar",
	},
	Krampus = {
		Idle = "KrampusIdle",
		Move = "Prowl",
		Attack = "Chop",
		Special = "Sweep",
		Summon = "Ring",
		Roar = "Roar",
	},
}

local NpcAnimSets = {}

function NpcAnimSets.Get(key: string?): AnimSet
	return (key and Sets[key]) or Default
end

NpcAnimSets.All = Sets

return table.freeze(NpcAnimSets)
