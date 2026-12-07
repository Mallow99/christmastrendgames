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
	-- by car type. Each id is the Model asset the uploader returns; 0 = not uploaded yet, keep the Part body.
	-- Server/Gameplay/MeshLoader swaps them in; every model carries a tiny "Pivot" part at its design origin.
	Meshes = table.freeze({
		Locomotive = 135904323013716, -- tools/blender/locomotive.py, uploaded Dec 3
		SantaSleigh = 109736986526301, -- tools/blender/sleigh.py (sleigh + reindeer team), uploaded Dec 3
		Sleigh_PassengerCar = 80623112649910, -- tools/blender/sled_cars.py, covered sled carriage, Dec 3
		Sleigh_Caboose = 118046507619357, -- tools/blender/sled_cars.py, Dec 3
	}) :: { [string]: number },
	-- Original synthesized SFX (tools/audio/synth_sfx.py -> assets/Sounds/*.wav), uploaded Dec 3 by the owner's
	-- account. New audio can sit in Roblox moderation for a while; the client should skip ids that fail to load.
	Sounds = table.freeze({
		StationBell = 77388261801928,
		BrakeSqueal = 107243393749310,
		SnowCrunch = 99110522461001,
		SteamChuff = 93946976630019,
		SleighBells = 121783738000951, -- sleigh-mode replacement for the chuff (Vehicle.Kind = "Sleigh")
		ThunderCrack = 93297354434915,
		SiegeAlarm = 86882754895149,
	}) :: { [string]: number },
})
