--!strict
-- Dead Rails-style physical Outfitter shop shelves & counter buy mats at Safe Zone stations.
-- Each station spawns a wooden shelf with 5 physical supply items bearing floating `$JB` price tags and
-- BuyPrompts that take Jingle Bucks cleanly and spawn the physical item onto the counter mat.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette

type Fields = {
	run: RunUtil.Run,
	folder: Folder,
	builtStations: { [number]: Model },
	adHocCounter: number,
}

local ShopShelfService = {}
ShopShelfService.__index = ShopShelfService

export type ShopShelfService = typeof(setmetatable({} :: Fields, ShopShelfService))

local ITEM_COLORS: { [string]: Color3 } = {
	Coal = Palette.Coal,
	Bandage = Palette.Snow,
	HotCocoa = Palette.Crimson,
	RepairPlanks = Palette.Wood,
	BarbedWire = Palette.Steel,
	LightningRod = Palette.Gold,
	AmmoBox = Palette.Gold,
	KnitHelmet = Palette.Crimson,
	PaddedCoat = Palette.Pine,
	FrostChestplate = Palette.Ice,
}

local function armorForStation(stationIndex: number): (string, number)
	if stationIndex == 1 then
		return "KnitHelmet", ExpressConfig.Outfitter.KnitHelmet
	elseif stationIndex == 2 then
		return "PaddedCoat", ExpressConfig.Outfitter.PaddedCoat
	else
		return "FrostChestplate", ExpressConfig.Outfitter.FrostChestplate
	end
end

local function stockForStation(stationIndex: number): { { id: string, price: number } }
	local armorId, armorPrice = armorForStation(stationIndex)
	return {
		{ id = "Bandage", price = ExpressConfig.Outfitter.Bandage },
		{ id = "HotCocoa", price = ExpressConfig.Outfitter.HotCocoa },
		{ id = "AmmoBox", price = 45 },
		{ id = "BarbedWire", price = ExpressConfig.StormDefenses.BarbedWireCost },
		{ id = "LightningRod", price = ExpressConfig.StormDefenses.LightningRodCost },
		{ id = armorId, price = armorPrice },
	}
end

function ShopShelfService.new(run: RunUtil.Run): ShopShelfService
	local folder = Instance.new("Folder")
	folder.Name = "ShopShelves"
	folder.Parent = run.folder
	return setmetatable(
		{
			run = run,
			folder = folder,
			builtStations = {},
			adHocCounter = 0,
		} :: Fields,
		ShopShelfService
	)
end

function ShopShelfService.Purchase(
	self: ShopShelfService,
	player: Player,
	itemId: string,
	basePrice: number,
	spawnPos: Vector3
): boolean
	local run = self.run
	if run.ended or not RunUtil.IsUp(run, player) then
		return false
	end
	local def = ExpressConfig.Items[itemId]
	if not def then
		return false
	end
	local price = math.max(1, math.round(basePrice * RunUtil.Modifier(run, "ShopPrice")))
	if not RunUtil.SpendBucks(run, price) then
		RunUtil.ToastTo(player, `Need ${price} JB (have ${run.jingleBucks} JB).`, "Warning")
		return false
	end
	local drop = ItemFactory.Spawn(run, itemId, CFrame.new(spawnPos))
	if drop then
		drop.Anchored = false
		drop.AssemblyLinearVelocity = Vector3.new(0, 6, 0)
	end
	RunUtil.Fx(run, { kind = "Sold", position = spawnPos, amount = -price })
	RunUtil.Fx(run, { kind = "Weld", position = spawnPos })
	RunUtil.Toast(run, `{player.DisplayName} bought {def.DisplayName} for ${price} JB!`, "Good")
	return true
end

function ShopShelfService.TurnInBadges(
	self: ShopShelfService,
	player: Player,
	boardPos: Vector3,
	wantedName: string
): number
	local run = self.run
	if run.ended or not RunUtil.IsUp(run, player) then
		return 0
	end
	local def = ExpressConfig.Items.OutlawBadge
	local baseSell = if def then def.Sell else 140
	local unitBucks = RunUtil.Payout(run, math.round(baseSell * 1.5))
	local unitOrns = RunUtil.Payout(run, 5)
	local turnedIn, totalBucks, totalOrns = 0, 0, 0
	for _, child in run.itemsFolder:GetChildren() do
		if
			child:IsA("BasePart")
			and child:GetAttribute("ItemId") == "OutlawBadge"
			and child:GetAttribute("HeldBy") == 0
			and (child.Position - boardPos).Magnitude <= 22
		then
			turnedIn += 1
			totalBucks += unitBucks
			totalOrns += unitOrns
			RunUtil.AddBucks(run, unitBucks)
			RunUtil.AddOrnaments(run, unitOrns)
			RunUtil.Fx(run, { kind = "Sold", position = child.Position, amount = unitBucks })
			child:Destroy()
		end
	end
	if turnedIn > 0 then
		RunUtil.Toast(
			run,
			`{player.DisplayName} turned in {turnedIn} Bounty Badge(s) at the Sheriff Board! (+{totalBucks} JB, +{totalOrns} Ornaments)`,
			"Good"
		)
	else
		RunUtil.ToastTo(
			player,
			`WANTED: {wantedName} — bring their Outlaw Bounty Badge to any Sheriff Board for 1.5x JB + 5 Ornaments!`,
			"Info"
		)
	end
	return turnedIn
end

function ShopShelfService.EnsureStationShelf(
	self: ShopShelfService,
	stationIndex: number,
	origin: Vector3
): Model
	if stationIndex > 0 and self.builtStations[stationIndex] and self.builtStations[stationIndex].Parent then
		return self.builtStations[stationIndex]
	end
	local modelName = if stationIndex > 0
		then `ShopShelf_{stationIndex}`
		else (function()
			self.adHocCounter += 1
			return `ShopShelf_Custom_{self.adHocCounter}`
		end)()

	local model = BuildUtil.Model(modelName, self.folder)
	local baseY = ExpressConfig.Track.GroundY
	local center = Vector3.new(origin.X, baseY, origin.Z)

	-- Wooden shelf backing & counter ledge.
	local counter = BuildUtil.Static(
		model,
		"ShelfCounter",
		Vector3.new(4, 3.2, 19),
		CFrame.new(center + Vector3.new(0, 1.6, 0)),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	BuildUtil.Static(
		model,
		"ShelfUpper",
		Vector3.new(1.6, 0.4, 18.6),
		CFrame.new(center + Vector3.new(-0.8, 4.4, 0)),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	local signPost = BuildUtil.Static(
		model,
		"ShelfSign",
		Vector3.new(0.6, 1.8, 8),
		CFrame.new(center + Vector3.new(0, 6.2, 0)),
		Palette.Pine,
		Enum.Material.Wood
	)
	BuildUtil.Billboard(signPost, "OUTFITTER SHELF · BUY SUPPLIES", 2.2, Palette.Gold, 110)

	-- Counter pickup mat right beside the shelf.
	local counterMat = BuildUtil.Static(
		model,
		"CounterMat",
		Vector3.new(3.2, 0.2, 5.2),
		CFrame.new(center + Vector3.new(3.8, 0.12, 0)),
		Palette.Pine,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	BuildUtil.Billboard(counterMat, "PICKUP COUNTER", 2.0, Palette.Ice, 60)

	local stock = stockForStation(math.max(1, stationIndex))
	for index, entry in stock do
		local def = ExpressConfig.Items[entry.id]
		if def then
			local offsetZ = (index - 3.5) * 2.9
			local itemSize = Vector3.new(
				math.clamp(def.Size.X, 0.9, 1.8),
				math.clamp(def.Size.Y, 0.6, 1.8),
				math.clamp(def.Size.Z, 0.9, 1.8)
			)
			local display = BuildUtil.Static(
				model,
				`Display_{entry.id}`,
				itemSize,
				CFrame.new(center + Vector3.new(0.6, 3.2 + itemSize.Y * 0.5, offsetZ)),
				ITEM_COLORS[entry.id] or Palette.Gold,
				Enum.Material.SmoothPlastic,
				{ CanCollide = false }
			)
			display:SetAttribute("ShopItemId", entry.id)
			display:SetAttribute("ShopPrice", entry.price)
			BuildUtil.Billboard(display, `{def.DisplayName}\n${entry.price} JB`, 2.0, Palette.Gold, 65)
			local prompt =
				BuildUtil.Prompt(display, `Buy ${entry.price} JB`, def.DisplayName, 0.35, Enum.KeyCode.E, 10)
			prompt.Name = "BuyPrompt"
			prompt.Triggered:Connect(function(player)
				self:Purchase(player, entry.id, entry.price, counterMat.Position + Vector3.new(0, 1.6, 0))
			end)
		end
	end

	-- Sheriff Wanted Bounty Board beside the shelf for 1.5x OutlawBadge turn-ins.
	local bountyNames = ExpressConfig.Trail.BountyNames
	local wantedName = bountyNames[(math.max(1, stationIndex) - 1) % #bountyNames + 1]
	local board = BuildUtil.Static(
		model,
		"SheriffBoard",
		Vector3.new(0.8, 5.6, 4.4),
		CFrame.new(center + Vector3.new(0, 2.8, -12.5)),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	BuildUtil.Sign(
		board,
		`WANTED\n{wantedName}\n1.5x BOUNTY`,
		Enum.NormalId.Right,
		Palette.Crimson,
		Palette.Snow
	)
	BuildUtil.Billboard(board, `★ SHERIFF BOUNTY BOARD ★\nWANTED: {wantedName}`, 3.6, Palette.Gold, 95)
	local turnInPrompt =
		BuildUtil.Prompt(board, "Turn In Bounty Badges (1.5x)", "Sheriff Board", 0.5, Enum.KeyCode.F, 12)
	turnInPrompt.Name = "TurnInPrompt"
	turnInPrompt.Triggered:Connect(function(player)
		self:TurnInBadges(player, board.Position, wantedName)
	end)

	model.PrimaryPart = counter
	if stationIndex > 0 then
		self.builtStations[stationIndex] = model
	end
	return model
end

function ShopShelfService.EnsureDepotShelf(self: ShopShelfService, origin: Vector3): Model
	local existing = self.folder:FindFirstChild("ShopShelf_Depot")
	if existing and existing:IsA("Model") then
		return existing
	end
	local model = BuildUtil.Model("ShopShelf_Depot", self.folder)
	local center = origin
	local counter = BuildUtil.Static(
		model,
		"ShelfCounter",
		Vector3.new(4, 3.2, 22),
		CFrame.new(center + Vector3.new(0, 1.6, 0)),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	BuildUtil.Static(
		model,
		"ShelfUpper",
		Vector3.new(1.6, 0.4, 21.4),
		CFrame.new(center + Vector3.new(0.8, 4.4, 0)),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	local signPost = BuildUtil.Static(
		model,
		"ShelfSign",
		Vector3.new(0.6, 1.8, 12),
		CFrame.new(center + Vector3.new(0, 6.2, 0)),
		Palette.Pine,
		Enum.Material.Wood
	)
	BuildUtil.Billboard(signPost, "DEPOT OUTFITTER · SPEND STARTING CASH", 2.2, Palette.Gold, 110)

	local counterMat = BuildUtil.Static(
		model,
		"CounterMat",
		Vector3.new(3.2, 0.2, 5.2),
		CFrame.new(center + Vector3.new(-3.8, 0.12, 0)),
		Palette.Pine,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	BuildUtil.Billboard(counterMat, "PICKUP COUNTER · GRAB SUPPLIES", 2.0, Palette.Ice, 70)

	local stock = {
		{ id = "Coal", price = 35 },
		{ id = "Bandage", price = ExpressConfig.Outfitter.Bandage },
		{ id = "HotCocoa", price = ExpressConfig.Outfitter.HotCocoa },
		{ id = "RepairPlanks", price = 35 },
		{ id = "BarbedWire", price = ExpressConfig.StormDefenses.BarbedWireCost },
		{ id = "AmmoBox", price = 45 },
		{ id = "KnitHelmet", price = ExpressConfig.Outfitter.KnitHelmet },
	}
	for index, entry in stock do
		local def = ExpressConfig.Items[entry.id]
		if def then
			local offsetZ = (index - (#stock + 1) / 2) * 2.9
			local itemSize = Vector3.new(
				math.clamp(def.Size.X, 0.9, 1.8),
				math.clamp(def.Size.Y, 0.6, 1.8),
				math.clamp(def.Size.Z, 0.9, 1.8)
			)
			local display = BuildUtil.Static(
				model,
				`Display_{entry.id}`,
				itemSize,
				CFrame.new(center + Vector3.new(-0.6, 3.2 + itemSize.Y * 0.5, offsetZ)),
				ITEM_COLORS[entry.id] or Palette.Gold,
				Enum.Material.SmoothPlastic,
				{ CanCollide = false }
			)
			display:SetAttribute("ShopItemId", entry.id)
			display:SetAttribute("ShopPrice", entry.price)
			BuildUtil.Billboard(display, `{def.DisplayName}\n${entry.price} JB`, 2.0, Palette.Gold, 65)
			local prompt =
				BuildUtil.Prompt(display, `Buy ${entry.price} JB`, def.DisplayName, 0.25, Enum.KeyCode.E, 10)
			prompt.Name = "BuyPrompt"
			prompt.Triggered:Connect(function(player)
				self:Purchase(player, entry.id, entry.price, counterMat.Position + Vector3.new(0, 1.6, 0))
			end)
		end
	end

	model.PrimaryPart = counter
	return model
end

function ShopShelfService.Destroy(self: ShopShelfService)
	table.clear(self.builtStations)
	if self.folder.Parent then
		self.folder:Destroy()
	end
end

return ShopShelfService
