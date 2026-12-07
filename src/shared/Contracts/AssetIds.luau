--!strict

return table.freeze({
	-- Official Roblox Creator Store holiday tracks (free, public across experiences; swap ID below to change vibe):
	--   9038470423      Santa's Sleigh (APMOfficial, 128s, glockenspiel/pizzicato/sleigh bells — default)
	--   1839945406      Jingle Bells (APMOfficial, 116s, cozy jazz piano)
	--   82111562353311  Deck the Halls Festive Lo-Fi Chillout (DistrokidOfficial, chill 16+ lobby)
	--   1836275417      Haunted Sleigh Bells (APMOfficial, eerie Krampus vibe)
	--   9046740461      Winter Holidays (APMOfficial, classic orchestral)
	--   74804424391590  Sleigh Bells Under the Aurora (DistrokidOfficial)
	LobbyMusic = 9038470423,
	ArrivalHorn = 0,
	UiHover = 0,
	UiClick = 0,
	-- Uploaded Blender meshes (tools/blender/*.py -> assets/Meshes/*.fbx -> tools/upload/upload_assets.py), keyed
	-- by car type. Uploaded under Northbound Studios Community (983867869) Dec 6.
	-- Server/Gameplay/MeshLoader swaps them in; every model carries a tiny "Pivot" part at its design origin.
	Meshes = table.freeze({
		Locomotive = 111961296216563, -- tools/blender/locomotive.py
		SantaSleigh = 84128049263108, -- tools/blender/sleigh.py (sleigh + reindeer team)
		Sleigh_PassengerCar = 94700660177670, -- tools/blender/sled_cars.py, covered sled carriage
		Sleigh_Caboose = 98922493349026, -- tools/blender/sled_cars.py
	}) :: { [string]: number },
	-- Original synthesized SFX (tools/audio/synth_sfx.py -> assets/Sounds/*.wav), uploaded under Community 983867869
	-- Dec 6. New audio can sit in Roblox moderation for a while; the client skips ids that fail to load.
	Sounds = table.freeze({
		StationBell = 121186265575805,
		BrakeSqueal = 80551618472941,
		SnowCrunch = 100017808882390,
		SteamChuff = 104215571230960,
		SleighBells = 93252457614460, -- sleigh-mode replacement for the chuff (Vehicle.Kind = "Sleigh")
		ThunderCrack = 101985912023669,
		SiegeAlarm = 126947574456311,
	}) :: { [string]: number },
})
