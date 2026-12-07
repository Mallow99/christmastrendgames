--!strict
-- Anti-softlock safety nets for one run:
--   * Left behind: a crew member who stays far from every car (fell off at speed, wandered off) is hauled back
--     aboard by a reindeer courier after a few seconds, with a little frostbite. Downed crew too, so they can
--     still be revived.
--   * Dry furnace: if the train sits with an empty furnace and nothing burnable in reach, an elf courier drops
--     emergency coal beside the locomotive (on a cooldown), so the run costs time instead of ending in limbo.

local CrewService = require(script.Parent.CrewService)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)

local Recovery = ExpressConfig.Recovery

local RecoveryService = {}
RecoveryService.__index = RecoveryService

type Fields = {
	run: RunUtil.Run,
	separated: { [Player]: number },
	warnedCatchUp: { [Player]: number },
	stoppedDry: number,
	lastDrop: number,
	drops: number,
}

export type RecoveryService = typeof(setmetatable({} :: Fields, RecoveryService))

function RecoveryService.new(run: RunUtil.Run): RecoveryService
	return setmetatable(
		{
			run = run,
			separated = {},
			warnedCatchUp = {},
			stoppedDry = 0,
			lastDrop = -math.huge,
			drops = 0,
		} :: Fields,
		RecoveryService
	)
end

-- Fell through the world (under the depot before the ground loaded, a gap in the terrain, ...): bring them back
-- instead of letting them die in the void. At the depot or on a stopped train they are set down on a spawn and held
-- until it has loaded; on a moving train the reindeer courier hauls them aboard as usual.
function RecoveryService._catchFromVoid(self: RecoveryService, player: Player, index: number)
	local run = self.run
	local character = player.Character
	if not character then
		return
	end
	local spawns: { CFrame }? = nil
	local world = run.world :: any
	if not run.departedDepot and world and type(world.GetDepotSpawns) == "function" then
		spawns = world:GetDepotSpawns()
	elseif run.train:IsStopped(0.5) then
		spawns = run.train:GetSpawnCFrames()
	end
	if not spawns or #spawns == 0 then
		self:_haulBack(player)
		return
	end
	local spot = spawns[(index - 1) % #spawns + 1]
	CrewService.PlaceCharacter(player, character, spot, true)
	RunUtil.Toast(
		run,
		`{player.DisplayName} slipped through the snow — a reindeer courier set them back down!`,
		"Warning"
	)
end

function RecoveryService._stepVoid(self: RecoveryService)
	local run = self.run
	local index = 0
	for player, state in run.players do
		index += 1
		local root = RunUtil.GetRoot(player)
		if
			root
			and (state.state == "Up" or state.state == "Downed")
			and root.Position.Y < Recovery.VoidCatchY
		then
			self.separated[player] = nil
			self:_catchFromVoid(player, index)
		end
	end
end

function RecoveryService._haulBack(self: RecoveryService, player: Player)
	local run = self.run
	local cars = run.train:GetCars()
	local rear = cars[#cars]
	local chassis = rear and rear.PrimaryPart
	local boardPoint = chassis and chassis:FindFirstChild("BoardPoint")
	local character = player.Character
	if not character or not boardPoint or not boardPoint:IsA("Attachment") then
		return
	end
	character:PivotTo(boardPoint.WorldCFrame * CFrame.new(0, 3.5, 0))
	local root = RunUtil.GetRoot(player)
	if root then
		root.AssemblyLinearVelocity = Vector3.new(0, 0, run.train.speed)
	end
	local humanoid = RunUtil.GetHumanoid(player)
	local state = run.players[player]
	if humanoid and state and state.state == "Up" then
		humanoid.Health = math.max(1, humanoid.Health - Recovery.LeftBehindDamage)
	end
	RunUtil.Fx(run, { kind = "Leap", position = boardPoint.WorldPosition })
	RunUtil.Toast(
		run,
		`{player.DisplayName} fell behind — a reindeer courier hauled them back aboard!`,
		"Warning"
	)
end

function RecoveryService._stepSeparation(self: RecoveryService, dt: number)
	local run = self.run
	for player, state in run.players do
		local root = RunUtil.GetRoot(player)
		local humanoid = RunUtil.GetHumanoid(player)
		if root and (state.state == "Up" or state.state == "Downed") then
			local _, distance = run.train:GetNearestCar(root.Position)
			if state.state == "Up" then
				if distance > 30 and distance <= Recovery.LeftBehindDistance and run.train.speed > 4 then
					if not player:GetAttribute("CatchUpBoost") then
						player:SetAttribute("CatchUpBoost", true)
						if not player:GetAttribute("Frosted") and humanoid then
							humanoid.WalkSpeed = RunUtil.WalkSpeedFor(run, player) * 1.35
						end
					end
					if distance > 90 and (os.clock() - (self.warnedCatchUp[player] or -math.huge)) > 20 then
						self.warnedCatchUp[player] = os.clock()
						RunUtil.ToastTo(
							player,
							"Tailwind boost active — hold Shift to catch up to the train!",
							"Info"
						)
					end
				elseif
					player:GetAttribute("CatchUpBoost")
					and (distance <= 24 or run.train.speed <= 2 or distance > Recovery.LeftBehindDistance)
				then
					player:SetAttribute("CatchUpBoost", nil)
					if humanoid and not player:GetAttribute("Frosted") then
						humanoid.WalkSpeed = RunUtil.WalkSpeedFor(run, player)
					end
				end
			end
			if distance > Recovery.LeftBehindDistance then
				local elapsed = (self.separated[player] or 0) + dt
				self.separated[player] = elapsed
				if elapsed >= Recovery.LeftBehindSeconds then
					self.separated[player] = nil
					self:_haulBack(player)
				end
			else
				self.separated[player] = nil
			end
		else
			self.separated[player] = nil
			if player:GetAttribute("CatchUpBoost") then
				player:SetAttribute("CatchUpBoost", nil)
			end
		end
	end
	for player in self.separated do
		if not run.players[player] then
			self.separated[player] = nil
		end
	end
	for player in self.warnedCatchUp do
		if not run.players[player] then
			self.warnedCatchUp[player] = nil
		end
	end
end

function RecoveryService._burnableNearby(self: RecoveryService, origin: Vector3): boolean
	for _, item in self.run.itemsFolder:GetChildren() do
		if item:IsA("BasePart") then
			local fuel = item:GetAttribute("FuelValue")
			if
				type(fuel) == "number"
				and fuel > 0
				and (item.Position - origin).Magnitude <= Recovery.SupplyDropSearchRadius
			then
				return true
			end
		end
	end
	return false
end

function RecoveryService._stepFuel(self: RecoveryService, dt: number)
	local run = self.run
	local train = run.train
	if train.fuel > 0 or not train:IsStopped(0.5) then
		self.stoppedDry = 0
		return
	end
	self.stoppedDry += dt
	if
		self.stoppedDry < Recovery.SupplyDropAfter
		or os.clock() - self.lastDrop < Recovery.SupplyDropCooldown
	then
		return
	end
	local docked = run.safeZones and run.safeZones:GetDockedStation()
	if docked and run.jingleBucks >= ExpressConfig.Shop.Coal then
		return -- the station shop sells coal
	end
	local loco = train:GetLocomotive()
	local chassis = loco and loco.PrimaryPart
	if not chassis or self:_burnableNearby(chassis.Position) then
		return
	end
	self.lastDrop = os.clock()
	self.stoppedDry = 0
	self.drops += 1
	local count = if self.drops <= Recovery.SupplyDropFreeCount then 2 else 1
	for index = 1, count do
		ItemFactory.Spawn(run, "Coal", chassis.CFrame * CFrame.new(8, -1.5, (index - 1) * 3 - 6))
	end
	RunUtil.Fx(run, { kind = "CarCoupled", position = chassis.Position + Vector3.new(8, 0, 0) })
	RunUtil.Toast(
		run,
		"An elf courier sledded in emergency coal beside the locomotive! Get it into the furnace.",
		"Good"
	)
end

function RecoveryService._stepRejoin(self: RecoveryService)
	local run = self.run
	local delay = Recovery.EliminatedRespawnSeconds
	if delay <= 0 then
		return
	end
	local spawns = run.train:GetSpawnCFrames()
	if #spawns == 0 then
		return
	end
	local now = os.clock()
	local index = 0
	for player, state in run.players do
		if state.state == "Eliminated" and now - state.eliminatedAt >= delay then
			index += 1
			if CrewService.RespawnPlayer(run, player, spawns[(index - 1) % #spawns + 1]) then
				RunUtil.Toast(run, `{player.DisplayName} rejoined the Express!`, "Good")
			end
		end
	end
end

function RecoveryService.Step(self: RecoveryService, dt: number)
	if self.run.ended then
		return
	end
	self:_stepVoid()
	self:_stepSeparation(dt)
	self:_stepFuel(dt)
	self:_stepRejoin()
end

function RecoveryService.Destroy(self: RecoveryService)
	table.clear(self.separated)
	table.clear(self.warnedCatchUp)
end

return RecoveryService
