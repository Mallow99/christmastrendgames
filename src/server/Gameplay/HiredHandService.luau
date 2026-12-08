--!strict
-- Hired Hands: unique NPC specialists who ride the train for the rest of the run (ExpressConfig.Hands).
-- Distinct from rescued passengers (who leave at their station) and from player classes.
--
-- Where to hire (RouteGenerator decides who appears where, so a hand is never in two places at once):
--   * every station's Hiring Board offers two hands for Jingle Bucks;
--   * a Wanderer slot by the line has one hand waiting at a campfire, at half price;
--   * Blitzen the Reindeer is only ever found at a Reindeer Stable (free).
-- Up to Route.MaxHands at once, each hand once per run. Passive Effects become run modifiers (FuelBurn, Speed,
-- Sell, ShopPrice); Abilities run every step: Snipe, Heal, Repair, Scout, Stoke, Rumour. Monsters next to a
-- hand hurt it; knocked out, it stops working (no ability, no effects) until the train next docks at a Safe Zone.
-- Nurse Noelle also speeds up revives (CrewService asks ReviveMultiplier). A Night Watch side quest pays a free
-- hire (GrantFreeHire): the next paid hire costs nothing.
--
-- Run folder attributes for the HUD: `HiredHands` (comma-separated, "(KO)" after a knocked-out hand),
-- `HiredHandCount`, `FreeHires`.

local BuildUtil = require(script.Parent.BuildUtil)
local NpcDialogue = require(game:GetService("ReplicatedStorage").Contracts.NpcDialogue)
local NpcSpeech = require(script.Parent.NpcSpeech)
local CrewService = require(script.Parent.CrewService)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemDragService = require(script.Parent.ItemDragService)
local NoticeBoard = require(script.Parent.NoticeBoard)
local NpcBuilder = require(script.Parent.NpcBuilder)
local NpcTemplates = require(script.Parent.NpcTemplates)
local RouteGenerator = require(script.Parent.Parent.World.RouteGenerator)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette
local Hiring = ExpressConfig.Hiring

local HiredHandService = {}
HiredHandService.__index = HiredHandService

type Hired = {
	key: string,
	def: ExpressConfig.HandDef,
	npc: Model?,
	clock: number,
	health: number,
	knockedOut: boolean,
}

type Fields = {
	run: RunUtil.Run,
	hired: { Hired },
	order: { string }, -- hired keys, in order
	recruits: { [string]: ProximityPrompt }, -- open offers by hand key (removed once hired)
	scouted: { [number]: boolean }, -- placement indices Scout Wren has already called out
	rumoured: { [number]: boolean }, -- rare finds Quartermaster Bertie has already heard about
	lastHire: { [Player]: number },
	freeHires: number,
}

export type HiredHandService = typeof(setmetatable({} :: Fields, HiredHandService))

local function npcSpec(def: ExpressConfig.HandDef): NpcBuilder.NpcSpec
	return {
		name = def.DisplayName,
		scale = if def.Role == "Reindeer" then 1.15 else 1,
		skin = if def.Role == "Reindeer" then def.Shirt else Palette.Skin,
		shirt = def.Shirt,
		pants = def.Pants,
		hat = def.Hat,
		hatColor = def.HatColor,
		humanoid = false,
		displayName = `{def.DisplayName} · {def.Role}`,
	}
end

function HiredHandService.new(run: RunUtil.Run): HiredHandService
	local self = setmetatable(
		{
			run = run,
			hired = {},
			order = {},
			recruits = {},
			scouted = {},
			rumoured = {},
			lastHire = {},
			freeHires = 0,
		} :: Fields,
		HiredHandService
	)

	-- Wanderers wait by the line.
	local world = run.world
	for _, placement in RouteGenerator.Filter(run.route, "Wanderer", true) do
		local hand = placement.hand
		if hand then
			local x = placement.side * 22
			for attempt = 0, 5 do
				local z = placement.z + attempt * ExpressConfig.Route.SlotShift
				local fp = { xMin = x - 8, xMax = x + 8, zMin = z - 8, zMax = z + 8 }
				if world:IsAreaFree(fp.xMin, fp.xMax, fp.zMin, fp.zMax, 6) then
					world:AddFeature("Wanderer", z, placement.side, { hand = hand, x = x }, fp)
					break
				end
			end
		end
	end
	world:RegisterHandler("Wanderer", {
		Spawn = function(feature)
			return self:_spawnWanderer(feature)
		end,
	})

	-- Station Hiring Boards; knocked-out hands recover whenever the train docks.
	if run.safeZones then
		run.safeZones:OnStationBuilt(function(station, model, anchor)
			self:_buildBoard(station, model, anchor)
		end)
		run.safeZones:OnDocked(function(_station, _firstVisit)
			self:OnDock()
		end)
	end
	return self
end

function HiredHandService.MaxHands(): number
	return ExpressConfig.Route.MaxHands
end

function HiredHandService.IsHired(self: HiredHandService, key: string): boolean
	return table.find(self.order, key) ~= nil
end

function HiredHandService.GetHired(self: HiredHandService): { string }
	return table.clone(self.order)
end

-- Offer a hand for hire from a prompt on `parent`.
function HiredHandService.Offer(
	self: HiredHandService,
	parent: BasePart,
	key: string,
	price: number
): ProximityPrompt?
	local def = ExpressConfig.Hands[key]
	if not def or self:IsHired(key) then
		return nil
	end
	local action = if price > 0 then `Hire {def.DisplayName} ({price} JB)` else `Recruit {def.DisplayName}`
	local prompt = BuildUtil.Prompt(
		parent,
		action,
		`{def.Role}: {def.Description}`,
		0.5,
		Enum.KeyCode.E,
		Hiring.PromptDistance
	)
	prompt.Name = "HirePrompt"
	prompt:SetAttribute("HandKey", key)
	prompt.Triggered:Connect(function(player: Player)
		self:Hire(player, key, price)
	end)
	self.recruits[key] = prompt
	return prompt
end

function HiredHandService.Hire(self: HiredHandService, player: Player?, key: string, price: number): boolean
	local run = self.run
	local def = ExpressConfig.Hands[key]
	if run.ended or not def then
		return false
	end
	if player then
		if RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player) then
			return false
		end
		local now = os.clock()
		if now - (self.lastHire[player] or -math.huge) < 0.6 then
			return false
		end
		self.lastHire[player] = now
	end
	local function tell(text: string, tone: string)
		if player then
			RunUtil.ToastTo(player, text, tone)
		end
	end
	if self:IsHired(key) then
		tell(`{def.DisplayName} already rides with you.`, "Info")
		return false
	end
	if #self.order >= ExpressConfig.Route.MaxHands then
		tell(`The crew is full: {ExpressConfig.Route.MaxHands} hired hands at most.`, "Warning")
		return false
	end
	if price > 0 and self.freeHires > 0 then
		self.freeHires -= 1
		price = 0
		tell(`Your free hire covers {def.DisplayName}.`, "Good")
	end
	if price > 0 and not RunUtil.SpendBucks(run, price) then
		tell(`Not enough Jingle Bucks ({run.jingleBucks}/{price}).`, "Warning")
		return false
	end
	local hired: Hired = {
		key = key,
		def = def,
		npc = nil,
		clock = 0,
		health = Hiring.HandMaxHealth,
		knockedOut = false,
	}
	table.insert(self.hired, hired)
	table.insert(self.order, key)
	if def.Effects then
		RunUtil.SetModifiers(run, `Hand:{key}`, table.clone(def.Effects))
	end
	local prompt = self.recruits[key]
	if prompt then
		local holder = prompt.Parent
		prompt:Destroy()
		self.recruits[key] = nil
		-- A wanderer or stable hand walks off to the train: remove their roadside NPC.
		local npc = holder and holder.Parent -- the prompt hangs on the recruit's root part
		if npc and npc:IsA("Model") and npc:GetAttribute("RecruitNpc") then
			npc:Destroy()
		end
	end
	self:_board(hired, #self.hired)
	self:_publish()
	local who = if player then player.DisplayName else "The crew"
	RunUtil.Toast(run, `{who} hired {def.DisplayName} ({def.Role}). {def.Description}`, "Good")
	return true
end

-- Rides on the rear car (welded like a seated passenger).
function HiredHandService._board(self: HiredHandService, hired: Hired, index: number)
	if hired.npc then
		hired.npc:Destroy()
		hired.npc = nil
	end
	local cars = self.run.train:GetCars()
	local car = cars[#cars]
	local chassis = car and car.PrimaryPart
	if not chassis then
		return
	end
	local spec = npcSpec(hired.def)
	local seat = chassis.CFrame
		* CFrame.new(
			if index % 2 == 0 then 2.4 else -2.4,
			0.5 + NpcBuilder.PivotHeight(spec.scale),
			(index - 2) * 3
		)
	local npc = NpcTemplates.Place(spec.name, seat * CFrame.new(0, -NpcBuilder.PivotHeight(spec.scale), 0))
		or NpcBuilder.Build(spec, seat)
	npc:SetAttribute("HiredHand", hired.key)
	npc:SetAttribute("KnockedOut", if hired.knockedOut then true else nil)
	npc.Parent = self.run.npcFolder
	local root = npc.PrimaryPart
	if root then
		root.Anchored = false
		BuildUtil.Weld(chassis, root, "HandWeld")
	end
	hired.npc = npc
end

function HiredHandService._publish(self: HiredHandService)
	local names = {}
	for _, hired in self.hired do
		table.insert(
			names,
			if hired.knockedOut then `{hired.def.DisplayName} (KO)` else hired.def.DisplayName
		)
	end
	self.run.folder:SetAttribute("HiredHands", table.concat(names, ", "))
	self.run.folder:SetAttribute("HiredHandCount", #self.hired)
	self.run.folder:SetAttribute("FreeHires", if self.freeHires > 0 then self.freeHires else nil)
end

-- The next paid hire is free (Night Watch reward).
function HiredHandService.GrantFreeHire(self: HiredHandService)
	self.freeHires += 1
	self:_publish()
	RunUtil.Toast(self.run, "Free hire earned: the next hand you hire works for passage.", "Good")
end

-- Revive hold multiplier from hands still on their feet (Nurse Noelle: 0.65).
function HiredHandService.ReviveMultiplier(self: HiredHandService): number
	local multiplier = 1
	for _, hired in self.hired do
		local params = hired.def.Params
		if not hired.knockedOut and params and params.ReviveMultiplier then
			multiplier *= params.ReviveMultiplier
		end
	end
	return multiplier
end

function HiredHandService.GetHand(self: HiredHandService, key: string): Hired?
	for _, hired in self.hired do
		if hired.key == key then
			return hired
		end
	end
	return nil
end

function HiredHandService._knockOut(self: HiredHandService, hired: Hired)
	hired.knockedOut = true
	hired.health = 0
	RunUtil.SetModifiers(self.run, `Hand:{hired.key}`, nil)
	if hired.npc then
		hired.npc:SetAttribute("KnockedOut", true)
	end
	self:_publish()
	RunUtil.Toast(
		self.run,
		`{hired.def.DisplayName} has been knocked out! They'll recover at the next Safe Zone.`,
		"Danger"
	)
end

-- Docking at any Safe Zone brings knocked-out hands back.
function HiredHandService.OnDock(self: HiredHandService)
	local recovered = 0
	for _, hired in self.hired do
		if hired.knockedOut then
			hired.knockedOut = false
			hired.health = Hiring.HandMaxHealth
			if hired.def.Effects then
				RunUtil.SetModifiers(self.run, `Hand:{hired.key}`, table.clone(hired.def.Effects))
			end
			if hired.npc then
				hired.npc:SetAttribute("KnockedOut", nil)
			end
			recovered += 1
		else
			hired.health = Hiring.HandMaxHealth
		end
	end
	if recovered > 0 then
		self:_publish()
		RunUtil.Toast(self.run, `Your knocked-out hands are back on their feet.`, "Good")
	end
end

-- New cars couple at the rear: move the riders to the new last car.
function HiredHandService.OnCarsChanged(self: HiredHandService)
	for index, hired in self.hired do
		self:_board(hired, index)
	end
end

-- Monsters in contact with a riding hand hurt it.
function HiredHandService._stepDamage(self: HiredHandService, dt: number)
	local run = self.run
	if not run.enemies then
		return
	end
	for _, hired in self.hired do
		local root = hired.npc and hired.npc.PrimaryPart
		if root and not hired.knockedOut then
			local attackers = #run.enemies:GetInRadius(root.Position, Hiring.HandHitRange)
			if attackers > 0 then
				hired.health -= Hiring.HandHitDamage * attackers * dt
				if hired.health <= 0 then
					self:_knockOut(hired)
				end
			end
		end
	end
end

---------------------------------------------------------------- recruit spots

-- `feet` is the ground point: NpcBuilder lifts the root to its pivot height itself (adding it again here floated
-- every recruit 3 studs up, one of the Dec 7 playtest's "floating" notes).
local function recruitNpc(def: ExpressConfig.HandDef, feet: CFrame, parent: Instance): Model
	local npc = NpcTemplates.Place(def.DisplayName, feet) or NpcBuilder.Build(npcSpec(def), feet)
	npc:SetAttribute("RecruitNpc", true)
	npc.Parent = parent
	-- Recruits talk (F) before you hire them (playtest 1: "give npcs dialogue").
	local lines = NpcDialogue.Hands[def.DisplayName]
	local root = npc.PrimaryPart
	if lines and root then
		local talk = BuildUtil.Prompt(root, "Talk", def.DisplayName, 0, Enum.KeyCode.F, 10)
		talk.Name = "TalkPrompt"
		local step = 0
		talk.Triggered:Connect(function(player: Player)
			step = step % #lines.Talk + 1
			local line = lines.Talk[step]
			RunUtil.ToastTo(player, `{def.DisplayName}: "{line}"`, "Info")
			NpcSpeech.Say(npc, line)
		end)
	end
	return npc
end

function HiredHandService._spawnWanderer(self: HiredHandService, feature: any): Instance?
	local run = self.run
	local key = feature.data.hand :: string
	local def = ExpressConfig.Hands[key]
	if not def or self:IsHired(key) then
		return nil
	end
	local model = BuildUtil.Model("WandererCamp", run.world:GetFeatureFolder())
	local position = Vector3.new(run.laneX + feature.data.x, ExpressConfig.Track.GroundY, feature.z)
	local facing = CFrame.lookAt(position, Vector3.new(run.laneX, position.Y, position.Z))
	BuildUtil.Static(
		model,
		"FirePit",
		Vector3.new(3, 0.5, 3),
		facing * CFrame.new(3, 0.25, 0),
		Palette.Stone,
		Enum.Material.Slate
	)
	local fire = BuildUtil.Static(
		model,
		"Fire",
		Vector3.new(1.2, 1.4, 1.2),
		facing * CFrame.new(3, 1, 0),
		Palette.Flare,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	BuildUtil.PointLight(fire, Palette.Warm, 2, 22)
	local sign = BuildUtil.Static(
		model,
		"HelpWanted",
		Vector3.new(5, 2.4, 0.3),
		facing * CFrame.new(-3, 3.5, 0),
		Palette.Wood,
		Enum.Material.Wood
	)
	BuildUtil.Sign(sign, "WILL WORK FOR PASSAGE", Enum.NormalId.Front, Palette.Gold)
	local npc = recruitNpc(def, facing * CFrame.new(0, 0, -1), model)
	local root = npc.PrimaryPart
	if root then
		self:Offer(root, key, math.floor(def.Cost * Hiring.WandererDiscount))
	end
	return model
end

-- Called by RareFindService when a Reindeer Stable spawns with its hand.
function HiredHandService.SpawnStableHand(self: HiredHandService, key: string, feet: CFrame, parent: Instance)
	local def = ExpressConfig.Hands[key]
	if not def or self:IsHired(key) then
		return
	end
	local npc = recruitNpc(def, feet, parent)
	local root = npc.PrimaryPart
	if root then
		self:Offer(root, key, 0)
	end
end

-- The Hiring Board stands on the workshop platform: a grounded notice board with a "crew wanted" notice per hand,
-- and the hands themselves waiting behind a table beside it, facing the line.
function HiredHandService._buildBoard(self: HiredHandService, station: any, model: Model, anchor: CFrame)
	if #station.hires == 0 then
		return
	end
	local boardCF = anchor * CFrame.new(0, 0, -80)
	local board = NoticeBoard.Build(model, boardCF, "HIRING BOARD", Palette.DeepGreen)
	board.panel.Name = "HiringBoard"
	local count = #station.hires
	for index, key in station.hires do
		local def = ExpressConfig.Hands[key]
		if def then
			NoticeBoard.Note(
				model,
				board.noteAt(index, count),
				`CREW WANTED\n{def.DisplayName}\n{def.Cost} JB`,
				math.min(2.6, 10 / count - 0.6),
				2.6
			)
		end
	end
	-- The hiring table beside the board (toward +z), long enough for every hand behind it.
	local tableLength = math.max(4, count * 2.6 + 1)
	local tableZ = 5.8 + 1.2 + tableLength / 2
	BuildUtil.Static(
		model,
		"HiringTable",
		Vector3.new(1.8, 3, tableLength),
		boardCF * CFrame.new(-1.6, 1.5, tableZ),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	for index, key in station.hires do
		local def = ExpressConfig.Hands[key]
		if def and not self:IsHired(key) then
			local spot = boardCF
				* CFrame.new(0.4, 0, tableZ + (index - (count + 1) / 2) * 2.6)
				* CFrame.Angles(0, math.pi / 2, 0) -- face the table and the line (-X)
			local npc = recruitNpc(def, spot, model)
			local root = npc.PrimaryPart
			if root then
				self:Offer(root, key, def.Cost)
			end
		end
	end
end

---------------------------------------------------------------- abilities

function HiredHandService._snipe(self: HiredHandService, hired: Hired, params: { [string]: number })
	local run = self.run
	local npc = hired.npc
	local root = npc and npc.PrimaryPart
	if not root or not run.enemies then
		return
	end
	local target = run.enemies:FindNearest(root.Position, params.Range)
	if not target then
		return
	end
	local targetRoot = target.PrimaryPart
	run.enemies:Damage(target, params.Damage, nil, "HandSnipe")
	if targetRoot then
		RunUtil.Fx(
			run,
			{ kind = "Tracer", from = root.Position + Vector3.new(0, 1.5, 0), to = targetRoot.Position }
		)
	end
end

function HiredHandService._heal(self: HiredHandService, params: { [string]: number }, dt: number)
	local run = self.run
	local front = run.train:FrontZ()
	local rear = run.train:RearZ()
	for player in run.players do
		local root = RunUtil.GetRoot(player)
		if root and RunUtil.IsUp(run, player) then
			local z = root.Position.Z
			local dz = if z > front then z - front elseif z < rear then rear - z else 0
			local dx = math.abs(root.Position.X - run.laneX)
			if math.sqrt(dz * dz + dx * dx) <= params.Radius then
				CrewService.Heal(run, player, params.PerSecond * dt)
			end
		end
	end
end

function HiredHandService._repair(self: HiredHandService, params: { [string]: number }, dt: number)
	local train = self.run.train
	local worst, worstShare = nil, 1
	for _, car in train:GetCars() do
		local maxHealth = (car:GetAttribute("MaxHealth") :: number?) or 0
		local health = (car:GetAttribute("Health") :: number?) or 0
		if maxHealth > 0 and health / maxHealth < worstShare then
			worst, worstShare = car, health / maxHealth
		end
	end
	if worst then
		train:HealCar(worst, params.PerSecond * dt)
	end
end

function HiredHandService._scout(self: HiredHandService, hired: Hired, params: { [string]: number })
	local run = self.run
	local front = run.train:FrontZ()
	for index, placement in run.route.placements do
		if
			not self.scouted[index]
			and placement.category ~= "Quiet"
			and placement.category ~= "Stop"
			and placement.z > front
			and placement.z <= front + params.Ahead
		then
			self.scouted[index] = true
			local name = RouteGenerator.DisplayName(placement.kind)
			local km = string.format("%.1f", placement.z / 1000)
			local rare = placement.category == "Rare" or placement.category == "Vault"
			RunUtil.Toast(
				run,
				`{hired.def.DisplayName}: "{if rare then "Something special" else "Spotted"} ahead: {name} at {km} km."`,
				if rare or placement.category == "Blockade" then "Warning" else "Tip"
			)
			return -- one call-out per step keeps the toasts readable
		end
	end
end

-- Quartermaster Bertie hears about rare finds well before anyone can see them.
function HiredHandService._rumour(self: HiredHandService, hired: Hired, params: { [string]: number })
	local run = self.run
	local front = run.train:FrontZ()
	for index, placement in run.route.placements do
		if
			not self.rumoured[index]
			and (placement.category == "Rare" or placement.category == "Vault")
			and placement.z > front
			and placement.z <= front + params.Ahead
		then
			self.rumoured[index] = true
			RunUtil.Toast(
				run,
				`{hired.def.DisplayName}: "Word is there's a {RouteGenerator.DisplayName(placement.kind)} near {string.format(
					"%.1f",
					placement.z / 1000
				)} km."`,
				"Warning"
			)
			return
		end
	end
end

function HiredHandService._stoke(self: HiredHandService, params: { [string]: number })
	local run = self.run
	local mouth = run.train:GetFurnaceMouth()
	if not mouth or run.train.fuel >= ExpressConfig.Fuel.Max - 5 then
		return
	end
	for _, item in run.itemsFolder:GetChildren() do
		if
			item:IsA("BasePart")
			and item:GetAttribute("HeldBy") == 0
			and (item.Position - mouth.Position).Magnitude <= params.Radius
		then
			local fuel = item:GetAttribute("FuelValue")
			local isQuestItem = item:GetAttribute("QuestItem") ~= nil
			if
				type(fuel) == "number"
				and fuel > 0
				and not isQuestItem
				and (item:GetAttribute("SellValue") or 0) < 40
			then
				ItemDragService.Burn(run, item, nil)
				return -- one item per interval
			end
		end
	end
end

function HiredHandService.Step(self: HiredHandService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	self:_stepDamage(dt)
	for _, hired in self.hired do
		if hired.knockedOut then
			continue
		end
		local ability = hired.def.Ability
		local params: { [string]: number } = hired.def.Params or {}
		if ability == "Heal" then
			self:_heal(params, dt)
		elseif ability == "Repair" then
			self:_repair(params, dt)
		elseif ability then
			hired.clock += dt
			local interval = params.Interval or 1
			if hired.clock >= interval then
				hired.clock = 0
				if ability == "Snipe" then
					self:_snipe(hired, params)
				elseif ability == "Scout" then
					self:_scout(hired, params)
				elseif ability == "Stoke" then
					self:_stoke(params)
				elseif ability == "Rumour" then
					self:_rumour(hired, params)
				end
			end
		end
	end
end

function HiredHandService.Destroy(self: HiredHandService)
	for _, hired in self.hired do
		RunUtil.SetModifiers(self.run, `Hand:{hired.key}`, nil)
		if hired.npc then
			hired.npc:Destroy()
		end
	end
	table.clear(self.hired)
	table.clear(self.order)
	table.clear(self.recruits)
	table.clear(self.lastHire)
	table.clear(self.rumoured)
end

return HiredHandService
