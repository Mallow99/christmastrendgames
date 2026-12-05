--!strict
-- Applies this player's audio mix to Express sounds and the shared shop cue controller.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
local LoopClient = require(ReplicatedStorage.LoopClient)
local SoundCues = require(ReplicatedStorage.Shop.SoundCues)
local Sounds = require(ReplicatedStorage.Config.Sounds)

type GroupState = { instance: SoundGroup, initialVolume: number, owned: boolean }
local SoundController = { Name = "SoundController" }
local groups: { [string]: GroupState } = {}
local listeners: { RBXScriptConnection } = {}
local folder: Folder? = nil
local sounds: { [string]: Sound } = {}
local connection: LoopClient.Connection? = nil
local previous: SoundCues.Stamp? = nil
local revision = 0
local generation = 0
local started = false

function SoundController.AssignGroup(sound: Sound, group: string)
	local state = groups[group]
	if state then
		sound.SoundGroup = state.instance
	end
end

local function route(object: Instance)
	if not object:IsA("Sound") or object.SoundGroup then
		return
	end
	local parent = object.Parent
	local group = Sounds.GetExpressGroup(object.Name, if parent then parent.ClassName else nil)
	if group then
		SoundController.AssignGroup(object, group)
	elseif AssetIds.ArrivalHorn > 0 and object.SoundId == ("rbxassetid://" .. AssetIds.ArrivalHorn) then
		SoundController.AssignGroup(object, "SFX")
	end
end

local function createGroups(player: Player)
	for _, name in Sounds.Groups do
		local existing = SoundService:FindFirstChild(name)
		if existing and not existing:IsA("SoundGroup") then
			warn("[North Pole Express] SoundService." .. name .. " must be a SoundGroup.")
			continue
		end
		local instance = if existing then existing :: SoundGroup else Instance.new("SoundGroup")
		instance.Name = name
		local initialVolume = instance.Volume
		local attribute = Sounds.MuteSettings[name]
		local function apply()
			instance.Volume = if player:GetAttribute(attribute) == false then 0 else initialVolume
		end
		table.insert(listeners, player:GetAttributeChangedSignal(attribute):Connect(apply))
		apply()
		instance.Parent = SoundService
		groups[name] = { instance = instance, initialVolume = initialVolume, owned = not existing }
	end
	for _, root in { SoundService, workspace } do
		table.insert(listeners, root.DescendantAdded:Connect(route))
		for _, descendant in root:GetDescendants() do
			route(descendant)
		end
	end
end

local function buildLegacyCues()
	local holder = Instance.new("Folder")
	holder.Name = "ShopSounds"
	for name, cue in Sounds.Cues do
		if cue.Id > 0 then
			local sound = Instance.new("Sound")
			sound.Name = name
			sound.SoundId = "rbxassetid://" .. cue.Id
			sound.Volume = cue.Volume
			SoundController.AssignGroup(sound, cue.Group)
			sound.Parent = holder
			sounds[name] = sound
		end
	end
	if next(sounds) then
		holder.Parent = SoundService
		folder = holder
	else
		holder:Destroy()
	end
end

local function play(name: string, expectedRevision: number)
	local sound = sounds[name]
	if sound and started and revision == expectedRevision then
		SoundService:PlayLocalSound(sound)
	end
end

local function onSnapshot(snapshot: LoopClient.Snapshot?)
	local current: SoundCues.Stamp? = if snapshot then snapshot.Sound else nil
	if not current then
		previous = nil
		revision += 1
		return
	end
	local cues = SoundCues.Between(previous, current)
	if not previous or current.Seq > previous.Seq then
		previous = current
	end
	for _, cue in cues do
		if cue.Delay > 0 then
			task.delay(cue.Delay, play, cue.Name, revision)
		else
			play(cue.Name, revision)
		end
	end
end

function SoundController.Start()
	if started then
		return
	end
	started = true
	generation += 1
	local activeGeneration = generation
	createGroups(Players.LocalPlayer)
	buildLegacyCues()
	if folder then
		task.spawn(function()
			local joined = LoopClient.Connect("Shop", function(snapshot)
				if started and generation == activeGeneration then
					onSnapshot(snapshot)
				end
			end, 60)
			if started and generation == activeGeneration then
				connection = joined
			elseif joined then
				joined:Disconnect()
			end
		end)
	end
end

function SoundController.Destroy()
	started = false
	revision += 1
	previous = nil
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for _, listener in listeners do
		listener:Disconnect()
	end
	table.clear(listeners)
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(sounds)
	for _, state in groups do
		if state.owned then
			state.instance:Destroy()
		else
			state.instance.Volume = state.initialVolume
		end
	end
	table.clear(groups)
end

return table.freeze(SoundController)
