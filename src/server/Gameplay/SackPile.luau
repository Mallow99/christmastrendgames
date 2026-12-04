--!strict
-- A dropped Sack (Dead Rails' death drop): when a player is eliminated or leaves, everything in their Sack spills
-- into one tidy heap where they fell, marked so the crew (or the player, once they rejoin) can find it again.
--   * On the ground the heap is anchored loot; on a train car it is welded to the car, so it rides along instead
--     of sliding off a moving train.
--   * A slumped, open sack with a light beam and a far-visible label ("Name's Sack · N items") marks the heap.
--     The count drops as items are carried off; once nothing is left the marker goes, with a toast.
--   * A ground heap the train has left far behind loses its marker (the items stay where they lie).
-- ItemDragService's EmptySack hook calls SackPile.Drop with a spawner for each stored entry.

local RunService = game:GetService("RunService")

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette

local SackPile = {}

SackPile.PILE_RADIUS = 10 -- an item further than this from the heap counts as carried off
SackPile.LEFT_BEHIND = 1200 -- a ground heap this far behind the train's rear loses its marker
SackPile.WATCH_INTERVAL = 0.5

local BURLAP = Color3.fromRGB(150, 112, 72)
local BEAM = Color3.fromRGB(255, 214, 120)

type Pile = {
	run: RunUtil.Run,
	owner: string,
	marker: Model,
	anchor: BasePart,
	label: TextLabel?,
	items: { BasePart },
	onCar: boolean,
	connection: RBXScriptConnection?,
	clock: number,
}

local function remaining(pile: Pile): number
	local count = 0
	local center = pile.anchor.Position
	for _, item in pile.items do
		if
			item.Parent == pile.run.itemsFolder
			and item:GetAttribute("HeldBy") == 0
			and (item.Position - center).Magnitude <= SackPile.PILE_RADIUS
		then
			count += 1
		end
	end
	return count
end

local function close(pile: Pile, recovered: boolean)
	local connection = pile.connection
	if connection then
		connection:Disconnect()
		pile.connection = nil
	end
	if pile.marker.Parent then
		pile.marker:Destroy()
	end
	if recovered and not pile.run.ended then
		RunUtil.Toast(pile.run, `{pile.owner}'s Sack was recovered.`, "Good")
	end
end

local function labelText(owner: string, count: number): string
	return `{owner}'s Sack · {count} item{if count == 1 then "" else "s"}`
end

-- The marker: an open, slumped sack, a soft light beam and a label you can read from far down the line.
local function buildMarker(
	run: RunUtil.Run,
	at: CFrame,
	owner: string,
	count: number,
	car: Model?
): (Model, BasePart, TextLabel?)
	local marker = BuildUtil.Model("SackPile")
	marker:SetAttribute("Owner", owner)
	local parts: { BasePart } = {}
	local function add(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		options: { [string]: any }?
	)
		local opts: { [string]: any } = { CanCollide = false, CanQuery = false }
		if options then
			for key, value in options do
				opts[key] = value
			end
		end
		local part = BuildUtil.Static(marker, name, size, at * offset, color, material, opts)
		table.insert(parts, part)
		return part
	end
	local anchor = add(
		"PileAnchor",
		Vector3.new(1, 1, 1),
		CFrame.new(0, 0.5, 0),
		Palette.White,
		Enum.Material.SmoothPlastic,
		{ Transparency = 1 }
	)
	add(
		"EmptySack",
		Vector3.new(2.4, 1.1, 2),
		CFrame.new(-1.8, 0.55, 1.4) * CFrame.Angles(0, 0, math.rad(12)),
		BURLAP,
		Enum.Material.Fabric
	)
	add(
		"SackMouth",
		Vector3.new(1.4, 0.3, 1.2),
		CFrame.new(-0.7, 0.75, 1.4) * CFrame.Angles(0, 0, math.rad(80)),
		Color3.fromRGB(110, 80, 50),
		Enum.Material.Fabric
	)
	add(
		"SackTie",
		Vector3.new(0.3, 0.3, 1.3),
		CFrame.new(-0.95, 0.95, 1.4),
		Palette.Red,
		Enum.Material.SmoothPlastic
	)
	local beam = add(
		"PileBeam",
		Vector3.new(0.8, 28, 0.8),
		CFrame.new(0, 14, 0),
		BEAM,
		Enum.Material.Neon,
		{ Transparency = 0.55, CastShadow = false }
	)
	BuildUtil.PointLight(beam, BEAM, 1.2, 18)
	local gui = BuildUtil.Billboard(anchor, labelText(owner, count), 6, BEAM, 600)
	gui.AlwaysOnTop = true
	local label = gui:FindFirstChildOfClass("TextLabel")
	if car and car.PrimaryPart then
		-- Ride with the car: unanchor and weld every marker part to the car body.
		for _, part in parts do
			part.Anchored = false
			part.Massless = true
			BuildUtil.Weld(car.PrimaryPart :: BasePart, part, "PileWeld")
		end
	end
	marker.PrimaryPart = anchor
	marker.Parent = run.folder
	return marker, anchor, label
end

-- Spills `entries` (Sack contents, in packing order) into a heap at the player's feet, or at the train's first
-- spawn point when they have no character. `spawn` makes the real item for one entry at a CFrame. Returns the
-- marker model, or nil when there was nothing to drop.
function SackPile.Drop(
	run: RunUtil.Run,
	player: Player,
	entries: { any },
	spawn: (entry: any, cf: CFrame) -> BasePart?
): Model?
	if run.ended or #entries == 0 then
		return nil
	end
	local root = RunUtil.GetRoot(player)
	local base: CFrame
	if root then
		-- Feet level, facing the same way the player did.
		local look = root.CFrame.LookVector
		local feet = root.Position - Vector3.new(0, 3, 0)
		base = CFrame.lookAt(feet, feet + Vector3.new(look.X, 0, look.Z + 1e-3))
	else
		base = run.train:GetSpawnCFrames()[1] * CFrame.new(0, -3, 0)
	end
	local car = run.train and run.train:GetCarAtPosition(base.Position + Vector3.new(0, 1.5, 0), 1.5)
	local carryOnCar = car ~= nil and car.PrimaryPart ~= nil

	-- Heap: a golden-angle spiral, tightening upward, so items rest in a mound rather than a ring.
	local items: { BasePart } = {}
	local layerY = 0
	for index, entry in entries do
		local layer = math.floor((index - 1) / 6)
		local angle = index * 2.39996
		local radius = if layer == 0 then 1.1 + 0.35 * index else 0.9
		local def = ExpressConfig.Items[entry.itemId]
		local height = if def then def.Size.Y else 1
		layerY = layer * 1.1
		local cf = base
			* CFrame.new(math.cos(angle) * radius, layerY + height / 2 + 0.05, math.sin(angle) * radius)
		local item = spawn(entry, cf * CFrame.Angles(0, angle, 0))
		if item then
			item:SetAttribute("DroppedBy", player.UserId)
			if carryOnCar then
				-- Same rule as unpacking onto a car: weld in ClientDelta mode, otherwise the car's conveyor
				-- carries loose items.
				item.Anchored = false
				if ExpressConfig.Train.CarryMode == "ClientDelta" then
					BuildUtil.Weld((car :: Model).PrimaryPart :: BasePart, item, "ItemWeld")
					item:SetAttribute("Welded", true)
				end
			end
			table.insert(items, item)
		end
	end
	if #items == 0 then
		return nil
	end

	local owner = player.DisplayName
	local marker, anchor, label = buildMarker(run, base, owner, #items, if carryOnCar then car else nil)
	marker:SetAttribute("OwnerUserId", player.UserId)
	marker:SetAttribute("OnCar", carryOnCar)
	marker:SetAttribute("Remaining", #items)
	RunUtil.Toast(
		run,
		`{owner}'s Sack spilled {#items} item{if #items == 1 then "" else "s"}. Follow the light to recover it.`,
		"Warning"
	)

	local pile: Pile = {
		run = run,
		owner = owner,
		marker = marker,
		anchor = anchor,
		label = label,
		items = items,
		onCar = carryOnCar,
		connection = nil,
		clock = 0,
	}
	pile.connection = RunService.Heartbeat:Connect(function(dt: number)
		pile.clock += dt
		if pile.clock < SackPile.WATCH_INTERVAL then
			return
		end
		pile.clock = 0
		if run.ended or not marker.Parent then
			close(pile, false)
			return
		end
		local left = remaining(pile)
		marker:SetAttribute("Remaining", left)
		if label then
			label.Text = labelText(owner, left)
		end
		if left == 0 then
			close(pile, true)
		elseif
			not pile.onCar
			and run.train
			and run.train:RearZ() - SackPile.LEFT_BEHIND > anchor.Position.Z
		then
			close(pile, false)
		end
	end)
	return marker
end

return SackPile
