--!strict
-- Rideable reindeer mounts along the trail (Dead Rails horse equivalent):
-- Uses Claude's ReindeerModel.Build(feet, { rudolph = bool }) and attaches a VehicleSeat + MountPrompt.
-- Wild reindeer spawn off-line along the route; occasional glowing Rudolph mounts pay a big Safe Zone
-- delivery bounty if ridden back inside any station's safe zone.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ReindeerModel = require(script.Parent.ReindeerModel)
local RunUtil = require(script.Parent.RunUtil)

local GROUND_Y = ExpressConfig.Track.GroundY
local HIP_HEIGHT = 2.8
local MAX_WILD = 3
local SPAWN_START_Z = 900
local SPAWN_SPACING = 2200
local TURN_RATE = 2.4

type Mount = {
	model: Model,
	root: BasePart,
	seat: VehicleSeat,
	prompt: ProximityPrompt,
	tetherPrompt: ProximityPrompt,
	rudolph: boolean,
	rider: Player?,
	inputThrottle: number,
	inputSteer: number,
	delivered: boolean,
	tethered: boolean,
}

type Fields = {
	run: RunUtil.Run,
	folder: Folder,
	mounts: { Mount },
	nextSpawnZ: number,
}

local ReindeerMountService = {}
ReindeerMountService.__index = ReindeerMountService

export type ReindeerMountService = typeof(setmetatable({} :: Fields, ReindeerMountService))

function ReindeerMountService.new(run: RunUtil.Run): ReindeerMountService
	local folder = Instance.new("Folder")
	folder.Name = "ReindeerMounts"
	folder.Parent = run.folder
	return setmetatable(
		{
			run = run,
			folder = folder,
			mounts = {},
			nextSpawnZ = SPAWN_START_Z,
		} :: Fields,
		ReindeerMountService
	)
end

function ReindeerMountService.GetCount(self: ReindeerMountService): number
	local count = 0
	for _, mount in self.mounts do
		if mount.model.Parent then
			count += 1
		end
	end
	return count
end

function ReindeerMountService._remove(self: ReindeerMountService, index: number)
	local mount = self.mounts[index]
	if not mount then
		return
	end
	if mount.rider then
		mount.rider:SetAttribute("MountedReindeer", nil)
	end
	table.remove(self.mounts, index)
	if mount.model.Parent then
		mount.model:Destroy()
	end
end

function ReindeerMountService.SpawnAt(self: ReindeerMountService, feet: CFrame, rudolph: boolean?): Model
	local isRudolph = rudolph == true
	local model = ReindeerModel.Build(feet, { rudolph = isRudolph })
	local root = model.PrimaryPart :: BasePart
	local saddle = root:FindFirstChild("Saddle")
	local seatOffset = if saddle and saddle:IsA("Attachment") then saddle.CFrame else CFrame.new(0, 1.35, 0.2)

	local seat = Instance.new("VehicleSeat")
	seat.Name = "MountSeat"
	seat:SetAttribute("ReindeerMount", true)
	seat.Size = Vector3.new(1.5, 0.4, 1.4)
	seat.MaxSpeed = ExpressConfig.Trail.MountSpeed
	seat.Transparency = 1
	seat.CanCollide = false
	seat.CanQuery = false
	seat.CFrame = root.CFrame * seatOffset
	seat.Parent = model
	BuildUtil.Weld(root, seat, "MountSeatWeld")

	local prompt = BuildUtil.Prompt(
		root,
		if isRudolph then "Mount Glowing Rudolph" else "Mount Reindeer",
		if isRudolph then "Rare Rudolph" else "Reindeer",
		0.35,
		Enum.KeyCode.E,
		10
	)
	prompt.Name = "MountPrompt"

	local tetherPrompt = BuildUtil.Prompt(
		root,
		"Tether to Sleigh",
		if isRudolph then "Rare Rudolph" else "Reindeer",
		0.35,
		Enum.KeyCode.G,
		12
	)
	tetherPrompt.Name = "TetherPrompt"

	if isRudolph then
		BuildUtil.Billboard(
			root,
			"★ RARE RUDOLPH ★\nDeliver to Safe Zone",
			4.5,
			BuildUtil.Palette.Gold,
			160
		)
	end

	model.Parent = self.folder
	model:SetAttribute("Tethered", false)

	local mount: Mount = {
		model = model,
		root = root,
		seat = seat,
		prompt = prompt,
		tetherPrompt = tetherPrompt,
		rudolph = isRudolph,
		rider = nil,
		inputThrottle = 0,
		inputSteer = 0,
		delivered = false,
		tethered = false,
	}

	prompt.Triggered:Connect(function(player)
		if self.run.ended or not RunUtil.IsUp(self.run, player) or seat.Occupant ~= nil then
			return
		end
		local humanoid = RunUtil.GetHumanoid(player)
		if humanoid then
			pcall(function()
				seat:Sit(humanoid)
			end)
		end
	end)

	tetherPrompt.Triggered:Connect(function(player)
		if self.run.ended or not RunUtil.IsUp(self.run, player) or mount.delivered then
			return
		end
		local nextState = not mount.tethered
		self:SetTethered(model, nextState)
		local display = if isRudolph then "Rudolph" else "Reindeer"
		RunUtil.Toast(
			self.run,
			if nextState then `{display} tethered to the sleigh!` else `{display} untethered.`,
			"Good"
		)
	end)

	table.insert(self.mounts, mount)
	return model
end

local function applyTetherState(mount: Mount, tethered: boolean)
	mount.tethered = tethered
	mount.model:SetAttribute("Tethered", tethered)
	mount.tetherPrompt.ActionText = if tethered then "Untether" else "Tether to Sleigh"
end

function ReindeerMountService.SetTethered(
	self: ReindeerMountService,
	model: Model,
	tethered: boolean
): boolean
	for _, mount in self.mounts do
		if mount.model == model then
			applyTetherState(mount, tethered)
			return true
		end
	end
	return false
end

local function syncOccupant(run: RunUtil.Run, mount: Mount)
	local occ = mount.seat.Occupant
	local newRider: Player? = nil
	if occ and occ.Parent then
		local plr = game:GetService("Players"):GetPlayerFromCharacter(occ.Parent)
		if plr and run.players[plr] then
			newRider = plr
		end
	end
	if mount.rider and mount.rider ~= newRider then
		mount.rider:SetAttribute("MountedReindeer", nil)
	end
	mount.rider = newRider
	mount.prompt.Enabled = newRider == nil
	if newRider then
		newRider:SetAttribute("MountedReindeer", true)
		if mount.tethered then
			applyTetherState(mount, false)
		end
	end
end

function ReindeerMountService.SetInput(
	self: ReindeerMountService,
	model: Model,
	throttle: number,
	steer: number
): boolean
	for _, mount in self.mounts do
		if mount.model == model then
			mount.inputThrottle = math.clamp(throttle, -1, 1)
			mount.inputSteer = math.clamp(steer, -1, 1)
			return true
		end
	end
	return false
end

function ReindeerMountService._cashRudolph(self: ReindeerMountService, index: number, mount: Mount)
	if mount.delivered then
		return
	end
	mount.delivered = true
	local run = self.run
	local anyRun: any = run
	anyRun.bountiesCollected = (anyRun.bountiesCollected or 0) + 1
	local bucks = ExpressConfig.StormDefenses.RudolphBounty
	local ornaments = ExpressConfig.StormDefenses.RudolphOrnaments
	RunUtil.AddBucks(run, bucks)
	RunUtil.AddOrnaments(run, ornaments)
	RunUtil.Fx(run, { kind = "Sold", position = mount.root.Position, amount = bucks })
	RunUtil.Fx(run, { kind = "CarCoupled", position = mount.root.Position })
	RunUtil.Toast(run, `RARE RUDOLPH DELIVERED! +{bucks} JB · +{ornaments} Ornaments!`, "Good")
	self:_remove(index)
end

function ReindeerMountService.Step(self: ReindeerMountService, dt: number)
	local run = self.run
	if run.ended then
		return
	end

	-- Spawn wild reindeer off the trail ahead as the vehicle pushes north.
	local front = if run.train then run.train:FrontZ() else 0
	if front + 320 >= self.nextSpawnZ and self:GetCount() < MAX_WILD then
		local side = if run.rng:NextNumber() < 0.5 then -1 else 1
		local spawnX = run.laneX + side * run.rng:NextNumber(42, 74)
		local spawnZ = self.nextSpawnZ
		self.nextSpawnZ += SPAWN_SPACING
		local yaw = run.rng:NextNumber(-math.pi, math.pi)
		local feet = CFrame.new(spawnX, GROUND_Y, spawnZ) * CFrame.Angles(0, yaw, 0)
		local isRudolph = run.rng:NextNumber() < 0.08
		local spawned = self:SpawnAt(feet, isRudolph)
		if isRudolph then
			RunUtil.Toast(run, "Spotter sighted a glowing Rare Rudolph near the trail!", "Good")
			spawned:SetAttribute("RareRudolph", true)
		end
	end

	local rearCutoff = if run.train then run.train:RearZ() - 450 else -450
	for index = #self.mounts, 1, -1 do
		local mount = self.mounts[index]
		if not mount.model.Parent then
			self:_remove(index)
			continue
		end

		syncOccupant(run, mount)
		local seat = mount.seat
		local seatThrottle = if type(seat.ThrottleFloat) == "number" then seat.ThrottleFloat else 0
		local seatSteer = if type(seat.SteerFloat) == "number" then seat.SteerFloat else 0
		local throttle = if mount.inputThrottle ~= 0 then mount.inputThrottle else seatThrottle
		local steer = if mount.inputSteer ~= 0 then mount.inputSteer else seatSteer

		if mount.rider or math.abs(throttle) > 0.05 or math.abs(steer) > 0.05 then
			local speed = ExpressConfig.Trail.MountSpeed * throttle
			local turn = -steer * TURN_RATE * dt
			local rootCF = mount.root.CFrame * CFrame.Angles(0, turn, 0)
			local forward = rootCF.LookVector
			local flatForward = Vector3.new(forward.X, 0, forward.Z)
			if flatForward.Magnitude > 1e-3 then
				flatForward = flatForward.Unit
			else
				flatForward = -Vector3.zAxis
			end
			local nextPos = rootCF.Position + flatForward * speed * dt
			nextPos = Vector3.new(nextPos.X, GROUND_Y + HIP_HEIGHT, nextPos.Z)
			mount.model:PivotTo(CFrame.lookAlong(nextPos, flatForward))
		elseif mount.tethered and run.train then
			local target = Vector3.new(run.laneX + 18, GROUND_Y + HIP_HEIGHT, run.train:RearZ() - 8)
			local pos = mount.root.Position
			local delta = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
			local dist = delta.Magnitude
			if dist > 0.5 then
				local stepDist = math.min(dist, ExpressConfig.Trail.MountSpeed * 1.15 * dt)
				local dir = delta.Unit
				local nextPos =
					Vector3.new(pos.X + dir.X * stepDist, GROUND_Y + HIP_HEIGHT, pos.Z + dir.Z * stepDist)
				mount.model:PivotTo(CFrame.lookAlong(nextPos, dir))
			end
		end

		if mount.rudolph and run.safeZones and run.safeZones:IsSafe(mount.root.Position) then
			self:_cashRudolph(index, mount)
			continue
		end

		if not mount.rider and not mount.tethered and mount.root.Position.Z < rearCutoff then
			self:_remove(index)
		end
	end
end

function ReindeerMountService.Destroy(self: ReindeerMountService)
	for index = #self.mounts, 1, -1 do
		self:_remove(index)
	end
	if self.folder.Parent then
		self.folder:Destroy()
	end
end

return ReindeerMountService
