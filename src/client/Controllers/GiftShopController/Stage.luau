--!strict
-- What the player sees inside their own shop: the fixed camera, the customer, the gift on the counter, the
-- selection preview and the wrap animation. Client-only and presentation-only; the server already paid.
-- Art comes through AssetRegistry and relies only on the contracts in docs/ASSETS.md (markers, pivots,
-- WrapRole). The animation is a placeholder until the style is chosen; its length comes from the snapshot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AssetRegistry = require(ReplicatedStorage.AssetRegistry)
local Materials = require(ReplicatedStorage.Config.Materials)
local Recipes = require(ReplicatedStorage.Config.Recipes)

local ASSET_WAIT_SECONDS = 15
local GHOST_TRANSPARENCY = 0.55
local CUSTOMER_FADE_SECONDS = 0.25

export type Stage = {
	Shop: Model,
	Folder: Folder,
	GiftZone: BasePart,
	CustomerSpot: BasePart,
	CameraAnchor: BasePart,
	Customer: Model?,
	Gift: Model?,
	Parcel: Model?,
	ShownRecipe: string?,
	Connections: { RBXScriptConnection },
	Destroyed: boolean,
}

local Stage = {}

local function restOn(zone: BasePart): CFrame
	return zone.CFrame * CFrame.new(0, -zone.Size.Y / 2, 0)
end

local function setLocalTransparency(model: Model, value: number)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = value
		end
	end
end

local function fade(model: Model, from: number, to: number, seconds: number)
	local value = Instance.new("NumberValue")
	value.Value = from
	value.Changed:Connect(function(current)
		if model.Parent then
			setLocalTransparency(model, current)
		end
	end)
	local tween = TweenService:Create(value, TweenInfo.new(seconds), { Value = to })
	tween.Completed:Connect(function()
		value:Destroy()
	end)
	setLocalTransparency(model, from)
	tween:Play()
end

local function scaleOver(model: Model, from: number, to: number, seconds: number, style: Enum.EasingStyle?)
	local value = Instance.new("NumberValue")
	value.Value = from
	value.Changed:Connect(function(current)
		if model.Parent and current > 0.01 then
			model:ScaleTo(current)
		end
	end)
	local tween =
		TweenService:Create(value, TweenInfo.new(seconds, style or Enum.EasingStyle.Back), { Value = to })
	tween.Completed:Connect(function()
		value:Destroy()
	end)
	if from > 0.01 then
		model:ScaleTo(from)
	end
	tween:Play()
	return tween
end

-- Recolours a parcel's WrapRole parts. A nil material leaves that role as a neutral ghost.
local function paint(parcel: Model, paperKey: string?, ribbonKey: string?)
	for _, role in { "Paper", "Ribbon" } do
		local key = if role == "Paper" then paperKey else ribbonKey
		local material = if key then Materials.ByKey[key] else nil
		for _, part in AssetRegistry.PartsWithRole(parcel, role) do
			if material then
				part.Color = Color3.fromHex(material.Color)
			end
			part.Transparency = if material then 0 else 0.8
		end
	end
end

local function lockCamera(stage: Stage)
	local camera = Workspace.CurrentCamera
	if not camera or stage.Destroyed then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = stage.CameraAnchor.CFrame
	local fov = stage.CameraAnchor:GetAttribute("FieldOfView")
	if type(fov) == "number" then
		camera.FieldOfView = fov
	end
end

-- Finds the player's shop and its markers. Yields while the shop streams in; returns nil on timeout.
function Stage.mount(plotName: string): Stage?
	local plots = Workspace:WaitForChild("Plots", ASSET_WAIT_SECONDS)
	local shop = if plots then plots:WaitForChild(plotName, ASSET_WAIT_SECONDS) else nil
	if not shop or not shop:IsA("Model") then
		warn(`[GiftShop] Shop Workspace.Plots.{plotName} did not arrive`)
		return nil
	end
	local markers = shop:WaitForChild("Markers", ASSET_WAIT_SECONDS)
	if not markers then
		return nil
	end
	for _, name in { "GiftZone", "CustomerSpot", "CameraAnchor" } do
		markers:WaitForChild(name, ASSET_WAIT_SECONDS)
	end
	local giftZone = AssetRegistry.Marker(shop, "GiftZone")
	local customerSpot = AssetRegistry.Marker(shop, "CustomerSpot")
	local cameraAnchor = AssetRegistry.Marker(shop, "CameraAnchor")
	if not giftZone or not customerSpot or not cameraAnchor then
		warn("[GiftShop] The shop is missing GiftZone, CustomerSpot or CameraAnchor (docs/ASSETS.md)")
		return nil
	end

	local folder = Instance.new("Folder")
	folder.Name = "Presentation"
	folder.Parent = shop

	local stage: Stage = {
		Shop = shop,
		Folder = folder,
		GiftZone = giftZone,
		CustomerSpot = customerSpot,
		CameraAnchor = cameraAnchor,
		Customer = nil,
		Gift = nil,
		Parcel = nil,
		ShownRecipe = nil,
		Connections = {},
		Destroyed = false,
	}

	-- Roblox's camera scripts reset the camera when a character spawns; keep it fixed on the counter.
	local function watchCamera()
		local camera = Workspace.CurrentCamera
		if camera then
			table.insert(
				stage.Connections,
				camera:GetPropertyChangedSignal("CameraType"):Connect(function()
					if camera.CameraType ~= Enum.CameraType.Scriptable then
						lockCamera(stage)
					end
				end)
			)
		end
	end
	table.insert(
		stage.Connections,
		Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			watchCamera()
			lockCamera(stage)
		end)
	)
	watchCamera()
	lockCamera(stage)

	local customer = AssetRegistry.Clone("Characters", "Customer", ASSET_WAIT_SECONDS)
	if customer then
		customer:PivotTo(restOn(customerSpot))
		customer.Parent = folder
		stage.Customer = customer
	end
	return stage
end

function Stage.destroy(stage: Stage)
	stage.Destroyed = true
	for _, connection in stage.Connections do
		connection:Disconnect()
	end
	table.clear(stage.Connections)
	stage.Folder:Destroy()
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
	end
end

local function clearGift(stage: Stage)
	if stage.Gift then
		stage.Gift:Destroy()
		stage.Gift = nil
	end
	if stage.Parcel then
		stage.Parcel:Destroy()
		stage.Parcel = nil
	end
	stage.ShownRecipe = nil
end

-- Puts the gift for a new ticket on the counter, with the customer stepping in.
function Stage.ShowOrder(stage: Stage, recipeKey: string?)
	if stage.Destroyed or stage.ShownRecipe == recipeKey then
		return
	end
	clearGift(stage)
	if stage.Customer then
		fade(stage.Customer, 1, 0, CUSTOMER_FADE_SECONDS)
	end
	if not recipeKey then
		return
	end
	local recipe = Recipes.ByKey[recipeKey]
	local gift = AssetRegistry.Clone("Gifts", recipe.Gift, ASSET_WAIT_SECONDS)
	if gift and not stage.Destroyed then
		gift:PivotTo(restOn(stage.GiftZone))
		gift.Parent = stage.Folder
		stage.Gift = gift
	end
	stage.ShownRecipe = recipeKey
end

-- A see-through parcel over the gift showing the chosen paper and ribbon.
function Stage.Preview(stage: Stage, paperKey: string?, ribbonKey: string?)
	local recipeKey = stage.ShownRecipe
	if stage.Destroyed or not recipeKey then
		return
	end
	if paperKey == nil and ribbonKey == nil then
		if stage.Parcel then
			stage.Parcel:Destroy()
			stage.Parcel = nil
		end
		return
	end
	if not stage.Parcel then
		local parcel = AssetRegistry.Clone("Parcels", Recipes.ByKey[recipeKey].Parcel, ASSET_WAIT_SECONDS)
		if not parcel or stage.Destroyed then
			return
		end
		parcel:PivotTo(restOn(stage.GiftZone))
		parcel.Parent = stage.Folder
		stage.Parcel = parcel
	end
	local parcel = stage.Parcel :: Model
	paint(parcel, paperKey, ribbonKey)
	setLocalTransparency(parcel, GHOST_TRANSPARENCY)
end

-- Placeholder wrap: the gift shrinks away, the parcel firms up with a pop, the bow snaps, then the
-- customer takes it. Runs for `seconds` and calls `done` after.
function Stage.PlayWrap(stage: Stage, recipeKey: string, seconds: number, done: () -> ())
	local recipe = Recipes.ByKey[recipeKey]
	task.spawn(function()
		if stage.Destroyed then
			done()
			return
		end
		if stage.ShownRecipe ~= recipeKey then
			Stage.ShowOrder(stage, recipeKey)
		end
		Stage.Preview(stage, recipe.Paper, recipe.Ribbon)
		local parcel = stage.Parcel
		local gift = stage.Gift
		if gift then
			scaleOver(gift, 1, 0.05, seconds * 0.35, Enum.EasingStyle.Quad)
		end
		if parcel then
			fade(parcel, GHOST_TRANSPARENCY, 0, seconds * 0.35)
			scaleOver(parcel, 0.8, 1, seconds * 0.45)
		end
		task.wait(seconds * 0.55)
		if parcel and parcel.Parent then
			-- Bow snap: the ribbon parts flash bright for a beat.
			for _, part in AssetRegistry.PartsWithRole(parcel, "Ribbon") do
				local original = part.Color
				part.Color = Color3.new(1, 1, 1)
				task.delay(seconds * 0.12, function()
					if part.Parent then
						part.Color = original
					end
				end)
			end
		end
		task.wait(seconds * 0.45)
		if gift and gift.Parent then
			gift:Destroy()
		end
		if parcel and parcel.Parent then
			fade(parcel, 0, 1, 0.25)
			task.delay(0.3, function()
				parcel:Destroy()
			end)
		end
		if stage.Parcel == parcel then
			stage.Parcel = nil
		end
		if stage.Gift == gift then
			stage.Gift = nil
		end
		stage.ShownRecipe = nil
		if stage.Customer then
			fade(stage.Customer, 0, 1, CUSTOMER_FADE_SECONDS)
		end
		task.wait(CUSTOMER_FADE_SECONDS)
		done()
	end)
end

return table.freeze(Stage)
