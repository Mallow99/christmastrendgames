--!strict
-- Per-run day/night cycle: 6 min twilight, then a 4 min blizzard night, repeating (ExpressConfig.Cycle). Each
-- night after the first spawns enemies a little faster (EnemyService, Spawning.NightDangerStep).
-- Lighting is applied on each client (TrainEffectsClient) from the run folder attributes, so several runs can
-- share one server without fighting over the global Lighting service.
--
-- Run folder attributes: Phase ("Day" | "Night"), IsNight, PhaseEndsAt (server time), PhaseDuration, CycleCount.

local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)

local DayNightService = {}
DayNightService.__index = DayNightService

local NIGHT_EVENTS: { [string]: string } = {
	SilentBlizzard = "NIGHTFALL · Silent Blizzard — Frost Stalkers prowl the snow. Stick to the train!",
	BlueFrostMoon = "BLUE FROST MOON! Frost Stalkers hunt faster under the ice moon — hold the rails!",
	CrimsonAurora = "CRIMSON AURORA! Shadow Elves lead Krampus's Krew down the line — defend the train!",
	CracklingStorm = "CRACKLING STORM! Lightning hunts anyone out in the open — get under a roof or plant a Lightning Rod!",
}
local LATE_NIGHT_EVENTS = { "BlueFrostMoon", "CrimsonAurora", "CracklingStorm" }

type Listener = (isNight: boolean) -> ()

type Fields = {
	run: RunUtil.Run,
	isNight: boolean,
	elapsed: number,
	duration: number,
	cycle: number,
	nightEvent: string,
	listeners: { [number]: Listener },
	listenerCount: number,
	warned: boolean,
}

export type DayNightService = typeof(setmetatable({} :: Fields, DayNightService))

function DayNightService.new(run: RunUtil.Run): DayNightService
	local self = setmetatable(
		{
			run = run,
			isNight = false,
			elapsed = 0,
			duration = ExpressConfig.Cycle.DaySeconds,
			cycle = 1,
			nightEvent = "None",
			listeners = {},
			listenerCount = 0,
			warned = false,
		} :: Fields,
		DayNightService
	)
	self:_publish()
	return self
end

function DayNightService.IsNight(self: DayNightService): boolean
	return self.isNight
end

function DayNightService.GetNightEvent(self: DayNightService): string
	return self.nightEvent
end

function DayNightService.GetTimeRemaining(self: DayNightService): number
	return math.max(0, self.duration - self.elapsed)
end

function DayNightService.GetProgress(self: DayNightService): number
	return math.clamp(self.elapsed / self.duration, 0, 1)
end

function DayNightService.OnPhaseChanged(self: DayNightService, listener: Listener): () -> ()
	self.listenerCount += 1
	local key = self.listenerCount
	self.listeners[key] = listener
	return function()
		self.listeners[key] = nil
	end
end

function DayNightService._publish(self: DayNightService)
	local folder = self.run.folder
	folder:SetAttribute("Phase", if self.isNight then "Night" else "Day")
	folder:SetAttribute("IsNight", self.isNight)
	folder:SetAttribute("PhaseDuration", self.duration)
	folder:SetAttribute("PhaseEndsAt", workspace:GetServerTimeNow() + self:GetTimeRemaining())
	folder:SetAttribute("CycleCount", self.cycle)
	folder:SetAttribute("NightEvent", self.nightEvent)
end

-- Skips straight to the next phase (used by debug tools and events).
function DayNightService.Advance(self: DayNightService)
	self.elapsed = self.duration
	self:Step(0)
end

function DayNightService.Step(self: DayNightService, dt: number)
	self.elapsed += dt
	if not self.warned and not self.isNight and self:GetTimeRemaining() <= 20 then
		self.warned = true
		RunUtil.Toast(self.run, "Night is coming in 20 seconds — a blizzard is rolling in!", "Warning")
	end
	if self.elapsed < self.duration then
		return
	end
	self.elapsed = 0
	self.isNight = not self.isNight
	self.warned = false
	if self.isNight then
		self.duration = ExpressConfig.Cycle.NightSeconds
		if self.cycle <= 1 then
			self.nightEvent = "SilentBlizzard"
		else
			local idx = self.run.rng:NextInteger(1, #LATE_NIGHT_EVENTS)
			self.nightEvent = LATE_NIGHT_EVENTS[idx]
		end
		RunUtil.Toast(self.run, NIGHT_EVENTS[self.nightEvent] or NIGHT_EVENTS.SilentBlizzard, "Danger")
	else
		self.duration = ExpressConfig.Cycle.DaySeconds
		self.cycle += 1
		self.nightEvent = "None"
		RunUtil.Toast(self.run, "Dawn breaks over the tundra. The blizzard eases.", "Good")
	end
	self:_publish()
	for _, listener in self.listeners do
		task.spawn(listener, self.isNight)
	end
end

function DayNightService.Destroy(self: DayNightService)
	table.clear(self.listeners)
end

return DayNightService
