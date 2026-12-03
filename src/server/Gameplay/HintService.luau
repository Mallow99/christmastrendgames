--!strict
-- Contextual tips for new crews. Each tip fires once per player per server session, at the moment it matters,
-- and no player gets more than one tip every `Gap` seconds. Sent as `ExpressFx {kind = "Toast", tone = "Tip"}`.

local RunUtil = require(script.Parent.RunUtil)

local HintService = {}
HintService.__index = HintService

local GAP = 20
local seen: { [number]: { [string]: boolean } } = {} -- userId -> tip -> shown (survives across runs on a server)

HintService.Tips = table.freeze({
	Drive = "Tip: sit in the Driver Seat (W/S to drive, H horn, L lights) or use the cab throttle levers (E/Q).",
	Fuel = "Tip: fuel is dropping! Carry coal or dump it from your Sack (F) straight into the cab furnace (G).",
	Passengers = "Tip: someone by the tracks wants a ride. Stop and let them on (E or tap), or roll past.",
	House = "Tip: a house ahead wants presents! Sneak one under the tree, or flick it down the chimney.",
	Sneak = "Tip: the night owl is noticing you! Get out of its sight, or wait for it to doze off.",
	Loot = "Tip: loot stop ahead! Hold LMB to grab, press F to pack in your Sack (10 max), or Z to weld aboard.",
	Station = "Tip: Safe Zone ahead. Stop at the platform to drop off riders, restock presents and resupply.",
	Mimics = "Tip: Mimics hide among riders and turn at nightfall. Kick anything suspicious off (hold X).",
	Revive = "Tip: a teammate is down! Hold E (or tap) on them to revive before time runs out.",
	Weld = "Tip: press Z (or tap Weld) on loot inside a car to bolt it down so it rides safely.",
	Reload = "Tip: running low? Switch to another weapon and back to reload early.",
	Storm = "Tip: Crackling Storm! Weld a Lightning Rod aboard to divert bolts and supercharge nearby turrets.",
	Reindeer = "Tip: Wild Reindeer nearby! Mount with [E] to scout off-line, or press [G] to tether it to your ride.",
	Siege = "Tip: Frozen Drawbridge ahead! Crank the gate and hold the line until it lowers.",
	CorpseFuel = "Tip: Running low on coal? Bag Frozen Remains from fallen foes [F] and burn them [G] for emergency fuel.",
}) :: { [string]: string }

type Fields = {
	run: RunUtil.Run,
	lastShown: { [Player]: number },
	clock: number,
}

export type HintService = typeof(setmetatable({} :: Fields, HintService))

function HintService.new(run: RunUtil.Run): HintService
	return setmetatable({ run = run, lastShown = {}, clock = 0 } :: Fields, HintService)
end

-- Shows `tip` to `player` if they have not seen it and are not mid-cooldown. Returns true if shown.
function HintService.Show(self: HintService, player: Player, tip: string): boolean
	local text = HintService.Tips[tip]
	if not text or player.Parent == nil then
		return false
	end
	local record = seen[player.UserId]
	if not record then
		record = {}
		seen[player.UserId] = record
	end
	local now = os.clock()
	if (record :: { [string]: boolean })[tip] or now - (self.lastShown[player] or -math.huge) < GAP then
		return false
	end
	(record :: { [string]: boolean })[tip] = true
	self.lastShown[player] = now
	RunUtil.FxTo(player, { kind = "Toast", text = text, tone = "Tip" })
	return true
end

function HintService.ShowAll(self: HintService, tip: string)
	for player in self.run.players do
		self:Show(player, tip)
	end
end

local function featureAhead(run: RunUtil.Run, kind: string, maxAhead: number): boolean
	if not run.world then
		return false
	end
	local front = run.train:FrontZ()
	for _, feature in run.world:GetFeatures(kind) do
		local ahead = feature.z - front
		if ahead > 0 and ahead <= maxAhead and feature.state ~= "Done" then
			return true
		end
	end
	return false
end

function HintService.Step(self: HintService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	self.clock += dt
	if self.clock > 4 then
		self:ShowAll("Drive")
	end
	if run.train:GetFuelPercent() <= 40 then
		self:ShowAll("Fuel")
	end
	if run.train:GetFuelPercent() <= 30 then
		self:ShowAll("CorpseFuel")
	end
	if run.dayNight and run.dayNight:GetNightEvent() == "CracklingStorm" then
		self:ShowAll("Storm")
	end
	if run.reindeer and run.reindeer.folder then
		for player in run.players do
			if RunUtil.IsUp(run, player) then
				local root = RunUtil.GetRoot(player)
				if root then
					for _, mount in run.reindeer.folder:GetChildren() do
						if mount:IsA("Model") and mount.PrimaryPart then
							if (mount.PrimaryPart.Position - root.Position).Magnitude <= 130 then
								self:Show(player, "Reindeer")
								break
							end
						end
					end
				end
			end
		end
	end
	if run.siege and not run.siege:IsOpened() then
		local bridge = run.folder:FindFirstChild("FrozenDrawbridge")
		local crank = if bridge then bridge:FindFirstChild("GateCrank") else nil
		if crank and crank:IsA("BasePart") then
			if crank.Position.Z - run.train:FrontZ() <= 350 then
				self:ShowAll("Siege")
			end
		end
	end
	if featureAhead(run, "PassengerStop", 300) then
		self:ShowAll("Passengers")
	end
	if self.clock > 12 and featureAhead(run, "House", 260) then -- after the driving tip has had its turn
		self:ShowAll("House")
	end
	if featureAhead(run, "Poi", 320) then
		self:ShowAll("Loot")
	end
	if featureAhead(run, "SafeZone", 450) or featureAhead(run, "Sanctuary", 450) then
		self:ShowAll("Station")
	end
	if run.dayNight and not run.dayNight:IsNight() and run.dayNight:GetTimeRemaining() <= 35 then
		local carryingPassengers = run.passengers and select(2, run.passengers:GetCapacity()) > 0
		if carryingPassengers then
			self:ShowAll("Mimics")
		end
	end
	for player, state in run.players do
		if state.state == "Downed" then
			for other, otherState in run.players do
				if other ~= player and otherState.state == "Up" then
					self:Show(other, "Revive")
				end
			end
		end
	end
	for player in run.players do
		local noticed = player:GetAttribute("Noticed")
		if type(noticed) == "number" and noticed >= 0.3 then
			self:Show(player, "Sneak")
		end
	end
	for player in run.players do
		local character = player.Character
		local tool = character and character:FindFirstChildOfClass("Tool")
		if tool and tool:GetAttribute("Magazine") ~= nil and not tool:GetAttribute("Reloading") then
			local ammo = (tool:GetAttribute("Ammo") :: number?) or 0
			local reserve = (tool:GetAttribute("Reserve") :: number?) or 0
			if ammo <= 3 and reserve > 0 then
				self:Show(player, "Reload")
			end
		end
	end
	for _, item in run.itemsFolder:GetChildren() do
		if item:IsA("BasePart") and not item:GetAttribute("Welded") and item:GetAttribute("HeldBy") == 0 then
			if run.train:GetCarAtPosition(item.Position, 0.5) then
				self:ShowAll("Weld")
				break
			end
		end
	end
end

function HintService.Destroy(self: HintService)
	table.clear(self.lastShown)
end

-- Test hook: forget what a player has seen.
function HintService.Reset(userId: number?)
	if userId then
		seen[userId] = nil
	else
		table.clear(seen)
	end
end

return HintService
