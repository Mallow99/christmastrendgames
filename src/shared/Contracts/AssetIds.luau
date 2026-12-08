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
	-- Item models made with Roblox Studio's AI mesh generator (playtest 1: "no textures, the hot cocoa is just a
	-- blob"), Dec 8. ItemFactory shows each with a SpecialMesh on the item's physics part, scaled to fit its size
	-- and seated on its bottom; an item without an entry keeps its Part-built look. `size` is the mesh's native
	-- MeshSize. Several entries for one item are variants picked at random.
	ItemMeshes = table.freeze({
		HotCocoa = {
			{ mesh = 125804560216215, texture = 80449826310795, size = Vector3.new(1, 0.757, 0.763) },
		},
		Coal = { { mesh = 85079046097470, texture = 117949546723249, size = Vector3.new(1.22, 1.6, 1.216) } },
		Firewood = {
			{ mesh = 95916636801806, texture = 133999197626976, size = Vector3.new(1.904, 1.164, 1.4) },
		},
		Present = {
			{ mesh = 124209903325723, texture = 107754635095219, size = Vector3.new(1.651, 2, 1.647) },
			{ mesh = 112472944803773, texture = 127309032422457, size = Vector3.new(1.555, 2, 1.555) },
		},
		GoldenGift = {
			{ mesh = 126634747607298, texture = 85629575047730, size = Vector3.new(1.563, 2, 1.561) },
		},
		GiftCrate = {
			{ mesh = 93622800325626, texture = 124607382916380, size = Vector3.new(2.4, 2.064, 2.279) },
		},
		StarShard = {
			{ mesh = 121929806187308, texture = 103758768721774, size = Vector3.new(1.4, 1.35, 0.526) },
		},
		AmmoBox = {
			{ mesh = 120434348307250, texture = 107688138264512, size = Vector3.new(1.676, 1.095, 1.4) },
		},
		Bandage = {
			{ mesh = 115652270263818, texture = 83079092361810, size = Vector3.new(1, 0.662, 0.999) },
		},
		MailSack = {
			{ mesh = 92440962382533, texture = 110681806912232, size = Vector3.new(1.161, 1.6, 1.113) },
		},
		CoalCrate = {
			{ mesh = 133867461058494, texture = 82814800898830, size = Vector3.new(2.393, 2.2, 2.062) },
		},
		Medkit = {
			{ mesh = 76162116198283, texture = 103559923560628, size = Vector3.new(1.004, 1.2, 0.759) },
		},
		KnitHelmet = {
			{ mesh = 87779136291614, texture = 75178481758324, size = Vector3.new(1.026, 1, 1.037) },
		},
		PaddedCoat = {
			{ mesh = 101956564306993, texture = 71636766019542, size = Vector3.new(0.915, 1, 0.572) },
		},
	}) :: { [string]: { { mesh: number, texture: number, size: Vector3 } } },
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
