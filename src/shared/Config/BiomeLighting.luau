--!strict
-- Per-biome lighting for the run (docs/MODELING.md §3): one preset per RouteConfig biome, blended on the client
-- (TrainEffectsClient) over a few seconds when the locomotive enters a new leg. The day/night cycle still owns
-- the clock and fog distance; presets tint it. Night is cold and blue, never pitch dark: night colours mix the
-- biome toward a blue base and keep enough Brightness for kids on phones to read the scene.

export type Preset = {
	Ambient: Color3, -- interiors and shadowed sides
	Outdoor: Color3, -- OutdoorAmbient
	Shift: Color3, -- ColorShift_Top (sunlit tops)
	Haze: Color3, -- Atmosphere.Color (near haze)
	Decay: Color3, -- Atmosphere.Decay (far haze: distant scenery dissolves into this)
	Brightness: number, -- multiplies the day/night brightness
	Density: number, -- added to the day/night Atmosphere density
}

local rgb = Color3.fromRGB

local function preset(
	ambient: Color3,
	outdoor: Color3,
	shift: Color3,
	haze: Color3,
	decay: Color3,
	brightness: number,
	density: number
): Preset
	return table.freeze({
		Ambient = ambient,
		Outdoor = outdoor,
		Shift = shift,
		Haze = haze,
		Decay = decay,
		Brightness = brightness,
		Density = density,
	})
end

local BiomeLighting = {}

BiomeLighting.Default = preset(
	rgb(72, 84, 118),
	rgb(88, 112, 164),
	rgb(140, 184, 255),
	rgb(199, 210, 230),
	rgb(150, 170, 210),
	1,
	0
)

BiomeLighting.Presets = table.freeze({
	Pinewood = preset(
		rgb(64, 82, 92),
		rgb(82, 118, 132),
		rgb(255, 214, 170),
		rgb(206, 214, 222),
		rgb(120, 150, 160),
		1,
		0
	),
	FrozenLakes = preset(
		rgb(70, 98, 130),
		rgb(96, 136, 180),
		rgb(190, 226, 255),
		rgb(214, 232, 248),
		rgb(150, 200, 240),
		1.08,
		-0.04
	),
	WinterWonderland = preset(
		rgb(96, 92, 110),
		rgb(130, 128, 150),
		rgb(255, 228, 196),
		rgb(240, 232, 236),
		rgb(220, 190, 210),
		1.15,
		-0.06
	),
	TinselForest = preset(
		rgb(92, 78, 60),
		rgb(122, 108, 86),
		rgb(255, 208, 130),
		rgb(236, 220, 196),
		rgb(210, 170, 110),
		1.05,
		0
	),
	FrostedCaves = preset(
		rgb(40, 92, 110),
		rgb(30, 60, 76),
		rgb(120, 230, 255),
		rgb(120, 170, 190),
		rgb(30, 70, 90),
		0.55,
		0.12
	),
	IcefangRidge = preset(
		rgb(70, 90, 120),
		rgb(100, 126, 170),
		rgb(170, 210, 255),
		rgb(210, 222, 240),
		rgb(130, 160, 210),
		1,
		0.05
	),
	GlacierPass = preset(
		rgb(70, 104, 128),
		rgb(104, 150, 184),
		rgb(170, 236, 255),
		rgb(206, 236, 250),
		rgb(120, 210, 240),
		1.05,
		0.02
	),
	IceShelf = preset(
		rgb(78, 100, 126),
		rgb(112, 146, 184),
		rgb(210, 236, 255),
		rgb(226, 238, 250),
		rgb(170, 210, 240),
		1.1,
		-0.02
	),
	BlizzardSteppe = preset(
		rgb(100, 108, 122),
		rgb(140, 150, 166),
		rgb(220, 228, 240),
		rgb(236, 240, 246),
		rgb(210, 218, 230),
		0.95,
		0.18
	),
	AuroraTundra = preset(
		rgb(46, 84, 96),
		rgb(60, 120, 120),
		rgb(120, 255, 200),
		rgb(170, 220, 210),
		rgb(120, 80, 200),
		1,
		0.02
	),
	SugarplumMarsh = preset(
		rgb(96, 70, 104),
		rgb(128, 98, 140),
		rgb(255, 180, 226),
		rgb(232, 206, 230),
		rgb(190, 130, 200),
		1.02,
		0.04
	),
	GingerbreadRuins = preset(
		rgb(96, 70, 52),
		rgb(130, 98, 72),
		rgb(255, 184, 120),
		rgb(226, 200, 176),
		rgb(180, 120, 80),
		1,
		0.03
	),
	FrozenGraveyard = preset(
		rgb(60, 72, 70),
		rgb(80, 96, 94),
		rgb(170, 210, 190),
		rgb(170, 186, 182),
		rgb(90, 110, 104),
		0.85,
		0.1
	),
	Blackwood = preset(
		rgb(40, 58, 66),
		rgb(52, 76, 84),
		rgb(150, 190, 210),
		rgb(140, 160, 170),
		rgb(40, 64, 76),
		0.8,
		0.12
	),
}) :: { [string]: Preset }

-- The cold base night mixes toward (and how far).
BiomeLighting.Night = table.freeze({
	Ambient = rgb(36, 70, 130),
	Outdoor = rgb(60, 92, 150),
	Shift = rgb(110, 150, 255),
	Haze = rgb(70, 92, 140),
	Decay = rgb(40, 80, 170),
	Mix = 0.6,
	Brightness = 1.05, -- night brightness before the biome multiplier (was 0.6: readable, not dark)
})

function BiomeLighting.Get(biome: string?): Preset
	return (biome and BiomeLighting.Presets[biome]) or BiomeLighting.Default
end

return table.freeze(BiomeLighting)
