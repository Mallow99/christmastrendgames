--!strict
-- Hired Hands: specialists recruited at a Safe Zone's Hired Hand Post who ride for the whole run (unlike rescued
-- riders, who get off at their station). Up to three at once. Monsters that reach a hand knock it out; it gets
-- back on its feet at the next Safe Zone. Roster and numbers: ExpeditionConfig.HiredHands.

local BuildUtil = require(script.Parent.BuildUtil)
local CrewService = require(script.Parent.CrewService)
local ExpeditionConfig = require(script.Parent.ExpeditionConfig)
local ItemDragService = require(script.Parent.ItemDragService)
local NpcBuilder = require(script.Parent.NpcBuilder)
local RunUtil = require(script.Parent.RunUtil)
local TrainBuilder = require(script.Parent.Parent.Train.TrainBuilder)

local Palette = BuildUtil.Palette
local HandConfig = ExpeditionConfig.HiredHands

local HiredHandService = {}
HiredHandService.__index = HiredHandService

export type Hand = {
	id: string, -- roster key
	def: ExpeditionConfig.HandDef,
	npc: Model,
	root: BasePart,
	health: number,
	knockedOut: boolean,
	cooldown: number,
	slot: number,
}

type Fields = {
	run: RunUtil.Run,
	hands: { Hand },
	posts: { [number]: { string } }, -- station index -> roster keys on offer
	hired: { [string]: boolean },
	freeHires: number,
	lastHire: { [Player]: number },
}

export type HiredHandService = typeof(setmetatable({} :: Fields, HiredHandService))

local function rosterKeys(): { string }
	local keys = {}
	for key in HandConfig.Roster do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

function HiredHandService.new(run: RunUtil.Run): HiredHandService
	local self = setmetatable(
		{
			run = run,
			hands = {},
			posts = {},
			hired = {},
			freeHires = 0,
			lastHire = {},
		} :: Fields,
		HiredHandService
	)
	-- Every post's offer is rolled up front from the run seed.
	local rng = Random.new(run.seed + 211)
	local keys = rosterKeys()
	if run.safeZones then
		for _, station in run.safeZones:GetStations() do
			if not station.isSanctuary then
				local pool = table.clone(keys)
				local offer = {}
				for _ = 1, math.min(HandConfig.OffersPerPost, #pool) do
					table.insert(offer, table.remove(pool, rng:NextInteger(1, #pool)) :: string)
				end
				self.posts[station.index] = offer
			end
		end
	end
	return self
end

function HiredHandService.GetHands(self: HiredHandService): { Hand }
	return self.hands
end

function HiredHandService.GetOffer(self: HiredHandService, stationIndex: number): { string }
	return self.posts[stationIndex] or {}
end

function HiredHandService.ActiveCount(self: HiredHandService): number
	local count = 0
	for _, hand in self.hands do
		if not hand.knockedOut then
			count += 1
		end
	end
	return count
end

function HiredHandService.Has(self: HiredHandService, role: string): boolean
	for _, hand in self.hands do
		if hand.id == role and not hand.knockedOut then
			return true
		end
	end
	return false
end

function HiredHandService.GrantFreeHire(self: HiredHandService)
	self.freeHires += 1
	RunUtil.Toast(self.run, "Your next Hired Hand is free!", "Good")
end

-- Where a hand rides: in the cab, or on the caboose roof for the sharpshooter.
function HiredHandService._ridePoint(self: HiredHandService, hand: Hand): (BasePart?, CFrame?)
	local train = self.run.train
	local cars = train:GetCars()
	if hand.def.Ride == "Roof" then
		local car = cars[#cars]
		local root = car and car.PrimaryPart
		if not root then
			return nil, nil
		end
		return root, root.CFrame * CFrame.new(0, TrainBuilder.FloorOffset + 7.4, 2)
	end
	local loco = cars[1]
	local root = loco and loco.PrimaryPart
	if not root then
		return nil, nil
	end
	local spawns = train:GetSpawnCFrames()
	local anchor = spawns[math.max(1, #spawns - hand.slot + 1)] or root.CFrame
	return root, anchor * CFrame.new(0, 0, 0.8)
end

function HiredHandService._place(self: HiredHandService, hand: Hand)
	local chassis, at = self:_ridePoint(hand)
	if not chassis or not at then
		return
	end
	hand.root.Anchored = true
	local existing = hand.root:FindFirstChild("RideWeld")
	if existing then
		existing:Destroy()
	end
	hand.npc:PivotTo(at * CFrame.new(0, NpcBuilder.PivotHeight(0.9), 0))
	BuildUtil.Weld(chassis, hand.root, "RideWeld")
	hand.root.Anchored = false
end

function HiredHandService.Hire(
	self: HiredHandService,
	player: Player?,
	role: string,
	stationIndex: number?
): boolean
	local run = self.run
	local def = HandConfig.Roster[role]
	if run.ended or not def then
		return false
	end
	if player then
		local now = os.clock()
		if now - (self.lastHire[player] or -math.huge) < 0.6 then
			return false
		end
		self.lastHire[player] = now
	end
	if self.hired[role] then
		if player then
			RunUtil.ToastTo(player, `{def.DisplayName} already rides with you.`, "Info")
		end
		return false
	end
	if #self.hands >= HandConfig.MaxActive then
		if player then
			RunUtil.ToastTo(player, `The train has room for {HandConfig.MaxActive} Hired Hands.`, "Warning")
		end
		return false
	end
	if stationIndex and not table.find(self.posts[stationIndex] or {}, role) then
		return false
	end
	local free = self.freeHires > 0
	if not free then
		if run.jingleBucks < def.Cost then
			if player then
				RunUtil.ToastTo(player, `Not enough Jingle Bucks ({run.jingleBucks}/{def.Cost}).`, "Warning")
			end
			return false
		end
		if not RunUtil.SpendBucks(run, def.Cost) then
			return false
		end
	else
		self.freeHires -= 1
	end
	local npc = NpcBuilder.Build({
		name = def.DisplayName,
		scale = 0.9,
		skin = Palette.Skin,
		shirt = def.Shirt,
		pants = Color3.fromRGB(50, 50, 70),
		hat = def.Hat,
		hatColor = Palette.Red,
		scarf = Palette.Gold,
		humanoid = false,
		displayName = def.DisplayName,
	}, CFrame.new(run.train:GetLocomotive():GetPivot().Position))
	npc:SetAttribute("HiredHand", role)
	npc.Parent = run.npcFolder
	run.cleaner:Add(npc)
	local root = npc.PrimaryPart :: BasePart
	BuildUtil.Billboard(root, `{def.DisplayName} · {def.Role}`, 3.6, Palette.Gold, 60)
	local hand: Hand = {
		id = role,
		def = def,
		npc = npc,
		root = root,
		health = HandConfig.MaxHealth,
		knockedOut = false,
		cooldown = 0,
		slot = #self.hands + 1,
	}
	table.insert(self.hands, hand)
	self.hired[role] = true
	self:_place(hand)
	self:_publish()
	local cost = if free then "free" else `{def.Cost} JB`
	RunUtil.Toast(run, `{def.DisplayName} the {def.Role} joins the crew ({cost}).`, "Good")
	if role == "Quartermaster" then
		self:Rumour()
	end
	return true
end

function HiredHandService._publish(self: HiredHandService)
	local names = {}
	for _, hand in self.hands do
		table.insert(names, if hand.knockedOut then `{hand.def.DisplayName} (out)` else hand.def.DisplayName)
	end
	self.run.folder:SetAttribute("HiredHands", table.concat(names, ", "))
	self.run.folder:SetAttribute("HiredHandCount", self:ActiveCount())
end

-- Quartermaster: points the crew at the next rare find within earshot.
function HiredHandService.Rumour(self: HiredHandService)
	local run = self.run
	if not self:Has("Quartermaster") or not run.rareFinds then
		return
	end
	local front = run.train:FrontZ()
	local find = run.rareFinds:NextAhead(front, HandConfig.QuartermasterRumourRange)
	if find then
		local km = math.floor((find.z - front) / 100 + 0.5) / 10
		RunUtil.Toast(
			run,
			`Ledger Lou: "Word is there's a {find.def.DisplayName} about {km} km ahead."`,
			"Tip"
		)
	end
end

function HiredHandService.SellMultiplier(self: HiredHandService): number
	return if self:Has("Quartermaster") then HandConfig.QuartermasterSellBonus else 1
end

function HiredHandService.ReviveMultiplier(self: HiredHandService): number
	return if self:Has("Medic") then HandConfig.MedicReviveMultiplier else 1
end

function HiredHandService._knockOut(self: HiredHandService, hand: Hand)
	hand.knockedOut = true
	hand.health = 0
	hand.npc:SetAttribute("KnockedOut", true)
	RunUtil.Toast(
		self.run,
		`{hand.def.DisplayName} is knocked out! They'll recover at the next Safe Zone.`,
		"Danger"
	)
	self:_publish()
end

-- Docked at a Safe Zone: everyone gets back up.
function HiredHandService.OnDock(self: HiredHandService)
	local recovered = 0
	for _, hand in self.hands do
		if hand.knockedOut then
			hand.knockedOut = false
			hand.health = HandConfig.MaxHealth
			hand.npc:SetAttribute("KnockedOut", nil)
			recovered += 1
		end
	end
	if recovered > 0 then
		RunUtil.Toast(self.run, `{recovered} Hired Hand(s) are back on their feet.`, "Good")
		self:_publish()
	end
	self:Rumour()
end

function HiredHandService._stepHand(self: HiredHandService, hand: Hand, dt: number)
	local run = self.run
	local position = hand.root.Position
	-- Monsters that reach a hand hurt it.
	if run.enemies then
		local nearest = run.enemies:FindNearest(position, HandConfig.HitRange, false)
		if nearest then
			hand.health -= HandConfig.HitDamage * dt
			if hand.health <= 0 then
				self:_knockOut(hand)
				return
			end
		end
	end
	hand.cooldown -= dt
	if hand.id == "Stoker" then
		if hand.cooldown <= 0 and run.train:GetFuelPercent() < HandConfig.StokerThreshold then
			hand.cooldown = HandConfig.StokerInterval
			for _, child in run.itemsFolder:GetChildren() do
				local fuel = child:GetAttribute("FuelValue")
				if
					child:IsA("BasePart")
					and type(fuel) == "number"
					and fuel > 0
					and child:GetAttribute("DeliverValue") == nil -- never burns presents
					and child:GetAttribute("HeldBy") == 0
					and run.train:GetCarAtPosition(child.Position, 1) ~= nil
				then
					ItemDragService.Burn(run, child, nil)
					break
				end
			end
		end
	elseif hand.id == "Sharpshooter" then
		if hand.cooldown <= 0 and run.enemies then
			local target, part = run.enemies:FindNearest(position, HandConfig.SharpshooterRange, true)
			if target and part then
				hand.cooldown = HandConfig.SharpshooterInterval
				run.enemies:Damage(target, HandConfig.SharpshooterDamage, nil, "HiredSharpshooter")
				RunUtil.Fx(run, {
					kind = "Tracer",
					from = position + Vector3.new(0, 2, 0),
					to = part.Position,
					weaponId = "CandyCaneRifle",
				})
			else
				hand.cooldown = 0.4
			end
		end
	elseif hand.id == "Tinkerer" then
		local worst: Model? = nil
		local worstFraction = 1
		for _, car in run.train:GetCars() do
			local health = (car:GetAttribute("Health") :: number?) or 0
			local maxHealth = (car:GetAttribute("MaxHealth") :: number?) or 1
			if health > 0 and health / maxHealth < worstFraction then
				worst, worstFraction = car, health / maxHealth
			end
		end
		if worst then
			run.train:HealCar(worst, HandConfig.TinkererRepairPerSecond * dt)
		end
	elseif hand.id == "Medic" then
		for player in run.players do
			local root = RunUtil.GetRoot(player)
			if root and (root.Position - position).Magnitude <= HandConfig.MedicRadius then
				CrewService.Heal(run, player, HandConfig.MedicHealPerSecond * dt)
			end
		end
	end
end

function HiredHandService.Step(self: HiredHandService, dt: number)
	if self.run.ended then
		return
	end
	for _, hand in self.hands do
		if not hand.knockedOut and hand.npc.Parent then
			self:_stepHand(hand, dt)
		end
	end
end

-- Re-seat everyone after the train's cars change (a new car moves the caboose).
function HiredHandService.OnCarsChanged(self: HiredHandService)
	for _, hand in self.hands do
		self:_place(hand)
	end
end

function HiredHandService.Destroy(self: HiredHandService)
	table.clear(self.hands)
	table.clear(self.lastHire)
end

HiredHandService.StationOffset = CFrame.new(6, 0, -90) -- the post, relative to a station marker (platform side)

return HiredHandService
