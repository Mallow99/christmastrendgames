--!strict
-- A rideable reindeer (Dead Rails' horse) for ChatGPT's mount system (ExpressConfig.Trail.MountModel).
--
-- Contract: ReindeerModel.Build(feet, options?) -> Model
--   * PrimaryPart `Root`: an invisible, unanchored, colliding 2.2 x 2.2 x 4.6 box at hip height (2.8 above `feet`).
--     Every visible piece is massless, non-colliding, non-touching and welded to it, so moving Root moves it all.
--   * Local forward is -Z (the head end). `feet` is the ground point under the middle of the body.
--   * Attachment `Saddle` on Root: where the rider sits (on top of the saddle), facing forward.
--   * Attribute `Reindeer = true`; `options.rudolph` gives it the glowing red nose.
-- Built from Parts like every other placeholder body, so it can be swapped for a mesh later.

local BuildUtil = require(script.Parent.BuildUtil)

local Palette = BuildUtil.Palette
local Child = BuildUtil.Child

local ReindeerModel = {}

local FUR = Color3.fromRGB(118, 78, 46)
local BELLY = Color3.fromRGB(222, 198, 160)
local ANTLER = Color3.fromRGB(200, 172, 120)
local HOOF = Color3.fromRGB(30, 22, 18)
local HIP_HEIGHT = 2.8

function ReindeerModel.Build(feet: CFrame, options: { rudolph: boolean? }?): Model
	local opts: { rudolph: boolean? } = options or {}
	local model = BuildUtil.Model("Reindeer")
	model:SetAttribute("Reindeer", true)
	local root = BuildUtil.Part({
		Name = "Root",
		Size = Vector3.new(2.2, 2.2, 4.6),
		CFrame = feet * CFrame.new(0, HIP_HEIGHT, 0),
		Transparency = 1,
		Anchored = false,
		CanCollide = true,
		Parent = model,
	})
	model.PrimaryPart = root
	local function add(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	)
		return Child(root, model, name, size, offset, color, material or Enum.Material.SmoothPlastic, {
			CanCollide = false,
			CanQuery = false,
			Shape = shape,
		})
	end

	-- Body and belly.
	add("Body", Vector3.new(1.8, 1.8, 3.8), CFrame.new(0, 0.2, 0), FUR, Enum.Material.Fabric)
	add("Belly", Vector3.new(1.6, 0.8, 3.2), CFrame.new(0, -0.45, 0), BELLY, Enum.Material.Fabric)
	add("Tail", Vector3.new(0.45, 0.45, 0.45), CFrame.new(0, 0.7, 2.0), BELLY, Enum.Material.Fabric)
	-- Legs and hooves (to the ground).
	for _, x in { -0.55, 0.55 } do
		for _, z in { -1.4, 1.4 } do
			add("Leg", Vector3.new(0.45, 2.2, 0.45), CFrame.new(x, -1.7, z), FUR, Enum.Material.Fabric)
			add("Hoof", Vector3.new(0.55, 0.35, 0.6), CFrame.new(x, -HIP_HEIGHT + 0.18, z - 0.05), HOOF)
		end
	end
	-- Neck, head, snout, nose, eyes, ears.
	add(
		"Neck",
		Vector3.new(0.8, 1.7, 0.8),
		CFrame.new(0, 1.2, -1.9) * CFrame.Angles(math.rad(-30), 0, 0),
		FUR,
		Enum.Material.Fabric
	)
	add("Head", Vector3.new(0.95, 0.95, 1.3), CFrame.new(0, 2.05, -2.55), FUR, Enum.Material.Fabric)
	add("Snout", Vector3.new(0.7, 0.6, 0.7), CFrame.new(0, 1.85, -3.25), BELLY, Enum.Material.Fabric)
	local nose = add(
		"Nose",
		Vector3.one * (if opts.rudolph then 0.42 else 0.28),
		CFrame.new(0, 1.92, -3.62),
		if opts.rudolph then Color3.fromRGB(255, 40, 30) else Palette.Black,
		if opts.rudolph then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	if opts.rudolph then
		BuildUtil.PointLight(nose, Color3.fromRGB(255, 60, 40), 2, 14)
	end
	for _, side in { -1, 1 } do
		add("Eye", Vector3.new(0.14, 0.14, 0.06), CFrame.new(side * 0.3, 2.2, -3.2), Palette.Black)
		add(
			"Ear",
			Vector3.new(0.45, 0.2, 0.25),
			CFrame.new(side * 0.6, 2.45, -2.4),
			FUR,
			Enum.Material.Fabric
		)
		-- Antlers: a beam leaning out and back, with two tines.
		local beam = CFrame.new(side * 0.55, 3.1, -2.3) * CFrame.Angles(math.rad(15), 0, side * math.rad(-25))
		add("Antler", Vector3.new(0.18, 1.6, 0.18), beam, ANTLER)
		for _, t in { -0.2, 0.45 } do
			add(
				"AntlerTine",
				Vector3.new(0.14, 0.6, 0.14),
				beam * CFrame.new(0, t, -0.2) * CFrame.Angles(math.rad(-45), 0, 0),
				ANTLER
			)
		end
	end
	-- Tack: red saddle with gold edging, a collar with bells.
	add("SaddlePad", Vector3.new(1.95, 0.25, 1.5), CFrame.new(0, 1.2, 0.2), Palette.Red, Enum.Material.Fabric)
	add(
		"SaddleEdge",
		Vector3.new(2.0, 0.1, 1.55),
		CFrame.new(0, 1.05, 0.2),
		Palette.Gold,
		Enum.Material.Metal
	)
	add("Collar", Vector3.new(1.0, 0.3, 0.95), CFrame.new(0, 0.95, -1.75), Palette.Red, Enum.Material.Fabric)
	for _, x in { -0.3, 0, 0.3 } do
		add(
			"Bell",
			Vector3.one * 0.22,
			CFrame.new(x, 0.75, -2.15),
			Palette.Gold,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
	end

	local saddle = Instance.new("Attachment")
	saddle.Name = "Saddle"
	saddle.CFrame = CFrame.new(0, 1.35, 0.2)
	saddle.Parent = root
	return model
end

return ReindeerModel
