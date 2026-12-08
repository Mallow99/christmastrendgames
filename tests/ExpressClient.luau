--!nocheck
-- Client smoke test: boots src/client/Gameplay against the engine mock and drives every presentation path.
--   lune run tests/ExpressClient

local fs = require("@lune/fs")
local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local CFrame, Vector3, Vector2 = roblox.CFrame, roblox.Vector3, roblox.Vector2
local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")

local game = Engine.newGame()
Engine.game = game
local new = Engine.Mock.new
local method = Engine.method

-- Resize signals used by the responsive overlays (the harness does not simulate Roblox layout).
method("GetPropertyChangedSignal", function(self, key)
	self.__propertySignals = self.__propertySignals or {}
	self.__propertySignals[key] = self.__propertySignals[key] or Engine.Signal.new(key)
	return self.__propertySignals[key]
end)

local function service(name)
	local s = new(name, name)
	s.Parent = game
	game.__services[name] = s
	return s
end
local UIS = service("UserInputService")
UIS.MouseEnabled = true
UIS.TouchEnabled = false
service("ContextActionService")
method("GetMouseLocation", function()
	return Vector2.new(640, 360)
end, "UserInputService")
method("BindAction", function(self, name, fn)
	self.__actions = self.__actions or {}
	self.__actions[name] = fn
end, "ContextActionService")
method("UnbindAction", function(self, name)
	if self.__actions then
		self.__actions[name] = nil
	end
end, "ContextActionService")
method("SetTitle", function() end, "ContextActionService")
method("SetPosition", function() end, "ContextActionService")
method("BindToRenderStep", function(self, name, _priority, fn)
	self.__bound = self.__bound or {}
	self.__bound[name] = fn
end, "RunService")
method("IsServer", function()
	return false
end, "RunService")
method("IsClient", function()
	return true
end, "RunService")
method("Create", function(_, instance, _info, goals)
	local tween = new("Tween", "Tween")
	tween.__inst = instance
	tween.__goals = goals
	return tween
end, "TweenService")
method("ViewportPointToRay", function(self)
	local cf = self.CFrame
	return roblox.Ray.new(cf.Position, cf.LookVector)
end, "Camera")
local camera = game.Workspace.CurrentCamera
camera.CFrame = CFrame.new(3000, 12, 30) * CFrame.Angles(-0.2, 0, 0)
camera.ViewportSize = Vector2.new(1280, 720)
camera.FieldOfView = 70

local lighting = game:GetService("Lighting")
lighting.ClockTime = 18
lighting.Brightness = 1
lighting.FogEnd = 1000
lighting.FogColor = roblox.Color3.new(1, 1, 1)
lighting.OutdoorAmbient = roblox.Color3.new(0.4, 0.4, 0.5)
local atmosphere = new("Atmosphere", "Atmosphere")
atmosphere.Density = 0.3
atmosphere.Haze = 1.4
atmosphere.Parent = lighting

-- Remotes as the server would have created them.
local RS = game:GetService("ReplicatedStorage")
local remotes = new("Folder", "Remotes")
remotes.Parent = RS
for _, name in
	{ "TrainControl", "DragAction", "WeaponFire", "RescueAction", "RunHudUpdate", "PlayerDowned", "RunEnded" }
do
	local remote = new("RemoteEvent", name)
	remote.Parent = remotes
end
local fxFolder = new("Folder", "ExpressGameplay")
fxFolder.Parent = RS
local fx = new("RemoteEvent", "ExpressFx")
fx.Parent = fxFolder
local sentToServer = {}
method("FireServer", function(self, payload)
	table.insert(sentToServer, { remote = self.Name, payload = payload })
end, "RemoteEvent")

-- Local player, character, mouse.
local player = Engine.newPlayer(game, 201, "Local")
method("GetPlayerByUserId", function(_, userId)
	return if userId == player.UserId then player else nil
end, "Players")
game:GetService("Players").LocalPlayer = player
local playerGui = new("PlayerGui", "PlayerGui")
playerGui.Parent = player
local mouse = { Hit = CFrame.new(3000, 2, -40), TargetFilter = nil }
method("GetMouse", function()
	return mouse
end, "Player")
player:LoadCharacterAsync()
player.Character:PivotTo(CFrame.new(3000, 7, 10))

-- A run folder shaped like the server's.
local runs = new("Folder", "ExpressRuns")
runs.Parent = game.Workspace
local run = new("Folder", "NPX-1-TEST")
run.Parent = runs
for key, value in
	{
		RunId = "NPX-1-TEST",
		TrainZ = 40,
		TrainSpeed = 30,
		IsNight = false,
		PhaseEndsAt = 100,
		PhaseDuration = 180,
		Headlight = true,
		Visibility = 1,
		BossName = "Krampus",
		BossHealth = 3000,
		BossMaxHealth = 6000,
		BossPhase = 2,
	}
do
	run:SetAttribute(key, value)
end
for _, name in { "Items", "Enemies", "Passengers" } do
	new("Folder", name).Parent = run
end
local trainModel = new("Model", "Train")
trainModel.Parent = run
local loco = new("Model", "Locomotive")
loco.Parent = trainModel
local chassis = new("Part", "Chassis")
chassis.Size = Vector3.new(10, 1, 26)
chassis.CFrame = CFrame.new(3000, 3.4, 27)
chassis.Parent = loco
loco.PrimaryPart = chassis
local cowcatcher = new("WedgePart", "Cowcatcher")
cowcatcher.CFrame = CFrame.new(3000, 3, 40)
cowcatcher.Parent = loco
local driver = new("Part", "Wheel")
driver.Size = Vector3.new(0.6, 3, 3)
driver.CFrame = chassis.CFrame * CFrame.new(-4, -1, 0)
driver.Parent = loco
local hub = new("Part", "WheelHub")
hub.CFrame = driver.CFrame + Vector3.new(-0.45, 0, 0)
hub.CanCollide = false
hub.Archivable = true
hub.LocalTransparencyModifier = 0
hub.Parent = loco
local rod = new("Part", "CouplingRod")
rod.CFrame = driver.CFrame + Vector3.new(0, -0.35, 0)
rod.CanCollide = false
rod.Archivable = true
rod.LocalTransparencyModifier = 0
rod.Parent = loco
method("Clone", function(part)
	local copy = new(part.ClassName, part.Name)
	copy.CFrame = part.CFrame
	copy.Size = part.Size
	return copy
end, "BasePart")
run:SetAttribute("VehicleKind", "Train")
local headlight = new("Part", "Headlight")
headlight.CFrame = CFrame.new(3000, 10, 40)
headlight.Parent = loco
player:SetAttribute("ExpressRunId", "NPX-1-TEST")

-- NPCs from the real server builder.
local serverRoot = game:GetService("ServerScriptService")
Engine.buildTree(game, ROOT)
local NpcBuilder = Engine.require(serverRoot.Gameplay.NpcBuilder)
local kid = NpcBuilder.Build({
	name = "Kid",
	scale = 0.7,
	skin = roblox.Color3.new(1, 0.8, 0.7),
	shirt = roblox.Color3.new(1, 0, 0),
	pants = roblox.Color3.new(0, 0, 0),
	humanoid = false,
}, CFrame.new(3015, 0, 20))
kid:SetAttribute("Waving", true)
kid.Parent = run.Passengers
local zombie = NpcBuilder.Build({
	name = "ElfZombie",
	scale = 0.8,
	skin = roblox.Color3.new(0.5, 0.7, 0.5),
	shirt = roblox.Color3.new(0, 1, 0),
	pants = roblox.Color3.new(1, 0, 0),
	humanoid = true,
}, CFrame.new(2990, 0, 0))
zombie.Parent = run.Enemies
zombie.PrimaryPart.AssemblyLinearVelocity = Vector3.new(0, 0, 10)

-- Client scripts.
local playerScripts = new("Folder", "PlayerScripts")
playerScripts.Parent = player
local gameplay = new("Folder", "Gameplay")
gameplay.Parent = playerScripts
for _, entry in fs.readDir(ROOT .. "/src/client/Gameplay") do
	local name = string.gsub(string.gsub(entry, "%.client%.luau$", ""), "%.luau$", "")
	local module = new(if string.match(entry, "%.client%.luau$") then "LocalScript" else "ModuleScript", name)
	module.__path = ROOT .. "/src/client/Gameplay/" .. entry
	module.Parent = gameplay
end

-- Client overlays share the same client-only pixel tokens as the menu UI.
local ui = new("Folder", "UI")
ui.Parent = playerScripts
Engine.mount(ROOT .. "/src/client/UI", ui)

local passed = 0
local function check(condition, message)
	if not condition then
		for _, w in Engine.warnings do
			print("  warn: " .. w)
		end
		error("FAIL: " .. message, 2)
	end
	passed += 1
	print("ok  " .. message)
end

local RunService = game:GetService("RunService")
local function frames(count)
	for _ = 1, count do
		Engine.clock += 1 / 60
		RunService.RenderStepped:Fire(1 / 60)
		for _, fn in RunService.__bound or {} do
			fn(1 / 60)
		end
	end
	task.wait()
end

Engine.require(gameplay.ExpressClient)
task.wait()
check(#Engine.warnings == 0, "client modules start without errors")
check(
	playerGui:FindFirstChild("ExpressEffects") and playerGui:FindFirstChild("ExpressAmmo") == nil,
	"effects GUI created"
)
check(
	RunService.__bound and RunService.__bound.ExpressCameraKick,
	"camera kick bound after the default camera"
)

local applyCameraKick = RunService.__bound.ExpressCameraKick
local cameraJuice = Engine.require(gameplay.CameraJuiceClient)
local neutralCamera = camera.CFrame
cameraJuice.Shake(0.4)
player:SetAttribute("ScreenShakeEnabled", false)
applyCameraKick(1 / 60)
check(camera.CFrame == neutralCamera, "turning off screen shake suppresses queued camera motion")
player:SetAttribute("ScreenShakeEnabled", true)
applyCameraKick(1 / 60)
check(camera.CFrame == neutralCamera, "turning screen shake back on does not replay queued motion")
cameraJuice.Shake(0.4)
applyCameraKick(1 / 60)
check(camera.CFrame ~= neutralCamera, "new effects shake the camera after re-enabling the setting")
player:SetAttribute("ScreenShakeEnabled", false)
applyCameraKick(1 / 60)
player:SetAttribute("ScreenShakeEnabled", nil)
camera.CFrame = neutralCamera

frames(30)
check(lighting.ClockTime < 18, "day lighting drifts toward twilight values")
check(camera:FindFirstChild("ExpressSnowfall"), "snowfall emitter follows the camera")
check(
	cowcatcher.CowcatcherSpray.ParticleEmitter.Rate > 0,
	"moving vehicle emits front snow from the cowcatcher"
)
local gear = camera:FindFirstChild("TrainRunningGear")
local spinningHub = gear and gear:FindFirstChild("WheelHub")
check(
	spinningHub and spinningHub.CFrame ~= hub.CFrame and hub.LocalTransparencyModifier == 1,
	"train wheel hub spins on a client-only copy"
)
local movingRod = gear:FindFirstChild("CouplingRod")
check(
	movingRod and movingRod.CFrame ~= rod.CFrame and rod.LocalTransparencyModifier == 1,
	"coupling rod follows the wheel phase"
)
local stoppedPose = spinningHub.CFrame
run:SetAttribute("TrainSpeed", 0)
frames(5)
check(spinningHub.CFrame == stoppedPose, "wheel stops with the train")
run:SetAttribute("TrainSpeed", -30)
frames(12)
check(spinningHub.CFrame ~= stoppedPose, "wheel responds to reverse speed")
run:SetAttribute("TrainSpeed", 30)
run:SetAttribute("VehicleKind", "Sleigh")
frames(2)
check(gear.Parent == nil and hub.LocalTransparencyModifier == 0, "sleigh mode restores the original parts")
local effects = playerGui.ExpressEffects
local starter = playerGui.ExpressFirstPerson.StarterObjective
run:SetAttribute("BossName", nil)
run:SetAttribute("StarterStep", "Load")
UIS.PreferredInput = roblox.Enum.PreferredInput.Touch
frames(2)
check(
	starter.Visible and string.find(starter.Text, "present", 1, true),
	"starter objective uses touch instructions for loading presents"
)
run:SetAttribute("StarterStep", "Fuel")
UIS.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
frames(2)
check(
	starter.Visible
		and string.find(starter.Text, "Magic Stove", 1, true)
		and not string.find(starter.Text, "[G]", 1, true),
	"starter objective tells players to put coal into the Magic Stove without a button prompt"
)
run:SetAttribute("StarterStep", nil)
run:SetAttribute("BossName", "Krampus")
frames(2)
check(not starter.Visible, "starter objective clears with the walkthrough")
check(
	effects.BossBar.Visible == true and string.find(effects.BossBar.TextLabel.Text, "PHASE 2"),
	"boss bar shows phase"
)
check(kid.Torso["Right Shoulder"].Transform ~= CFrame.new(), "waving passenger animates")
check(zombie.Torso["Left Hip"].Transform ~= CFrame.new(), "walking enemy animates")

-- Riding: put the character on the chassis.
player.Character:PivotTo(CFrame.new(3000, 6, 27))
frames(20)
check(
	player.Character.Humanoid.CameraOffset.Magnitude > 0,
	"train rattle/sway offsets the camera while riding"
)
check(camera.FieldOfView > 70, "speed FOV widens while riding")

-- Night + whiteout: snow screen particles, frost, headlight beam.
run:SetAttribute("IsNight", true)
run:SetAttribute("Visibility", 0.3)
frames(30)
check(
	headlight:FindFirstChild("ExpressHeadlightBeam") and headlight.ExpressHeadlightBeam.Enabled,
	"headlight fog beam on at night"
)
local juice = playerGui:FindFirstChild("ExpressJuice")
check(juice and juice.Flakes:GetChildren()[1].BackgroundTransparency < 1, "blizzard flakes visible on screen")
check(lighting.FogEnd < 1000, "whiteout pulls the fog in")

local human = player.Character.Humanoid
player:SetAttribute("TrailWalkSpeed", 20)
player:SetAttribute("CarrySpeedFactor", 0.8)
player:SetAttribute("CatchUpBoost", true)
frames(2)
check(math.abs(human.WalkSpeed - 21.6) < 0.01, "cargo, cocoa and tailwind combine in movement")
player:SetAttribute("Frosted", true)
frames(2)
check(math.abs(human.WalkSpeed - 9.6) < 0.01, "frost suppresses tailwind while preserving cargo weight")
player:SetAttribute("TrailWalkSpeed", nil)
player:SetAttribute("CarrySpeedFactor", nil)
player:SetAttribute("CatchUpBoost", nil)
player:SetAttribute("Frosted", nil)
fx.OnClientEvent:Fire({
	kind = "Heal",
	position = player.Character.PrimaryPart.Position,
	itemId = "HotCocoa",
	userId = player.UserId,
})
check(camera:FindFirstChild("HealUse") ~= nil, "cocoa use animates toward the player")

-- Every Fx kind the server can send.
local kinds = {
	{ kind = "Toast", text = "Hello", tone = "Good" },
	{
		kind = "Tracer",
		from = Vector3.new(3000, 5, 0),
		to = Vector3.new(3000, 5, -40),
		weaponId = "SnowballTurret",
	},
	{ kind = "Tracer", from = Vector3.new(3000, 5, 0), to = Vector3.new(3000, 5, -40), weaponId = "Musket" },
	{
		kind = "Shots",
		from = Vector3.new(3000, 5, 0),
		points = { Vector3.new(3000, 5, -30), Vector3.new(3002, 5, -30) },
		weaponId = "IcicleShotgun",
	},
	{ kind = "Swing", weaponId = "SnowShovel" },
	{ kind = "Explosion", position = Vector3.new(3000, 1, -20), radius = 12 },
	{ kind = "Telegraph", position = Vector3.new(3000, 0, -20), radius = 7, duration = 1, color = "Blue" },
	{ kind = "Damage", from = Vector3.new(3010, 5, 27), amount = 30 },
	{ kind = "Hitmarker", killed = true, position = Vector3.new(3000, 5, -20), amount = 26 },
	{ kind = "Horn", position = Vector3.new(3000, 5, 27) },
	{ kind = "Mutate", position = Vector3.new(3000, 5, 0) },
	{ kind = "Poof", position = Vector3.new(3000, 5, 0) },
	{ kind = "Burn", position = Vector3.new(3000, 5, 0) },
	{ kind = "Heal", position = Vector3.new(3000, 5, 0) },
	{ kind = "Weld", position = Vector3.new(3000, 5, 0) },
	{ kind = "Sold", position = Vector3.new(3000, 5, 0), amount = 60 },
	{ kind = "Delivered", position = Vector3.new(3000, 5, 0), amount = 2 },
	{ kind = "CarCoupled", position = Vector3.new(3000, 5, 0), carType = "PassengerCar" },
	{ kind = "Leap", position = Vector3.new(3000, 5, 0) },
	{ kind = "CarHit", position = Vector3.new(3000, 5, 0) },
	{ kind = "BossIntro", name = "Krampus", position = Vector3.new(3000, 5, 0) },
	{ kind = "Swipe", position = Vector3.new(3000, 5, 0), enemy = "ElfZombie" },
	{ kind = "Boulder", from = Vector3.new(3000, 20, 0), to = Vector3.new(3000, 0, -30), duration = 0.2 },
	{ kind = "Bell", position = Vector3.new(3000, 5, 0) },
	{ kind = "Stun", position = Vector3.new(3000, 5, 0), duration = 5 },
	{ kind = "Unknown" },
	"garbage",
}
for _, payload in kinds do
	fx.OnClientEvent:Fire(payload)
end
frames(30)
task.wait(0.3)
frames(5)
check(#Engine.warnings == 0, "all " .. #kinds .. " Fx payloads handled without errors")
-- A compact field note owns its effects rail; returning from it restores the boss and latest toast.
fx.OnClientEvent:Fire({
	kind = "FieldNote",
	title = "FROZEN LEDGER",
	text = "The midnight crew left this behind.",
})
effects.AbsoluteSize = Vector2.new(500, 280)
UIS.PreferredInput = roblox.Enum.PreferredInput.Touch
player:SetAttribute("Noticed", 0.4)
frames(2)
check(
	effects.FieldNoteCard:IsA("ScrollingFrame") and effects.FieldNoteCard.Size.Y.Offset >= 44,
	"field notes have a bounded, usable scrolling window"
)
check(
	not effects.BossBar.Visible and not effects.Noticed.Visible and not effects.Toasts.Visible,
	"compact field notes take priority without overlapping boss, noticed, or toasts"
)
check(
	effects.FieldNoteCard.NoteTitle.Font == roblox.Enum.Font.Arcade,
	"field note headers use pixel typography"
)
effects.FieldNoteCard:Destroy()
frames(2)
check(effects.BossBar.Visible and effects.Toasts.Visible, "boss and latest toast return after the field note")
effects.AbsoluteSize = Vector2.new(1280, 720)
UIS.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
player:SetAttribute("Noticed", nil)
frames(2)

local edgesTouched = 0
for _, name in { "Right", "Left", "Top", "Bottom" } do
	if juice:FindFirstChild(name) then
		edgesTouched += 1
	end
end
check(edgesTouched == 4, "directional damage vignette edges exist")

-- Weapons: equip a rifle and fire.
local tool = new("Tool", "Candy-Cane Rifle")
tool.Grip = CFrame.new()
tool:SetAttribute("ExpressWeapon", true)
tool:SetAttribute("WeaponId", "CandyCaneRifle")
tool:SetAttribute("Kind", "Hitscan")
tool:SetAttribute("Cooldown", 0.2)
tool:SetAttribute("Range", 320)
tool:SetAttribute("Magazine", 14)
tool:SetAttribute("Ammo", 14)
tool:SetAttribute("Reserve", 70)
local handle = new("Part", "Handle")
handle.CFrame = CFrame.new(3001, 6, 26)
handle.Parent = tool
local muzzle = new("Attachment", "Muzzle")
muzzle.Position = Vector3.new(0, 0, -1.8)
muzzle.Parent = handle
tool.Parent = player:FindFirstChildOfClass("Backpack")
task.wait()
tool.Parent = player.Character
tool.Equipped:Fire()
tool.Activated:Fire()
local fired
for _, entry in sentToServer do
	if entry.remote == "WeaponFire" then
		fired = entry.payload
	end
end
check(
	fired
		and typeof(fired.origin) == "Vector3"
		and typeof(fired.direction) == "Vector3"
		and fired.weaponId == "CandyCaneRifle",
	"WeaponFire payload matches the contract"
)
check(math.abs(fired.direction.Magnitude - 1) < 1e-4, "direction is a unit vector")
frames(30) -- automatic fire while held
local shots = 0
for _, entry in sentToServer do
	if entry.remote == "WeaponFire" then
		shots += 1
	end
end
check(shots >= 2, "holding the trigger keeps an automatic weapon firing (" .. shots .. ")")
tool.Deactivated:Fire()
tool:SetAttribute("ReloadEndsAt", Engine.clock + 0.5)
tool:SetAttribute("Reloading", true)
frames(8)
RunService.Heartbeat:Fire(1 / 60)
check(tool.Grip ~= CFrame.new(), "reload moves the rifle while the server magazine is locked")
frames(30)
RunService.Heartbeat:Fire(1 / 60)
tool:SetAttribute("Reloading", false)
check(tool.Grip == CFrame.new(), "reload restores the held grip")
check(playerGui.ExpressAmmo.Ammo.Text ~= "", "ammo readout shows while a magazine weapon is equipped")
tool.Unequipped:Fire()
tool.Parent = player:FindFirstChildOfClass("Backpack")

local spyglass = new("Tool", "Spyglass")
spyglass:SetAttribute("ExpressWeapon", true)
spyglass:SetAttribute("WeaponId", "Spyglass")
spyglass:SetAttribute("Kind", "Utility")
spyglass:SetAttribute("Cooldown", 0.4)
spyglass.Parent = player:FindFirstChildOfClass("Backpack")
spyglass.Parent = player.Character
spyglass.Equipped:Fire()
frames(16)
local priorView = camera.FieldOfView
spyglass.Activated:Fire()
RunService.__bound.ExpressGearCamera(1 / 60)
check(camera.FieldOfView == 28, "Spyglass activation zooms the camera")
local spyReadout = playerGui.ExpressAmmo:FindFirstChild("SpyglassReadout")
check(
	spyReadout ~= nil and spyReadout.Visible and string.find(spyReadout.Text, "SPYGLASS", 1, true),
	"Spyglass displays live rangefinder readout while zoomed"
)
spyglass.Unequipped:Fire()
check(camera.FieldOfView == priorView, "unequipping Spyglass restores the camera")
check(not spyReadout.Visible, "unequipping Spyglass hides rangefinder readout")
spyglass.Parent = player:FindFirstChildOfClass("Backpack")

-- Sack readout and the first-person cursor modal contract survive the style overhaul.
local sack = new("Tool", "Sack")
sack.Grip = CFrame.new()
sack:SetAttribute("WeaponId", "Sack")
sack:SetAttribute("SackCount", 3)
sack:SetAttribute("SackCapacity", 10)
local sackHandle = new("Part", "Handle")
sackHandle.Archivable = true
sackHandle.Parent = sack
local sackBelly = new("Part", "SackBelly")
sackBelly.Archivable = true
sackBelly.Size = Vector3.new(1.5, 1.1, 1.3)
sackBelly.Parent = sack
pcall(function()
	sackHandle.LocalTransparencyModifier = 1
end)
sack.Parent = player.Character
-- The player has scrolled all the way in: the camera sits on its focus (first person).
camera.CFrame = CFrame.new(3000, 8, 27)
camera.Focus = camera.CFrame
frames(2)
local firstPerson = playerGui.ExpressFirstPerson
check(
	firstPerson.SackCount.Visible
		and string.find(firstPerson.SackCount.Text, "3/10", 1, true)
		and string.find(firstPerson.SackCount.Text, "[###-------]", 1, true),
	"pixel Sack counter renders equipped count and capacity bar"
)
local sackView = camera:FindFirstChild("SackView")
check(
	sackView
		and sackView.Handle.Anchored
		and not sackView.Handle.CanQuery
		and sackHandle.LocalTransparencyModifier == 1,
	"the Sack uses a non-interactive camera model"
)
local packedWidth = sackView.SackBelly.Size.X
local beforeToss = sackView.Handle.CFrame
sack:SetAttribute("SackCount", 10)
sack.Grip *= CFrame.new(0, 0.2, -0.4)
frames(2)
check(
	sackView.SackBelly.Size.X > packedWidth and sackView.Handle.CFrame ~= beforeToss,
	"the Sack model shows fill and responds to the held grip"
)
local main = new("ScreenGui", "NorthPoleExpress")
main.Parent = playerGui
local modal = new("Frame", "ModalLayer")
modal.Visible = true
modal.Parent = main
frames(2)
check(
	player.CameraMode == roblox.Enum.CameraMode.Classic and not firstPerson.SackCount.Visible,
	"opening a modal unlocks the camera and hides first-person overlays"
)
check(not effects.Enabled, "effects step aside for a modal")
check(
	not camera:FindFirstChild("SackView") and sackHandle.LocalTransparencyModifier == 0,
	"the modal clears the first-person Sack model"
)
main:Destroy()
sack:Destroy()
frames(2)
check(
	player.CameraMode == roblox.Enum.CameraMode.Classic,
	"closing a modal keeps the free camera (players choose their own zoom; no forced first person)"
)
player.Character.Humanoid.MoveDirection = nil
frames(2)
check(#Engine.warnings == 0, "a nil MoveDirection remains safe in the headless engine")

-- Melee recovery restores the original grip exactly.
local shovel = new("Tool", "Snow Shovel")
shovel:SetAttribute("ExpressWeapon", true)
shovel:SetAttribute("WeaponId", "SnowShovel")
shovel:SetAttribute("Kind", "Melee")
shovel:SetAttribute("Cooldown", 0.5)
local restingGrip = CFrame.new(0, -0.25, 0)
shovel.Grip = restingGrip
shovel.Parent = player:FindFirstChildOfClass("Backpack")
shovel.Parent = player.Character
shovel.Equipped:Fire()
frames(30)
shovel.Activated:Fire()
Engine.clock += 0.1
RunService.Heartbeat:Fire(0.1)
check(shovel.Grip ~= restingGrip, "melee grip moves through the strike")
Engine.clock += 0.25
RunService.Heartbeat:Fire(0.25)
check(shovel.Grip == restingGrip, "melee recovery restores the resting grip")
shovel.Unequipped:Fire()
shovel:Destroy()

-- Dragging: the server hands us an item.
local item = new("Part", "Coal")
item.CFrame = CFrame.new(3000, 5, 20)
item:SetAttribute("Draggable", true)
item:SetAttribute("HeldBy", player.UserId)
local align = new("AlignPosition", "DragAlign")
align.Position = item.Position
align.Parent = item
local orient = new("AlignOrientation", "DragOrient")
orient.Parent = item
item.Parent = run.Items
frames(5)
check(
	(align.Position - Vector3.new(3000, 5, 20)).Magnitude > 0.1,
	"DragClient steers the held item's AlignPosition"
)
local cas = game:GetService("ContextActionService")
cas.__actions.ExpressWeld("ExpressWeld", roblox.Enum.UserInputState.Begin)
local welded
for _, entry in sentToServer do
	if entry.remote == "DragAction" and entry.payload.action == "Weld" then
		welded = entry.payload
	end
end
check(welded and welded.target == item, "Z sends DragAction Weld for the carried item")
local inputEnded = UIS.InputEnded
inputEnded:Fire({ UserInputType = roblox.Enum.UserInputType.MouseButton1 }, false)
local dropped = false
for _, entry in sentToServer do
	if entry.remote == "DragAction" and entry.payload.action == "Drop" then
		dropped = true
	end
end
check(dropped, "releasing the mouse drops the item")
cas.__actions.ExpressThrow("ExpressThrow", roblox.Enum.UserInputState.Begin)
local thrown
for _, entry in sentToServer do
	if entry.remote == "DragAction" and entry.payload.action == "Drop" and entry.payload.throw then
		thrown = entry.payload.throw
	end
end
check(
	typeof(thrown) == "Vector3" and math.abs(thrown.Magnitude - 55) < 0.01,
	"T throws the carried item straight ahead (Drop + throw velocity)"
)

-- Touch: taps grab loot; our carry buttons step aside for Core's touch panel.
do
	local touchCas = game:GetService("ContextActionService")
	for _, child in run.Items:GetChildren() do
		child:Destroy()
	end
	frames(2)
	player.Character:PivotTo(CFrame.new(3000, 6, 34))
	camera.CFrame = CFrame.lookAt(Vector3.new(3000, 7, 40), Vector3.new(3000, 5, 30))
	local loot = new("Part", "Coal")
	loot.Size = Vector3.new(2, 2, 2)
	loot.CFrame = CFrame.new(3000, 5, 30)
	loot:SetAttribute("Draggable", true)
	loot:SetAttribute("HeldBy", 0)
	loot.Parent = run.Items
	local beforeMouse = #sentToServer
	local mouseButton = { UserInputType = roblox.Enum.UserInputType.MouseButton1 }
	UIS.InputBegan:Fire(mouseButton, false)
	check(sentToServer[#sentToServer].payload.action == "Grab", "mouse sends Grab for the aimed depot item")
	UIS.InputEnded:Fire(mouseButton, false)
	check(
		#sentToServer == beforeMouse + 2 and sentToServer[#sentToServer].payload.action == "Drop",
		"a quick mouse release queues Drop even before the server's Grab acknowledgment"
	)
	UIS.InputEnded:Fire(mouseButton, false)
	check(#sentToServer == beforeMouse + 2, "a stray release does not send a second Drop")
	UIS.InputBegan:Fire(mouseButton, false)
	UIS.WindowFocusReleased:Fire()
	local focusDrop = sentToServer[#sentToServer]
	check(
		#sentToServer == beforeMouse + 4
			and focusDrop.payload.action == "Drop"
			and focusDrop.payload.throw == nil,
		"losing window focus releases a pending mouse grab without throwing"
	)

	UIS.TouchEnabled = true
	UIS.PreferredInput = roblox.Enum.PreferredInput.Touch
	local sentBefore = #sentToServer
	UIS.TouchTap:Fire({ Vector2.new(640, 360) }, false)
	local grabbed = sentToServer[#sentToServer]
	check(
		#sentToServer == sentBefore + 1
			and grabbed.payload.action == "Grab"
			and grabbed.payload.target == loot,
		"a tap grabs loot on touch"
	)
	UIS.TouchTap:Fire({ Vector2.new(640, 360) }, true)
	check(#sentToServer == sentBefore + 1, "taps the UI consumed are ignored")
	loot:SetAttribute("HeldBy", player.UserId)
	local lootAlign = new("AlignPosition", "DragAlign")
	lootAlign.Parent = loot
	frames(2)
	check(
		touchCas.__actions.ExpressWeldTouch ~= nil,
		"touch carry buttons appear while carrying (no other touch panel)"
	)
	local throwAction = touchCas.__actions.ExpressThrowTouch
	check(
		throwAction ~= nil
			and touchCas.__actions.ExpressPackTouch == nil
			and touchCas.__actions.ExpressFuelTouch == nil,
		"standalone touch exposes Throw/Weld/Drop while omitting Pack/Fuel buttons"
	)
	throwAction("ExpressThrowTouch", roblox.Enum.UserInputState.Begin)
	check(sentToServer[#sentToServer].payload.action == "Drop", "touch Throw sends Drop with velocity")
	local latePanel = new("Frame", "TouchControls")
	latePanel.Visible = true
	latePanel.Parent = playerGui
	frames(2)
	check(
		touchCas.__actions.ExpressWeldTouch == nil,
		"the shared touch panel replaces fallback buttons mid-carry"
	)
	latePanel.Visible = false
	frames(2)
	check(
		touchCas.__actions.ExpressWeldTouch ~= nil,
		"fallback buttons return if the shared panel closes mid-carry"
	)
	UIS.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
	frames(2)
	check(
		touchCas.__actions.ExpressWeldTouch == nil,
		"switching to mouse input hides touch buttons mid-carry"
	)
	UIS.PreferredInput = roblox.Enum.PreferredInput.Touch
	latePanel:Destroy()
	local modalGui = new("ScreenGui", "NorthPoleExpress")
	modalGui.Parent = playerGui
	local carryModal = new("Frame", "ModalLayer")
	carryModal.Visible = true
	carryModal.Parent = modalGui
	frames(2)
	check(touchCas.__actions.ExpressWeldTouch == nil, "fallback carry buttons yield to an open modal")
	modalGui:Destroy()
	loot:SetAttribute("HeldBy", 0)
	frames(2)
	check(touchCas.__actions.ExpressWeldTouch == nil, "touch carry buttons hide after dropping")
	local panel = new("Frame", "TouchControls")
	panel.Visible = true
	panel.Parent = playerGui
	loot:SetAttribute("HeldBy", player.UserId)
	frames(2)
	check(touchCas.__actions.ExpressWeldTouch == nil, "with Core's touch panel visible, ours stays hidden")
	panel:Destroy()

	for _, name in { "GuiService", "SoundService", "TextService" } do
		service(name)
	end
	for _, name in Engine.require(RS.Contracts.Remotes).Names do
		if not remotes:FindFirstChild(name) then
			new("RemoteEvent", name).Parent = remotes
		end
	end
	local makeEnv = Engine.makeEnv
	Engine.makeEnv = function(module)
		local env = makeEnv(module)
		local create = env.Instance.new
		env.Instance.new = function(className)
			local instance = create(className)
			instance.ZIndex = 1
			if className == "TextButton" then
				for _, event in { "MouseEnter", "MouseLeave", "SelectionGained", "SelectionLost" } do
					instance[event] = Engine.Signal.new(event)
				end
			end
			return instance
		end
		return env
	end
	local touchGui = new("ScreenGui", "TouchFixture")
	touchGui.AbsoluteSize = Vector2.new(390, 844)
	touchGui.Parent = playerGui
	UIS.PreferredInput = roblox.Enum.PreferredInput.Touch
	Engine.require(ui.MobileControlsClient).Start({
		Gui = touchGui,
		Active = function()
			return nil
		end,
		Changed = Engine.Signal.new("TouchModalChanged"),
	})
	RunService.Heartbeat:Fire(1 / 60)
	local corePanel = touchGui.TouchControls
	local grabOrDrop = corePanel.Interact:FindFirstChildOfClass("TextButton")
	check(corePanel.Visible and grabOrDrop.Text == "Drop", "Core touch controls label carried loot as Drop")
	local hasFuelButton = false
	for _, btn in corePanel.Interact:GetChildren() do
		if btn:IsA("TextButton") and (btn.Text == "Fuel" or btn.Text == "Burn") then
			hasFuelButton = true
		end
	end
	check(not hasFuelButton, "Core touch controls omit any Fuel/Burn button")
	grabOrDrop.Activated:Fire()
	local droppedPayload = sentToServer[#sentToServer].payload
	check(droppedPayload.action == "Drop", "Core Drop button releases carried physics loot")
	loot:SetAttribute("HeldBy", 0)
	frames(2)
	local touchSack = new("Tool", "TouchSack")
	touchSack:SetAttribute("WeaponId", "Sack")
	touchSack.Parent = player.Character
	RunService.Heartbeat:Fire(1 / 60)
	local unpack
	for _, button in corePanel.Train:GetChildren() do
		if button:IsA("TextButton") and button.Text == "Unpack" then
			unpack = button
		end
	end
	check(unpack ~= nil, "Core touch controls show Unpack for a Sack")
	game.Workspace.__camera = nil
	unpack.Activated:Fire()
	game.Workspace.__camera = camera
	check(
		sentToServer[#sentToServer].payload.action == "Unstore",
		"Core touch Unpack works independently of aim"
	)
	touchSack:Destroy()
	touchGui:Destroy()
	Engine.makeEnv = makeEnv
	UIS.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
	loot:Destroy()
	UIS.TouchEnabled = false
	frames(2)
end

-- Analog dash: the speed needle follows the train, and the seated driver gets an on-screen gauge.
do
	local GaugeDial = Engine.require(RS:WaitForChild("Utils"):WaitForChild("GaugeDial"))
	local plate = new("Part", "SpeedGauge")
	plate.Parent = loco
	local surface = new("SurfaceGui", "DialGui")
	surface.Parent = plate
	local dial = GaugeDial.Build(surface, "KM/H")
	local rest = dial.NeedleArm.Rotation
	run:SetAttribute("TrainSpeed", 55)
	frames(60)
	check(dial.NeedleArm.Rotation > rest + 100, "the dash speed needle swings up with the train")
	check(dial.Readout.Text == "198", `the dash reads km/h ({dial.Readout.Text})`)
	local seat = new("Seat", "DriverSeat")
	seat.Parent = loco
	player.Character.Humanoid.SeatPart = seat
	run:SetAttribute("Lever", 0.5)
	frames(2)
	local gauge = effects:FindFirstChild("DriverGauge")
	check(gauge ~= nil and gauge.Visible, "the seated driver sees an on-screen speedometer")
	check(gauge.Lever.Text == "THROTTLE 50%", `the driver gauge shows the throttle ({gauge.Lever.Text})`)
	player.Character.Humanoid.SeatPart = nil
	frames(2)
	check(not gauge.Visible, "the driver gauge hides after leaving the seat")
	seat:Destroy()
	plate:Destroy()
	run:SetAttribute("TrainSpeed", 0)
	run:SetAttribute("Lever", nil)
end

-- ClientDelta ride mode: the character follows the car it stands on.
run:SetAttribute("CarryMode", "ClientDelta")
player.Character:PivotTo(CFrame.new(3000, 6, 27))
local carry = RunService.__bound and RunService.__bound.TrainRideCarry
check(carry ~= nil, "the train carry runs in a render step before the camera")
carry(1 / 60)
local before = player.Character.HumanoidRootPart.Position
chassis.CFrame = chassis.CFrame + Vector3.new(0, 0, 4)
carry(1 / 60)
check(
	math.abs(player.Character.HumanoidRootPart.Position.Z - (before.Z + 4)) < 0.01,
	"ClientDelta keeps the rider on the moving car"
)
-- Mid-jump the probe finds nothing below, but the rider is still over the train: keep carrying.
player.Character:PivotTo(CFrame.new(3000, 19, before.Z + 4))
chassis.CFrame = chassis.CFrame + Vector3.new(0, 0, 4)
carry(1 / 60)
check(
	math.abs(player.Character.HumanoidRootPart.Position.Z - (before.Z + 8)) < 0.01,
	"ClientDelta keeps carrying a rider in the air above the train"
)
-- Off the side of the train, the airborne grace ends.
player.Character:PivotTo(CFrame.new(3020, 19, before.Z + 8))
chassis.CFrame = chassis.CFrame + Vector3.new(0, 0, 4)
carry(1 / 60)
check(
	math.abs(player.Character.HumanoidRootPart.Position.Z - (before.Z + 8)) < 0.01,
	"ClientDelta stops carrying a rider who jumped off the side"
)
player.Character:PivotTo(CFrame.new(3000, 6, before.Z + 12))
carry(1 / 60)
run:SetAttribute("CarryMode", "Conveyor")
chassis.CFrame = chassis.CFrame + Vector3.new(0, 0, 4)
carry(1 / 60)
check(
	math.abs(player.Character.HumanoidRootPart.Position.Z - (before.Z + 12)) < 0.01,
	"Conveyor mode leaves riding to the engine"
)
chassis.CFrame = chassis.CFrame - Vector3.new(0, 0, 16)

-- Leaving the run restores lighting and removes per-run notes.
fx.OnClientEvent:Fire({
	kind = "FieldNote",
	title = "LAST STOP",
	text = "This note belongs to the current run.",
})
frames(2)
player:SetAttribute("ExpressRunId", nil)
frames(5)
check(lighting.ClockTime == 18 and lighting.FogEnd == 1000, "lighting restored after the run")
check(camera:FindFirstChild("ExpressSnowfall") == nil, "snowfall removed after the run")
check(cowcatcher:FindFirstChild("CowcatcherSpray") == nil, "cowcatcher spray removed after the run")
check(effects:FindFirstChild("FieldNoteCard") == nil, "field notes clear when returning to the lobby")

-- Spectator camera when dead.
player:SetAttribute("ExpressRunId", "NPX-1-TEST")
player.Character.Humanoid.Health = 0
frames(5)
check(camera.CameraSubject ~= chassis, "spectator camera waits a moment before switching")
Engine.clock += 3
frames(5)
check(camera.CameraSubject == chassis, "with no crew left standing, the spectator follows the sleigh")
local spectate = effects:FindFirstChild("SpectateBanner")
check(
	spectate ~= nil and spectate.Visible and string.find(spectate.Text, "next Safe Stop", 1, true) ~= nil,
	"the spectator banner says when the player rejoins"
)

-- Sprint 3 weapon toss + camera brake/lightning juice checks.
local WeaponClient = Engine.require(gameplay.WeaponClient)
local TrainEffectsClient = Engine.require(gameplay.TrainEffectsClient)
check(type(WeaponClient.PlayToss) == "function", "WeaponClient.PlayToss exported")
check(
	type(TrainEffectsClient.FxHandlers.Brake) == "function"
		and type(TrainEffectsClient.FxHandlers.Lightning) == "function",
	"CameraJuiceClient registers Brake and Lightning FX handlers"
)
TrainEffectsClient.FxHandlers.Brake({})
TrainEffectsClient.FxHandlers.Lightning({})
local sackTool = new("Tool", "Sack")
sackTool:SetAttribute("ExpressWeapon", true)
sackTool:SetAttribute("WeaponId", "Sack")
sackTool.Parent = player.Character
pcall(function()
	sackTool.Grip = CFrame.new(0, 0, 0)
end)
WeaponClient.PlayToss(sackTool)
frames(10)
sackTool:Destroy()

-- Sprint 7 RouteTrackerClient live Night Event & Final Siege readout checks.
local RouteTrackerClient = Engine.require(gameplay.RouteTrackerClient)
run:SetAttribute("TownAheadName", "Frostbite")
run:SetAttribute("TownAheadMetres", 475)
local townText = RouteTrackerClient.Compose(run)
check(
	string.find(townText, "Frostbite", 1, true) and string.find(townText, "475 m ahead", 1, true),
	"route tracker shows an approaching town"
)
run:SetAttribute("TownAheadMetres", 25)
check(
	string.find(RouteTrackerClient.Compose(run), "Trackside", 1, true),
	"route tracker marks the town entrance"
)
run:SetAttribute("TownAheadName", nil)
run:SetAttribute("TownAheadMetres", nil)
run:SetAttribute("CrossingName", "Frostwater Creek")
run:SetAttribute("CrossingMetres", 0)
run:SetAttribute("CrossingKind", "River")
check(
	string.find(RouteTrackerClient.Compose(run), "On bridge", 1, true),
	"route tracker marks an active river crossing"
)
run:SetAttribute("CrossingName", "Icefang Tunnel")
run:SetAttribute("CrossingMetres", 175)
run:SetAttribute("CrossingKind", "Tunnel")
local approach = RouteTrackerClient.Compose(run)
check(
	string.find(approach, "Icefang Tunnel", 1, true) and string.find(approach, "175 m ahead", 1, true),
	"route tracker shows an approaching tunnel"
)
run:SetAttribute("CrossingName", nil)
run:SetAttribute("CrossingMetres", nil)
run:SetAttribute("CrossingKind", nil)
run:SetAttribute("NightEvent", "CracklingStorm")
check(
	string.find(RouteTrackerClient.Compose(run), "Crackling Storm", 1, true) ~= nil,
	"RouteTrackerClient displays active NightEvent"
)
run:SetAttribute("SiegeActive", true)
run:SetAttribute("SiegeProgress", 0.42)
run:SetAttribute("SiegeWave", 2)
run:SetAttribute("SiegePaused", true)
local siegeText = RouteTrackerClient.Compose(run)
check(
	string.find(siegeText, "DRAWBRIDGE SIEGE", 1, true) ~= nil
		and string.find(siegeText, "42%", 1, true) ~= nil
		and string.find(siegeText, "RETURN TO CRANK!", 1, true) ~= nil,
	"RouteTrackerClient displays Siege wave, progress, and paused warning"
)
run:SetAttribute("SiegeActive", false)
run:SetAttribute("SiegeOpened", true)
check(
	string.find(RouteTrackerClient.Compose(run), "DRAWBRIDGE OPEN!", 1, true) ~= nil,
	"RouteTrackerClient displays Drawbridge open banner"
)
run:SetAttribute("NightEvent", nil)
run:SetAttribute("SiegeActive", nil)
run:SetAttribute("SiegeProgress", nil)
run:SetAttribute("SiegeWave", nil)
run:SetAttribute("SiegePaused", nil)
run:SetAttribute("SiegeOpened", nil)

-- Sprint 8 DragClient loot inspection pill formatting checks.
local DragClient = Engine.require(gameplay.DragClient)
local fakeGold = new("Part", "GoldIngot")
fakeGold:SetAttribute("DisplayName", "Gold Ingot")
fakeGold:SetAttribute("SellValue", 120)
fakeGold:SetAttribute("FuelValue", 10)
fakeGold:SetAttribute("Weight", 12)
fakeGold:SetAttribute("Welded", true)
local carryDesc = DragClient.DescribeItem(fakeGold, true, false)
check(
	string.find(carryDesc, "Gold Ingot", 1, true) ~= nil
		and string.find(carryDesc, "$120 JB", 1, true) ~= nil
		and string.find(carryDesc, "+10 Fuel", 1, true) ~= nil
		and string.find(carryDesc, "12 lb", 1, true) ~= nil
		and string.find(carryDesc, "WELDED", 1, true) ~= nil
		and string.find(carryDesc, "[LMB] Drop", 1, true) ~= nil
		and string.find(carryDesc, "Put in Magic Stove", 1, true) ~= nil
		and string.find(carryDesc, "[G]", 1, true) == nil,
	"DragClient.DescribeItem formats carried loot metadata and physics stove hint"
)
local sackDesc = DragClient.DescribeItem(fakeGold, false, true)
check(
	string.find(sackDesc, "[F] Pack in Sack", 1, true) ~= nil,
	"DragClient.DescribeItem switches hint when Sack is equipped"
)
fakeGold:Destroy()

-- Consuming or destroying a carried item (e.g., Magic Stove burn) clears the drag tooltip immediately.
player.Character.Humanoid.Health = 100
local carriedCoal = new("Part", "Coal")
carriedCoal:SetAttribute("Draggable", true)
carriedCoal:SetAttribute("HeldBy", player.UserId)
carriedCoal:SetAttribute("DisplayName", "Coal Sack")
carriedCoal:SetAttribute("FuelValue", 25)
carriedCoal.Parent = run.Items
frames(2)
local tooltipGui = playerGui:FindFirstChild("ExpressDragTooltip", true)
local tip = tooltipGui and tooltipGui:FindFirstChild("Tip")
check(tip ~= nil and tip.Visible == true, "ExpressDragTooltip shows while holding Coal")
carriedCoal:Destroy()
frames(2)
check(
	tip ~= nil and tip.Visible == false,
	"ExpressDragTooltip hides immediately when carried Coal is consumed"
)

-- Sprint 9 critical Hitmarker popup & gold flash path.
fx.OnClientEvent:Fire({
	kind = "Hitmarker",
	killed = false,
	crit = true,
	position = Vector3.new(3000, 6, 20),
	amount = 75,
})
frames(2)
check(
	camera:FindFirstChild("ExpressPopup") ~= nil,
	"Hitmarker FX spawns a floating ExpressPopup damage number"
)
TrainEffectsClient.Toast(
	"2 travelers by the tracks asked for a ride to Candy Cane Junction. Stop to let them aboard!",
	"Info"
)
local wrappedToast = effects.Toasts:FindFirstChildOfClass("TextLabel")
check(
	wrappedToast ~= nil
		and wrappedToast.TextWrapped == true
		and wrappedToast.AutomaticSize == roblox.Enum.AutomaticSize.Y,
	"TrainEffectsClient.Toast uses wrapped AutomaticSize to prevent 2-line clipping"
)
local ParticleBudget = Engine.require(RS.Utils.ParticleBudget)
check(
	ParticleBudget.ScaleCount(100, 1) < ParticleBudget.ScaleCount(100, 10),
	"ParticleBudget scales effect emission cleanly across quality levels"
)

print(("\n%d client checks passed. %d warnings."):format(passed, #Engine.warnings))
for _, w in Engine.warnings do
	print("  warn: " .. w)
end
assert(#Engine.warnings == 0, "client warnings were logged")
