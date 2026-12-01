--!strict
-- In-run Side Quests (separate from the lodge's daily quests). Every station has a Quest Board offering one quest
-- rolled for that run; the crew holds one quest at a time. Most quests are "before the next station" and are judged
-- when the train docks there. State is published on the run folder for the HUD:
--   QuestName, QuestText, QuestProgress, QuestGoal, QuestState ("Active" | "Done" | "Failed").
-- Types, goals and rewards: ExpeditionConfig.SideQuests.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpeditionConfig = require(script.Parent.ExpeditionConfig)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette
local QuestConfig = ExpeditionConfig.SideQuests

local SideQuestService = {}
SideQuestService.__index = SideQuestService

export type Quest = {
	kind: string,
	def: ExpeditionConfig.QuestDef,
	fromStation: number,
	toStation: number,
	toName: string,
	text: string,
	progress: number,
	state: string, -- "Active" | "Done" | "Failed"
	baseKills: number,
	baseDelivered: number,
	baseSpoiled: number,
	baseRescued: number,
	houseSnapshot: { [string]: number },
	nightSeen: boolean,
	breached: boolean,
	parcel: BasePart?,
	parcelAwaySince: number?,
}

type Fields = {
	run: RunUtil.Run,
	offers: { [number]: string }, -- station index -> quest kind
	taken: { [number]: boolean },
	active: Quest?,
	completed: number,
	lastDocked: number?,
	clock: number,
	unsubscribeNight: (() -> ())?,
}

export type SideQuestService = typeof(setmetatable({} :: Fields, SideQuestService))

local function stationName(index: number): string
	local station = ExpressConfig.SafeZones.Stations[index]
	return if station then station.Name else ExpressConfig.SafeZones.SanctuaryName
end

function SideQuestService.new(run: RunUtil.Run): SideQuestService
	local self = setmetatable(
		{
			run = run,
			offers = {},
			taken = {},
			active = nil,
			completed = 0,
			lastDocked = nil,
			clock = 0,
			unsubscribeNight = nil,
		} :: Fields,
		SideQuestService
	)
	local rng = Random.new(run.seed + 401)
	local kinds = {}
	for kind in QuestConfig.Types do
		table.insert(kinds, kind)
	end
	table.sort(kinds)
	local last = ""
	if run.safeZones then
		for _, station in run.safeZones:GetStations() do
			if not station.isSanctuary then
				local kind = kinds[rng:NextInteger(1, #kinds)]
				if kind == last then
					kind = kinds[(table.find(kinds, kind) :: number) % #kinds + 1]
				end
				self.offers[station.index] = kind
				last = kind
			end
		end
	end
	if run.dayNight then
		self.unsubscribeNight = run.dayNight:OnPhaseChanged(function(isNight: boolean)
			self:_onPhase(isNight)
		end)
	end
	return self
end

function SideQuestService.GetOffer(self: SideQuestService, stationIndex: number): string?
	return self.offers[stationIndex]
end

function SideQuestService.GetActive(self: SideQuestService): Quest?
	return self.active
end

function SideQuestService._publish(self: SideQuestService)
	local folder = self.run.folder
	local quest = self.active
	folder:SetAttribute("QuestName", if quest then quest.def.DisplayName else nil)
	folder:SetAttribute("QuestText", if quest then quest.text else nil)
	folder:SetAttribute("QuestProgress", if quest then quest.progress else nil)
	folder:SetAttribute("QuestGoal", if quest then quest.def.Goal else nil)
	folder:SetAttribute("QuestState", if quest then quest.state else nil)
end

function SideQuestService.Accept(self: SideQuestService, player: Player?, stationIndex: number): boolean
	local run = self.run
	local kind = self.offers[stationIndex]
	if run.ended or not kind or self.taken[stationIndex] then
		return false
	end
	if self.active and self.active.state == "Active" then
		if player then
			RunUtil.ToastTo(player, `Finish "{self.active.def.DisplayName}" first.`, "Warning")
		end
		return false
	end
	local def = QuestConfig.Types[kind]
	local toStation = stationIndex + 1
	local toName = stationName(toStation)
	local quest: Quest = {
		kind = kind,
		def = def,
		fromStation = stationIndex,
		toStation = toStation,
		toName = toName,
		text = (string.gsub(string.gsub(def.Description, "{goal}", tostring(def.Goal)), "{station}", toName)),
		progress = 0,
		state = "Active",
		baseKills = run.enemiesKilled,
		baseDelivered = run.presentsDelivered,
		baseSpoiled = run.housesSpoiled,
		baseRescued = run.kidsRescued,
		houseSnapshot = {},
		nightSeen = false,
		breached = false,
		parcel = nil,
		parcelAwaySince = nil,
	}
	if run.houses then
		for _, house in run.houses:GetHouses() do
			quest.houseSnapshot[house.id] = house.delivered
		end
	end
	if kind == "FragileExpress" then
		local station = run.safeZones and run.safeZones:GetStations()[stationIndex]
		local at = if station
			then station.spawnCFrame * CFrame.new(0, 2, 8)
			else CFrame.new(run.laneX, 6, run.train:FrontZ())
		local parcel = ItemFactory.Spawn(run, "FragileParcel", at)
		if not parcel then
			return false
		end
		quest.parcel = parcel
	end
	self.taken[stationIndex] = true
	self.active = quest
	self:_publish()
	RunUtil.Toast(run, `Side quest: {def.DisplayName}. {quest.text}`, "Tip")
	return true
end

function SideQuestService._finish(self: SideQuestService, quest: Quest, success: boolean, why: string?)
	local run = self.run
	if quest.state ~= "Active" then
		return
	end
	quest.state = if success then "Done" else "Failed"
	if success then
		self.completed += 1
		local bucks = RunUtil.Payout(run, quest.def.RewardBucks)
		local ornaments = RunUtil.Payout(run, quest.def.RewardOrnaments)
		RunUtil.AddBucks(run, bucks)
		RunUtil.AddOrnaments(run, ornaments)
		RunUtil.Toast(
			run,
			`Quest complete: {quest.def.DisplayName}! +{bucks} JB, +{ornaments} Ornaments`,
			"Good"
		)
		if quest.def.FreeHire and run.hands then
			run.hands:GrantFreeHire()
		end
		if quest.parcel and quest.parcel.Parent then
			quest.parcel:Destroy()
		end
	else
		RunUtil.Toast(
			run,
			`Quest failed: {quest.def.DisplayName}{if why then ` ({why})` else ""}.`,
			"Warning"
		)
	end
	run.folder:SetAttribute("QuestsCompleted", self.completed)
	self:_publish()
	-- Clear the tracker a moment later so the result is readable.
	task.delay(6, function()
		if self.active == quest then
			self.active = nil
			self:_publish()
		end
	end)
end

function SideQuestService._onPhase(self: SideQuestService, isNight: boolean)
	local quest = self.active
	if not quest or quest.state ~= "Active" or quest.kind ~= "NightWatch" then
		return
	end
	if isNight then
		quest.nightSeen = true
	elseif quest.nightSeen then
		quest.progress = 1
		self:_finish(quest, not quest.breached, "a car was breached")
	end
end

function SideQuestService._measure(self: SideQuestService, quest: Quest): number
	local run = self.run
	local kind = quest.kind
	if kind == "MonsterBounty" then
		return run.enemiesKilled - quest.baseKills
	elseif kind == "HouseCalls" then
		local count = 0
		if run.houses then
			for _, house in run.houses:GetHouses() do
				if house.delivered > (quest.houseSnapshot[house.id] or 0) then
					count += 1
				end
			end
		end
		return count
	elseif kind == "SilentNight" then
		return run.presentsDelivered - quest.baseDelivered
	elseif kind == "GoodSamaritan" then
		return run.kidsRescued - quest.baseRescued
	end
	return quest.progress
end

-- Called when the train docks at a station: "before the next station" quests are judged here.
function SideQuestService.OnDock(self: SideQuestService, stationIndex: number)
	local quest = self.active
	if not quest or quest.state ~= "Active" or stationIndex < quest.toStation then
		return
	end
	if quest.kind == "NightWatch" then
		return -- judged at dawn, wherever the train is
	end
	if quest.kind == "FragileExpress" then
		quest.progress = if quest.parcel and quest.parcel.Parent then 1 else 0
	else
		quest.progress = self:_measure(quest)
	end
	self:_finish(quest, quest.progress >= quest.def.Goal, `not done by {quest.toName}`)
end

function SideQuestService.Step(self: SideQuestService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	self.clock += dt
	-- Dock detection without touching the station code.
	local docked = run.safeZones and run.safeZones:GetDockedStation()
	local dockedIndex = if docked then docked.index else nil
	if dockedIndex ~= self.lastDocked then
		self.lastDocked = dockedIndex
		if dockedIndex then
			self:OnDock(dockedIndex)
			if run.hands then
				run.hands:OnDock()
			end
		end
	end

	local quest = self.active
	if not quest or quest.state ~= "Active" then
		return
	end
	if quest.kind == "NightWatch" then
		if run.dayNight and run.dayNight:IsNight() then
			quest.nightSeen = true
			for _, car in run.train:GetCars() do
				if run.train:IsBreached(car) then
					quest.breached = true
				end
			end
			if quest.breached then
				self:_finish(quest, false, "a car was breached")
				return
			end
		end
	elseif quest.kind == "FragileExpress" then
		local parcel = quest.parcel
		if not parcel or not parcel.Parent then
			self:_finish(quest, false, "the parcel was lost")
			return
		end
		local nearest = math.abs(parcel.Position.Z - run.train:FrontZ())
		nearest = math.min(nearest, math.abs(parcel.Position.Z - run.train:RearZ()))
		if nearest > QuestConfig.ParcelLeftBehindDistance then
			quest.parcelAwaySince = quest.parcelAwaySince or self.clock
			if self.clock - (quest.parcelAwaySince :: number) >= QuestConfig.ParcelLeftBehindSeconds then
				self:_finish(quest, false, "the parcel was left behind")
				return
			end
		else
			quest.parcelAwaySince = nil
		end
	else
		local progress = math.max(0, self:_measure(quest))
		if progress ~= quest.progress then
			quest.progress = progress
			self:_publish()
		end
		if quest.kind == "SilentNight" and run.housesSpoiled > quest.baseSpoiled then
			self:_finish(quest, false, "a night owl caught the crew")
			return
		end
		if progress >= quest.def.Goal then
			self:_finish(quest, true, nil)
		end
	end
end

function SideQuestService.Destroy(self: SideQuestService)
	if self.unsubscribeNight then
		self.unsubscribeNight()
		self.unsubscribeNight = nil
	end
	self.active = nil
end

-- Builds the Quest Board and Hired Hand Post beside a station platform (registered as their own streamed feature so
-- the station code itself stays untouched).
function SideQuestService.RegisterStationFixtures(run: RunUtil.Run)
	if not run.safeZones then
		return
	end
	for _, station in run.safeZones:GetStations() do
		if not station.isSanctuary then
			local z = station.z
			run.world:AddFeature("StationFixtures", z - 105, 1, { stationIndex = station.index }, {
				xMin = 18,
				xMax = 30,
				zMin = z - 130,
				zMax = z - 80,
			})
		end
	end
	run.world:RegisterHandler("StationFixtures", {
		Spawn = function(feature)
			return SideQuestService._buildFixtures(run, feature.data.stationIndex, feature.z)
		end,
	})
end

local PLATFORM_TOP = 3.9

function SideQuestService._buildFixtures(run: RunUtil.Run, stationIndex: number, z: number): Instance
	local model = BuildUtil.Model(`StationFixtures_{stationIndex}`, run.world:GetFeatureFolder())
	local x = run.laneX + 24
	-- Quest Board.
	local board = BuildUtil.Static(
		model,
		"QuestBoard",
		Vector3.new(0.6, 6, 8),
		CFrame.new(x + 2, PLATFORM_TOP + 4, z - 15),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	board:SetAttribute("Placeholder", true)
	BuildUtil.Sign(board, "QUEST BOARD", Enum.NormalId.Left, Palette.Gold)
	local quests = run.quests
	local kind = quests and quests:GetOffer(stationIndex)
	if kind and quests then
		local def = QuestConfig.Types[kind]
		local prompt =
			BuildUtil.Prompt(board, "Accept Quest", `{def.DisplayName} ({def.Tier})`, 0.4, Enum.KeyCode.E, 10)
		prompt.Triggered:Connect(function(player: Player)
			if RunUtil.GetRunForPlayer(player) == run and RunUtil.IsUp(run, player) then
				if quests:Accept(player, stationIndex) then
					prompt.Enabled = false
				end
			end
		end)
	end
	-- Hired Hand Post: one stool per hand on offer.
	local sign = BuildUtil.Static(
		model,
		"HandPostSign",
		Vector3.new(0.6, 3, 10),
		CFrame.new(x + 2, PLATFORM_TOP + 6, z + 15),
		Palette.DeepGreen,
		Enum.Material.Wood
	)
	sign:SetAttribute("Placeholder", true)
	BuildUtil.Sign(sign, "HIRED HANDS", Enum.NormalId.Left, Palette.Gold)
	local hands = run.hands
	if hands then
		for index, role in hands:GetOffer(stationIndex) do
			local def = ExpeditionConfig.HiredHands.Roster[role]
			local stool = BuildUtil.Static(
				model,
				`Hire_{role}`,
				Vector3.new(2, 2, 2),
				CFrame.new(x, PLATFORM_TOP + 1, z + 10 + index * 5),
				Palette.Gold,
				Enum.Material.Neon,
				{ CanCollide = false }
			)
			stool.Transparency = 0.3
			local prompt = BuildUtil.Prompt(
				stool,
				`Hire ({def.Cost} JB)`,
				`{def.DisplayName} · {def.Role}`,
				0.4,
				Enum.KeyCode.E,
				8
			)
			prompt.Triggered:Connect(function(player: Player)
				if RunUtil.GetRunForPlayer(player) == run and RunUtil.IsUp(run, player) then
					if hands:Hire(player, role, stationIndex) then
						prompt.Enabled = false
					end
				end
			end)
		end
	end
	return model
end

return SideQuestService
