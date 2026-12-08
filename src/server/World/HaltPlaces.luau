--!strict
-- What the mid-leg Halts do (RouteConfig Route.Rolls.Halt; World/PlaceBuilder templates FishingCamp and Stable).
-- PoiFactory calls OnPlace for every place it spawns; only the Halt kinds answer.
--
--   * Ice-Fishing Camp: each FishingHole gives Halts.FishPerHole Frozen Fish (hold E). Fisher Finn trades coal for
--     them: fish left beside his BarterBarrel become Halts.CoalPerFish coal sacks each.
--   * Reindeer Livery: Stablehand Holly, at the StableForge, patches the locomotive once per run (Halts.StableRepair
--     of its missing health) while the train is stopped alongside.
--
-- State lives on the parts (attributes), so a place that despawns and is rebuilt keeps nothing twice: the halts
-- record what was used per run in `used`.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local ItemFactory = require(script.Parent.Parent.Gameplay.ItemFactory)
local NpcBuilder = require(script.Parent.Parent.Gameplay.NpcBuilder)
local ReindeerModel = require(script.Parent.Parent.Gameplay.ReindeerModel)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)

local Palette = BuildUtil.Palette

local HaltPlaces = {}

-- Per run: keys of holes fished and forges used (by place position), so a rebuilt halt is not refilled.
local used: { [RunUtil.Run]: { [string]: number } } = setmetatable({}, { __mode = "k" }) :: any

local function usedFor(run: RunUtil.Run): { [string]: number }
	local map = used[run]
	if not map then
		map = {}
		used[run] = map
	end
	return map
end

local function keyOf(part: BasePart): string
	local p = part.Position
	return `{math.round(p.X)},{math.round(p.Z)}`
end

local function inReach(run: RunUtil.Run, player: Player, part: BasePart, prompt: ProximityPrompt): boolean
	local root = RunUtil.GetRoot(player)
	return not run.ended
		and RunUtil.GetRunForPlayer(player) == run
		and RunUtil.IsUp(run, player)
		and root ~= nil
		and (root.Position - part.Position).Magnitude <= prompt.MaxActivationDistance + 4
end

local function keeper(model: Model, name: string, feet: CFrame, shirt: Color3, hat: string): Model
	local npc = NpcBuilder.Build({
		name = name,
		scale = 1,
		skin = Palette.Skin,
		shirt = shirt,
		pants = Palette.DarkWood,
		hat = hat,
		hatColor = Palette.Red,
		scarf = Palette.Gold,
		humanoid = false,
		displayName = name,
	}, feet)
	npc:SetAttribute("Placeholder", true)
	npc.Parent = model
	local head = npc:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		BuildUtil.Billboard(head, name, 2.4, Palette.White, 40)
	end
	return npc
end

---------------------------------------------------------------- Ice-Fishing Camp

-- Gives the hole's fish (returns how many it gave).
function HaltPlaces.Fish(run: RunUtil.Run, hole: BasePart): number
	local fished = usedFor(run)
	local key = keyOf(hole)
	local left = ExpressConfig.Halts.FishPerHole - (fished[key] or 0)
	if left <= 0 then
		return 0
	end
	fished[key] = ExpressConfig.Halts.FishPerHole
	for index = 1, left do
		local fish = ItemFactory.Spawn(run, "FrozenFish", hole.CFrame * CFrame.new(0, 1 + index * 0.6, 1.5))
		if fish then
			fish.Anchored = false
		end
	end
	local prompt = hole:FindFirstChild("FishPrompt")
	if prompt then
		prompt:Destroy()
	end
	return left
end

-- Trades the loose fish beside the barrel for coal (returns the coal sacks given).
function HaltPlaces.Barter(run: RunUtil.Run, barrel: BasePart): number
	local config = ExpressConfig.Halts
	local fish = 0
	for _, item in run.itemsFolder:GetChildren() do
		if
			item:IsA("BasePart")
			and item:GetAttribute("ItemId") == "FrozenFish"
			and item:GetAttribute("HeldBy") == 0
			and (item.Position - barrel.Position).Magnitude <= config.BarterRadius
		then
			fish += 1
			item:Destroy()
		end
	end
	local coal = fish * config.CoalPerFish
	for index = 1, coal do
		ItemFactory.Spawn(run, "Coal", barrel.CFrame * CFrame.new(-2.5, 1, -1.5 + ((index - 1) % 3) * 1.4))
	end
	return coal
end

local function fishingCamp(run: RunUtil.Run, model: Model)
	local fished = usedFor(run)
	for _, part in model:GetChildren() do
		if part.Name == "FishingHole" and part:IsA("BasePart") then
			if (fished[keyOf(part)] or 0) < ExpressConfig.Halts.FishPerHole then
				local prompt = BuildUtil.Prompt(part, "Fish", "Fishing Hole", 1.5, Enum.KeyCode.E, 6)
				prompt.Name = "FishPrompt"
				prompt.Triggered:Connect(function(player: Player)
					if inReach(run, player, part, prompt) and HaltPlaces.Fish(run, part) > 0 then
						RunUtil.ToastTo(player, "A Frozen Fish! Fisher Finn trades coal for those.", "Good")
					end
				end)
			end
		end
	end
	local barrel = model:FindFirstChild("BarterBarrel")
	if barrel and barrel:IsA("BasePart") then
		local prompt = BuildUtil.Prompt(barrel, "Trade fish for coal", "Fisher Finn", 0.4, Enum.KeyCode.E, 8)
		prompt.Name = "BarterPrompt"
		prompt.Triggered:Connect(function(player: Player)
			if not inReach(run, player, barrel, prompt) then
				return
			end
			local coal = HaltPlaces.Barter(run, barrel)
			if coal > 0 then
				RunUtil.Toast(run, `Fisher Finn traded {coal} coal sack(s) for your fish.`, "Good")
			else
				RunUtil.ToastTo(
					player,
					`Fisher Finn: "Drop your catch by my barrel and I'll swap it for coal."`,
					"Info"
				)
			end
		end)
		keeper(
			model,
			"Fisher Finn",
			barrel.CFrame * CFrame.new(0, -1.5, 2.6),
			Color3.fromRGB(40, 90, 150),
			"Beanie"
		)
	end
end

---------------------------------------------------------------- Reindeer Livery

-- Patches the locomotive (returns the health restored, 0 when not possible).
function HaltPlaces.PatchLocomotive(run: RunUtil.Run, forge: BasePart): number
	local config = ExpressConfig.Halts
	local map = usedFor(run)
	local key = keyOf(forge)
	if map[key] then
		return 0
	end
	local train = run.train
	if not train or not train:IsStopped(ExpressConfig.SafeZones.DockMaxSpeed) then
		return 0
	end
	local z = forge.Position.Z
	if z < train:RearZ() - config.StableReach or z > train:FrontZ() + config.StableReach then
		return 0
	end
	local loco = train:GetLocomotive()
	local maxHealth = (loco:GetAttribute("MaxHealth") :: number?) or 0
	local health = (loco:GetAttribute("Health") :: number?) or 0
	local amount = (maxHealth - health) * config.StableRepair
	if amount <= 0 then
		return 0
	end
	map[key] = 1
	train:HealCar(loco, amount)
	return amount
end

local function stable(run: RunUtil.Run, model: Model, origin: CFrame)
	for index, at in { Vector3.new(7, 0, 2), Vector3.new(12, 0, 6) } do
		local deer = ReindeerModel.Build(origin * CFrame.new(at) * CFrame.Angles(0, index * 1.3, 0))
		for _, part in deer:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
			end
		end
		deer.Parent = model
	end
	local forge = model:FindFirstChild("StableForge")
	if not forge or not forge:IsA("BasePart") then
		return
	end
	keeper(model, "Stablehand Holly", forge.CFrame * CFrame.new(0, -1.2, 2.4), Palette.DeepRed, "Earmuffs")
	if usedFor(run)[keyOf(forge)] then
		return
	end
	local prompt =
		BuildUtil.Prompt(forge, "Patch the locomotive", "Stablehand Holly", 0.8, Enum.KeyCode.E, 10)
	prompt.Name = "PatchPrompt"
	prompt.Triggered:Connect(function(player: Player)
		if not inReach(run, player, forge, prompt) then
			return
		end
		local amount = HaltPlaces.PatchLocomotive(run, forge)
		if amount > 0 then
			prompt:Destroy()
			RunUtil.Toast(
				run,
				`Stablehand Holly patched the locomotive (+{math.floor(amount)} health).`,
				"Good"
			)
		else
			RunUtil.ToastTo(
				player,
				`Stablehand Holly: "Stop your engine alongside and I'll see to it. Once, mind."`,
				"Info"
			)
		end
	end)
end

function HaltPlaces.OnPlace(run: RunUtil.Run, kind: string, model: Model, origin: CFrame)
	if kind == "IceFishingCamp" then
		fishingCamp(run, model)
	elseif kind == "ReindeerLivery" then
		stable(run, model, origin)
	end
end

return table.freeze(HaltPlaces)
