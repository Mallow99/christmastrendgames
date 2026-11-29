--!strict
-- Plays the Gift Shop's sound cues. It watches the snapshot through its own LoopClient connection, asks
-- SoundCues which cues the change deserves, and plays each one locally after its delay. Cues whose Id is
-- 0 in Config/Sounds are silent placeholders, so until the owner picks sounds this does nothing audible.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local config = ReplicatedStorage:WaitForChild("Config")
config:WaitForChild("Sounds")
config:WaitForChild("Recipes")
ReplicatedStorage:WaitForChild("GiftShop"):WaitForChild("SoundCues")
ReplicatedStorage:WaitForChild("LoopClient")

local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local SoundCues = require(ReplicatedStorage.GiftShop.SoundCues)
local Sounds = require(ReplicatedStorage.Config.Sounds)

local LOOP_ID = "GiftShop"
local CONNECT_TIMEOUT_SECONDS = 60
local FOLDER_NAME = "GiftShopSounds"

local folder: Folder? = nil
local sounds: { [string]: Sound } = {}
local connection: LoopClient.Connection? = nil
local previous: SoundCues.Snapshot? = nil
local destroyed = false

local function build()
	local holder = Instance.new("Folder")
	holder.Name = FOLDER_NAME
	for name, cue in Sounds.Cues do
		if cue.Id > 0 then
			local sound = Instance.new("Sound")
			sound.Name = name
			sound.SoundId = `rbxassetid://{cue.Id}`
			sound.Volume = cue.Volume
			sound.Parent = holder
			sounds[name] = sound
		end
	end
	holder.Parent = SoundService
	folder = holder
end

local function play(name: string)
	local sound = sounds[name]
	if sound and not destroyed then
		SoundService:PlayLocalSound(sound)
	end
end

local function onSnapshot(snapshot: SoundCues.Snapshot?)
	local cues = SoundCues.Between(previous, snapshot)
	previous = snapshot
	for _, cue in cues do
		if cue.Delay > 0 then
			task.delay(cue.Delay, play, cue.Name)
		else
			play(cue.Name)
		end
	end
end

-- Optional feature: runs on its own thread, so an error here shows in Output but can't stop the client
-- Lifecycle (which tears down every controller when a Start fails).
local function run()
	build()
	if next(sounds) == nil then
		return -- every cue is still a silent placeholder
	end
	local joined = LoopClient.Connect(LOOP_ID, onSnapshot, CONNECT_TIMEOUT_SECONDS)
	if destroyed then
		if joined then
			joined:Disconnect()
		end
		return
	end
	connection = joined
end

local function start(_self: any)
	task.spawn(run)
end

local function destroy(_self: any)
	destroyed = true
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(sounds)
end

local SoundController: Lifecycle.System = {
	Name = "SoundController",
	Start = start,
	Destroy = destroy,
}

return SoundController
