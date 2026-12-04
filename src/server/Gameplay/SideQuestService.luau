--!strict
-- In-run Side Quests (ExpressConfig.SideQuests): short jobs that pay Jingle Bucks, Ornaments and supplies.
-- Separate from Core's daily quests (src/shared/Contracts/QuestConfig.luau), which track across runs.
--
-- Where they come from: each station's Quest Board offers two the first time it is built, and a Job Post by
-- the line (a RouteGenerator slot) offers one. Up to MaxActive at once. Most target the NEXT station:
--   * Courier     carry a Mail Sack to the next station (fails if it is burned, lost or left behind)
--   * Fragile Express  the same with a Fragile Parcel, for a bigger reward
--   * House Calls deliver presents to N houses before the next station
--   * Silent Night deliver N presents before the next station without a night owl catching anyone
--   * Bounty      defeat N of one enemy before the next station
--   * Rescue      deliver N passengers at the next station
--   * Salvage     have N Gift Crates aboard (or on the platform) when docking at the next station; they're taken
--   * Scout       get a crew member to a named place ahead
--   * NightWatch  get through the next night with nobody downed (also pays a free Hired Hand)
-- Rewards scale with the leg's Danger.Reward and the difficulty payout.
--
-- Run folder attribute `SideQuests`: one line per active quest ("Title: text [progress/target]"), for the HUD.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local NpcBuilder = require(script.Parent.NpcBuilder)
local RouteGenerator = require(script.Parent.Parent.World.RouteGenerator)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette
local Config = ExpressConfig.SideQuests

local SideQuestService = {}
SideQuestService.__index = SideQuestService

export type Quest = {
	id: string,
	kind: string,
	title: string,
	text: string,
	station: number?, -- target station index
	count: number,
	progress: number,
	enemy: string?,
	place: Vector3?, -- Scout target (world position once known)
	placeZ: number?,
	placeKind: string?,
	item: BasePart?, -- Courier
	baseline: number,
	spoiledBaseline: number,
	houseSnapshot: { [string]: number },
	leftBehindFor: number,
	nightStarted: boolean,
	bucks: number,
	ornaments: number,
	items: { string },
	state: string, -- "Active" | "Done" | "Failed"
}

type Offer = { kind: string, legIndex: number, rng: Random }

type Fields = {
	run: RunUtil.Run,
	active: { Quest },
	completed: number,
	failed: number,
	counter: number,
	boardsOffered: { [number]: boolean },
	prompts: { ProximityPrompt },
	unsubscribeNight: (() -> ())?,
	lastAccept: { [Player]: number },
}

export type SideQuestService = typeof(setmetatable({} :: Fields, SideQuestService))

local KINDS = {
	"Courier",
	"FragileExpress",
	"Bounty",
	"Rescue",
	"Salvage",
	"Scout",
	"NightWatch",
	"HouseCalls",
	"SilentNight",
}

-- Quests whose cargo item is spawned on accept and must reach the target station (Courier, Fragile Express).
local function cargoOf(kind: string): string?
	local def = Config.Types[kind]
	return def and def.Item
end

function SideQuestService.new(run: RunUtil.Run): SideQuestService
	local self = setmetatable(
		{
			run = run,
			active = {},
			completed = 0,
			failed = 0,
			counter = 0,
			boardsOffered = {},
			prompts = {},
			unsubscribeNight = nil,
			lastAccept = {},
		} :: Fields,
		SideQuestService
	)

	local world = run.world
	for _, placement in RouteGenerator.Filter(run.route, "JobPost", true) do
		local x = placement.side * 20
		for attempt = 0, 5 do
			local z = placement.z + attempt * ExpressConfig.Route.SlotShift
			local fp = { xMin = x - 8, xMax = x + 8, zMin = z - 8, zMax = z + 8 }
			if world:IsAreaFree(fp.xMin, fp.xMax, fp.zMin, fp.zMax, 6) then
				world:AddFeature("JobPost", z, placement.side, { x = x, leg = placement.leg }, fp)
				break
			end
		end
	end
	world:RegisterHandler("JobPost", {
		Spawn = function(feature)
			return self:_spawnJobPost(feature)
		end,
	})
	if run.safeZones then
		run.safeZones:OnStationBuilt(function(station, model, anchor)
			self:_buildBoard(station, model, anchor)
		end)
		run.safeZones:OnDocked(function(station, _firstVisit)
			self:_onDocked(station)
		end)
	end
	if run.enemies then
		local previous = run.enemies.OnEnemyKilled
		run.enemies.OnEnemyKilled = function(enemy, killer)
			if previous then
				previous(enemy, killer)
			end
			self:_onKill(enemy.kind)
		end
	end
	if run.dayNight then
		self.unsubscribeNight = run.dayNight:OnPhaseChanged(function(isNight: boolean)
			self:_onPhase(isNight)
		end)
	end
	return self
end

---------------------------------------------------------------- helpers

-- The first station still ahead of `z` (index), or nil past the last one.
function SideQuestService._nextStationAfter(self: SideQuestService, z: number): number?
	for index, station in self.run.route.stations do
		if station.z > z + 50 then
			return index
		end
	end
	return nil
end

local function fill(text: string, values: { [string]: string }): string
	return (string.gsub(text, "{(%w+)}", function(key: string): string
		return values[key] or key
	end))
end

function SideQuestService._publish(self: SideQuestService)
	local lines = {}
	for _, quest in self.active do
		local tail = if quest.count > 1
			then ` [{math.min(quest.progress, quest.count)}/{quest.count}]`
			else ""
		table.insert(lines, `{quest.title}: {quest.text}{tail}`)
	end
	self.run.folder:SetAttribute("SideQuests", table.concat(lines, "\n"))
	self.run.folder:SetAttribute("SideQuestsCompleted", self.completed)
end

-- Builds a quest of `kind` for the stretch starting at `z`. Returns nil if it does not fit here.
function SideQuestService._make(self: SideQuestService, kind: string, z: number, rng: Random): Quest?
	local run = self.run
	local def = Config.Types[kind]
	if not def then
		return nil
	end
	local stationIndex = self:_nextStationAfter(z)
	local stationName = if stationIndex then run.route.stations[stationIndex].name else nil
	local needsStation = kind ~= "Scout" and kind ~= "NightWatch"
	if needsStation and not stationIndex then
		return nil
	end
	if (kind == "HouseCalls" or kind == "SilentNight") and not run.houses then
		return nil
	end
	local count = if def.Count then rng:NextInteger(def.Count[1], def.Count[2]) else 1
	local values: { [string]: string } = { station = stationName or "the Sanctuary", count = tostring(count) }
	local quest: Quest = {
		id = "",
		kind = kind,
		title = def.Title,
		text = "",
		station = if needsStation then stationIndex else nil,
		count = count,
		progress = 0,
		enemy = nil,
		place = nil,
		placeZ = nil,
		placeKind = nil,
		item = nil,
		baseline = 0,
		spoiledBaseline = 0,
		houseSnapshot = {},
		leftBehindFor = 0,
		nightStarted = false,
		bucks = 0,
		ornaments = 0,
		items = table.clone(def.Items or {}),
		state = "Active",
	}
	if kind == "Bounty" then
		local roster = RouteGenerator.VariantAt(run.route, z).Enemies.Day
		quest.enemy = RunUtil.WeightedPick(rng, roster) or "ElfZombie"
		values.enemy = ExpressConfig.Enemies[quest.enemy :: string].DisplayName .. "s"
	elseif kind == "Scout" then
		for _, placement in run.route.placements do
			local category = placement.category
			if
				(category == "Loot" or category == "Rare")
				and placement.z > z + 400
				and placement.z < z + 3500
			then
				quest.placeZ = placement.z
				quest.placeKind = placement.kind
				values.place = RouteGenerator.DisplayName(placement.kind)
				values.km = string.format("%.1f", placement.z / 1000)
				break
			end
		end
		if not quest.placeZ then
			return nil
		end
	end
	quest.text = fill(def.Text, values)
	local scale = RouteGenerator.LegAt(run.route, z).Danger.Reward
	quest.bucks = math.floor(def.Bucks * scale)
	quest.ornaments = math.floor(def.Ornaments * scale)
	return quest
end

---------------------------------------------------------------- offers

function SideQuestService._offerPrompt(self: SideQuestService, parent: BasePart, quest: Quest)
	local prompt = BuildUtil.Prompt(
		parent,
		`Take job: {quest.title}`,
		`{quest.text} (+{quest.bucks} JB, +{quest.ornaments} Ornaments)`,
		0.4,
		Enum.KeyCode.E,
		12
	)
	prompt.Name = "QuestPrompt"
	table.insert(self.prompts, prompt)
	prompt.Triggered:Connect(function(player: Player)
		if self:Accept(player, quest) then
			prompt:Destroy()
		end
	end)
end

function SideQuestService._buildBoard(self: SideQuestService, station: any, model: Model, anchor: CFrame)
	local run = self.run
	local boardCF = anchor * CFrame.new(0, 0, 100)
	local board = BuildUtil.Static(
		model,
		"QuestBoard",
		Vector3.new(10, 5, 0.5),
		boardCF * CFrame.new(0, 4.5, 0) * CFrame.Angles(0, -math.pi / 2, 0),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	BuildUtil.Sign(
		board,
		if station.isSanctuary then "QUEST BOARD · ROUTE COMPLETE" else "QUEST BOARD",
		Enum.NormalId.Back,
		Palette.Gold
	)
	for _, side in { -1, 1 } do
		BuildUtil.Static(
			model,
			"BoardPost",
			Vector3.new(0.6, 2, 0.6),
			boardCF * CFrame.new(0, 1, side * 4),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	if station.isSanctuary or self.boardsOffered[station.index] then
		return
	end
	self.boardsOffered[station.index] = true
	local rng = Random.new(run.seed + 7000 + station.index)
	local kinds = table.clone(KINDS)
	local offered = 0
	while offered < Config.OffersPerBoard and #kinds > 0 do
		local kind = table.remove(kinds, rng:NextInteger(1, #kinds)) :: string
		local quest = self:_make(kind, station.z, rng)
		if quest then
			offered += 1
			local note = BuildUtil.Static(
				model,
				"QuestNote",
				Vector3.new(0.3, 2.4, 3.6),
				boardCF * CFrame.new(-0.4, 4.5, (offered - 1.5) * 4.4),
				Palette.Snow,
				Enum.Material.SmoothPlastic,
				{ CanCollide = false }
			)
			self:_offerPrompt(note, quest)
		end
	end
end

function SideQuestService._spawnJobPost(self: SideQuestService, feature: any): Instance?
	local run = self.run
	local model = BuildUtil.Model("JobPost", run.world:GetFeatureFolder())
	local position = Vector3.new(run.laneX + feature.data.x, ExpressConfig.Track.GroundY, feature.z)
	local facing = CFrame.lookAt(position, Vector3.new(run.laneX, position.Y, position.Z))
	BuildUtil.Static(
		model,
		"Post",
		Vector3.new(0.6, 6, 0.6),
		facing * CFrame.new(3, 3, 0),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	local sign = BuildUtil.Static(
		model,
		"JobSign",
		Vector3.new(4, 2.5, 0.3),
		facing * CFrame.new(3, 5, -0.4),
		Palette.Gold,
		Enum.Material.Wood
	)
	BuildUtil.Sign(sign, "JOB!", Enum.NormalId.Front, Palette.DeepRed)
	local lamp = BuildUtil.Static(
		model,
		"Lamp",
		Vector3.new(0.8, 0.8, 0.8),
		facing * CFrame.new(3, 6.6, 0),
		Palette.Warm,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	BuildUtil.PointLight(lamp, Palette.Warm, 1.5, 18)
	local giver = NpcBuilder.Build({
		name = "Job Giver",
		scale = 1,
		skin = Palette.Skin,
		shirt = Color3.fromRGB(90, 70, 50),
		pants = Color3.fromRGB(50, 40, 30),
		hat = "Beanie",
		hatColor = Palette.Red,
		humanoid = false,
		displayName = "Stranded Foreman",
	}, facing * CFrame.new(0, NpcBuilder.PivotHeight(1), -1))
	giver.Parent = model
	local rng = Random.new(run.seed + math.floor(feature.z))
	local kinds = table.clone(KINDS)
	while #kinds > 0 do
		local quest = self:_make(table.remove(kinds, rng:NextInteger(1, #kinds)) :: string, feature.z, rng)
		if quest and giver.PrimaryPart then
			self:_offerPrompt(giver.PrimaryPart, quest)
			break
		end
	end
	return model
end

function SideQuestService.Accept(self: SideQuestService, player: Player, quest: Quest): boolean
	local run = self.run
	if run.ended or RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player) then
		return false
	end
	local now = os.clock()
	if now - (self.lastAccept[player] or -math.huge) < 0.6 then
		return false
	end
	self.lastAccept[player] = now
	if #self.active >= Config.MaxActive then
		RunUtil.ToastTo(player, `You already have {Config.MaxActive} side quests going.`, "Warning")
		return false
	end
	if quest.station and quest.station <= self:_currentStationFloor() then
		RunUtil.ToastTo(player, "Too late for that job now.", "Warning")
		return false
	end
	self.counter += 1
	quest.id = `SQ{self.counter}`
	if quest.kind == "Rescue" then
		quest.baseline = run.kidsRescued
	elseif quest.kind == "HouseCalls" then
		for _, house in run.houses:GetHouses() do
			quest.houseSnapshot[house.id] = house.delivered
		end
	elseif quest.kind == "SilentNight" then
		quest.baseline = run.presentsDelivered
		quest.spoiledBaseline = run.housesSpoiled
	elseif cargoOf(quest.kind) then
		local root = RunUtil.GetRoot(player)
		local at = if root
			then root.CFrame * CFrame.new(0, 1, -3)
			else CFrame.new(run.laneX, 4, run.train:FrontZ())
		local item = ItemFactory.Spawn(run, cargoOf(quest.kind) :: string, CFrame.new(at.Position))
		if item then
			item:SetAttribute("QuestItem", quest.id)
			quest.item = item
		end
	elseif quest.kind == "NightWatch" and run.dayNight and run.dayNight:IsNight() then
		quest.text ..= " (starting at the next nightfall)"
	end
	table.insert(self.active, quest)
	self:_publish()
	RunUtil.Toast(run, `{player.DisplayName} took a job — {quest.title}: {quest.text}`, "Info")
	return true
end

-- Index of the last station the train has passed (0 before the first).
function SideQuestService._currentStationFloor(self: SideQuestService): number
	local front = self.run.train:FrontZ()
	local floor = 0
	for index, station in self.run.route.stations do
		if station.z + ExpressConfig.SafeZones.StationHalfLength < front then
			floor = index
		end
	end
	return floor
end

---------------------------------------------------------------- progress

function SideQuestService._finish(self: SideQuestService, quest: Quest, success: boolean, reason: string?)
	local run = self.run
	if quest.state ~= "Active" then
		return
	end
	quest.state = if success then "Done" else "Failed"
	local index = table.find(self.active, quest)
	if index then
		table.remove(self.active, index)
	end
	if quest.item and quest.item.Parent then
		quest.item:Destroy()
	end
	if success then
		self.completed += 1
		local bucks = RunUtil.Payout(run, quest.bucks)
		RunUtil.AddBucks(run, bucks)
		RunUtil.AddOrnaments(run, RunUtil.Payout(run, quest.ornaments))
		local origin = CFrame.new(run.laneX, 5, run.train:FrontZ() - 30)
		for offset, itemId in quest.items do
			ItemFactory.Spawn(run, itemId, origin * CFrame.new(0, 0, -offset * 3))
		end
		RunUtil.Toast(run, `Side quest complete — {quest.title}! +{bucks} Jingle Bucks.`, "Good")
		local def = Config.Types[quest.kind]
		if def and def.FreeHire and run.hands then
			run.hands:GrantFreeHire()
		end
	else
		self.failed += 1
		RunUtil.Toast(
			run,
			`Side quest failed — {quest.title}{if reason then `: {reason}` else "."}`,
			"Warning"
		)
	end
	self:_publish()
end

function SideQuestService._onKill(self: SideQuestService, kind: string)
	for _, quest in table.clone(self.active) do
		if quest.kind == "Bounty" and quest.enemy == kind then
			quest.progress += 1
			if quest.progress >= quest.count then
				self:_finish(quest, true)
			else
				self:_publish()
			end
		end
	end
end

function SideQuestService._onPhase(self: SideQuestService, isNight: boolean)
	for _, quest in table.clone(self.active) do
		if quest.kind == "NightWatch" then
			if isNight then
				quest.nightStarted = true
			elseif quest.nightStarted then
				self:_finish(quest, true)
			end
		end
	end
end

-- True if `part` is aboard the train or near the docked station's platform.
local function nearTrainOrPlatform(run: RunUtil.Run, part: BasePart, station: any): boolean
	if run.train:GetCarAtPosition(part.Position, 1) then
		return true
	end
	return (part.Position - station.spawnCFrame.Position).Magnitude <= 160
end

function SideQuestService._onDocked(self: SideQuestService, station: any)
	local run = self.run
	for _, quest in table.clone(self.active) do
		if quest.station == station.index then
			if cargoOf(quest.kind) then
				local item = quest.item
				if item and item.Parent and nearTrainOrPlatform(run, item, station) then
					self:_finish(quest, true)
				else
					local name = ExpressConfig.Items[cargoOf(quest.kind) :: string].DisplayName
					self:_finish(quest, false, `the {name} never arrived`)
				end
			elseif quest.kind == "HouseCalls" or quest.kind == "SilentNight" then
				self:_finish(quest, false, `only {quest.progress} of {quest.count} delivered in time`)
			elseif quest.kind == "Rescue" then
				quest.progress = run.kidsRescued - quest.baseline
				if quest.progress >= quest.count then
					self:_finish(quest, true)
				end
				-- Passengers are delivered while docked; Step re-checks until the train leaves.
			elseif quest.kind == "Salvage" then
				local crates = {}
				for _, item in run.itemsFolder:GetChildren() do
					if
						item:IsA("BasePart")
						and item:GetAttribute("ItemId") == "GiftCrate"
						and nearTrainOrPlatform(run, item, station)
					then
						table.insert(crates, item)
					end
				end
				if #crates >= quest.count then
					for index = 1, quest.count do
						crates[index]:Destroy()
					end
					self:_finish(quest, true)
				else
					self:_finish(quest, false, `only {#crates} of {quest.count} Gift Crates made it`)
				end
			elseif quest.kind == "Bounty" then
				self:_finish(quest, false, "the bounty ran out at the station")
			end
		elseif quest.station and quest.station < station.index then
			self:_finish(quest, false, "the train passed the station")
		end
	end
end

-- Distance from a point to the train (0 when beside it).
local function distanceToTrain(run: RunUtil.Run, position: Vector3): number
	local front, rear = run.train:FrontZ(), run.train:RearZ()
	local z = position.Z
	local dz = if z > front then z - front elseif z < rear then rear - z else 0
	local dx = position.X - run.laneX
	return math.sqrt(dx * dx + dz * dz)
end

function SideQuestService.Step(self: SideQuestService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	local docked = run.safeZones and run.safeZones:GetDockedStation()
	for _, quest in table.clone(self.active) do
		local cargo = cargoOf(quest.kind)
		if cargo then
			local item = quest.item
			local name = ExpressConfig.Items[cargo].DisplayName
			if not item or not item.Parent then
				self:_finish(quest, false, `the {name} was lost`)
			elseif not docked and distanceToTrain(run, item.Position) > Config.ParcelLeftBehindDistance then
				quest.leftBehindFor += dt
				if quest.leftBehindFor >= Config.ParcelLeftBehindSeconds then
					self:_finish(quest, false, `the {name} was left behind`)
				end
			else
				quest.leftBehindFor = 0
			end
		elseif quest.kind == "HouseCalls" then
			local count = 0
			for _, house in run.houses:GetHouses() do
				if house.delivered > (quest.houseSnapshot[house.id] or 0) then
					count += 1
				end
			end
			if count ~= quest.progress then
				quest.progress = count
				self:_publish()
			end
			if count >= quest.count then
				self:_finish(quest, true)
			end
		elseif quest.kind == "SilentNight" then
			if run.housesSpoiled > quest.spoiledBaseline then
				self:_finish(quest, false, "a night owl caught the crew")
			else
				local count = run.presentsDelivered - quest.baseline
				if count ~= quest.progress then
					quest.progress = count
					self:_publish()
				end
				if count >= quest.count then
					self:_finish(quest, true)
				end
			end
		elseif quest.kind == "Rescue" then
			quest.progress = run.kidsRescued - quest.baseline
			if quest.progress >= quest.count then
				self:_finish(quest, true)
			elseif not docked and quest.station and self:_currentStationFloor() >= quest.station then
				self:_finish(quest, false, "not enough passengers delivered")
			end
		elseif quest.kind == "NightWatch" and quest.nightStarted then
			for _, state in run.players do
				if state.state ~= "Up" then
					self:_finish(quest, false, "someone went down")
					break
				end
			end
		elseif quest.kind == "Scout" and quest.placeZ then
			if not quest.place then
				for _, feature in run.world:GetFeatures("Poi") do
					if feature.data.kind == quest.placeKind and math.abs(feature.z - quest.placeZ) < 400 then
						quest.place = Vector3.new(run.laneX + feature.data.offsetX, 0, feature.z)
					end
				end
			end
			local place = quest.place
			if place then
				for player in run.players do
					local root = RunUtil.GetRoot(player)
					if root and RunUtil.IsUp(run, player) and (root.Position - place).Magnitude <= 30 then
						self:_finish(quest, true)
						break
					end
				end
			end
			if quest.state == "Active" and run.train:FrontZ() > (quest.placeZ :: number) + 2000 then
				self:_finish(quest, false, "the train left it far behind")
			end
		end
	end
end

function SideQuestService.GetActive(self: SideQuestService): { Quest }
	return table.clone(self.active)
end

function SideQuestService.Destroy(self: SideQuestService)
	if self.unsubscribeNight then
		self.unsubscribeNight()
		self.unsubscribeNight = nil
	end
	for _, prompt in self.prompts do
		prompt:Destroy()
	end
	table.clear(self.prompts)
	table.clear(self.active)
	table.clear(self.lastAccept)
end

return SideQuestService
