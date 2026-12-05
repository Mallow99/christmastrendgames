--!nocheck
-- Regression test for Studio client replication order:
-- ExpressClient and MainUiBootstrap must WaitForChild on shared ReplicatedStorage folders
-- and sibling PlayerScripts folders before requiring modules across folder boundaries.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local Engine = require("./support/ExpressEngine")

local ROOT = string.gsub(process.cwd, "/$", "")
local game = Engine.newGame()
game.PlaceId = 0
Engine.game = game
local new = Engine.Mock.new

local function service(name: string)
	local s = new(name, name)
	s.Parent = game
	game.__services[name] = s
	return s
end

local guiService = service("GuiService")
guiService.ReducedMotionEnabled = true
service("AvatarEditorService")
service("ContextActionService")
service("GroupService")
local prompts = service("ProximityPromptService")
prompts.PromptTriggered = Engine.Signal.new("PromptTriggered")
service("SocialService")
service("SoundService")
service("TextService")
service("TweenService")
game.Workspace.DescendantRemoving = Engine.Signal.new("DescendantRemoving")
local marketplace = service("MarketplaceService")
marketplace.PromptGamePassPurchaseFinished = Engine.Signal.new("PromptGamePassPurchaseFinished")
marketplace.PromptProductPurchaseFinished = Engine.Signal.new("PromptProductPurchaseFinished")
local uis = service("UserInputService")
uis.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
uis.MouseEnabled = true
uis.TouchEnabled = false

Engine.method("IsServer", function()
	return false
end, "RunService")
Engine.method("IsClient", function()
	return true
end, "RunService")
Engine.method("IsStudio", function()
	return true
end, "RunService")
Engine.method("GetPropertyChangedSignal", function(self, key)
	self.__propertySignals = self.__propertySignals or {}
	self.__propertySignals[key] = self.__propertySignals[key] or Engine.Signal.new(key)
	return self.__propertySignals[key]
end)
Engine.method("GetTextSize", function()
	return roblox.Vector2.new(120, 15)
end, "TextService")
Engine.method("Create", function(_, instance, _info, goals)
	local tween = new("Tween", "Tween")
	tween.__inst = instance
	tween.__goals = goals
	return tween
end, "TweenService")
Engine.method("FireServer", function() end, "RemoteEvent")
Engine.method("BindAction", function() end, "ContextActionService")
Engine.method("UnbindAction", function() end, "ContextActionService")
Engine.method("SetTitle", function() end, "ContextActionService")
Engine.method("SetPosition", function() end, "ContextActionService")
Engine.method("BindToRenderStep", function() end, "RunService")
Engine.method("GetMouseLocation", function()
	return roblox.Vector2.new(640, 360)
end, "UserInputService")

-- Yielding WaitForChild: polls until the child is replicated into `self`.
Engine.method("WaitForChild", function(self, name: string)
	local deadline = os.clock() + 2
	local child = self:FindFirstChild(name)
	while child == nil do
		assert(os.clock() < deadline, `WaitForChild({self.Name}, {name}) timed out`)
		task.wait()
		child = self:FindFirstChild(name)
	end
	return child
end)

local defaultIsA = new("Frame").IsA
Engine.method("IsA", function(self, className)
	if
		className == "GuiObject"
		and (
			self.ClassName == "TextButton"
			or self.ClassName == "TextBox"
			or self.ClassName == "ScrollingFrame"
		)
	then
		return true
	end
	return defaultIsA(self, className)
end)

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
		elseif className == "BindableEvent" then
			instance.Event = Engine.Signal.new("Event")
		end
		return instance
	end
	return env
end

local player = Engine.newPlayer(game, 515, "ReplicationTester")
game:GetService("Players").LocalPlayer = player
local playerGui = new("PlayerGui", "PlayerGui")
playerGui.Parent = player
Engine.method("GetMouse", function()
	return new("Mouse", "Mouse")
end, "Player")

local function buildGameplayFolder()
	local gameplay = new("Folder", "Gameplay")
	for _, entry in fs.readDir(ROOT .. "/src/client/Gameplay") do
		local name = string.gsub(string.gsub(entry, "%.client%.luau$", ""), "%.luau$", "")
		local mod =
			new(if string.match(entry, "%.client%.luau$") then "LocalScript" else "ModuleScript", name)
		mod.__path = ROOT .. "/src/client/Gameplay/" .. entry
		mod.Parent = gameplay
	end
	return gameplay
end

local function buildUiFolder()
	local ui = new("Folder", "UI")
	Engine.mount(ROOT .. "/src/client/UI", ui)
	for _, child in ui.__children do
		if child.Name == "MainUiBootstrap.client" then
			child.Name = "MainUiBootstrap"
		end
	end
	return ui
end

local function buildControllersFolder()
	local controllers = new("Folder", "Controllers")
	local soundMod = new("ModuleScript", "SoundController")
	soundMod.__path = ROOT .. "/src/client/Controllers/SoundController.luau"
	soundMod.Parent = controllers
	return controllers
end

local replicated = game:GetService("ReplicatedStorage")

-- Case 1: ExpressClient starts before ReplicatedStorage folders or UI exist.
local ps1 = new("Folder", "PlayerScripts")
ps1.Parent = player
local gameplay1 = buildGameplayFolder()
gameplay1.Parent = ps1
local ui1 = buildUiFolder()

local expressDone = false
local expressErr: any = nil
task.spawn(function()
	local ok, err = pcall(Engine.require, gameplay1.ExpressClient)
	if not ok then
		expressErr = err
	end
	expressDone = true
end)

task.wait()
assert(
	not expressDone and expressErr == nil,
	`ExpressClient should yield while dependencies replicate: {expressErr}`
)

-- Replicate ReplicatedStorage folders + Remotes, then UI folder.
Engine.mount(ROOT .. "/src/shared", replicated)
local remotes = new("Folder", "Remotes")
remotes.Parent = replicated
for _, name in Engine.require(replicated.Contracts.Remotes).Names do
	new("RemoteEvent", name).Parent = remotes
end
local fxFolder = new("Folder", "ExpressGameplay")
fxFolder.Parent = replicated
new("RemoteEvent", "ExpressFx").Parent = fxFolder

task.wait()
assert(
	not expressDone and expressErr == nil,
	`ExpressClient should yield until UI.PixelStyle arrives: {expressErr}`
)
ui1.Parent = ps1

for _ = 1, 20 do
	if expressDone then
		break
	end
	task.wait()
end
assert(expressErr == nil, `ExpressClient failed after delayed replication: {expressErr}`)
assert(
	expressDone and gameplay1.ExpressClient:GetAttribute("Ready") == true,
	"ExpressClient did not become Ready"
)

-- Case 2: MainUiBootstrap starts before Controllers and Gameplay arrive in PlayerScripts.
local ps2 = new("Folder", "PlayerScripts")
local ui2 = buildUiFolder()
ui2.Parent = ps2
local controllers2 = buildControllersFolder()
local gameplay2 = buildGameplayFolder()

local uiDone = false
local uiErr: any = nil
task.spawn(function()
	local ok, err = pcall(Engine.require, ui2.MainUiBootstrap)
	if not ok then
		uiErr = err
	end
	uiDone = true
end)

task.wait()
assert(
	not uiDone and uiErr == nil,
	`MainUiBootstrap should yield until Controllers and Gameplay arrive: {uiErr}`
)
controllers2.Parent = ps2
task.wait()
assert(not uiDone and uiErr == nil, `MainUiBootstrap should yield until Gameplay.DragClient arrives: {uiErr}`)
gameplay2.Parent = ps2

for _ = 1, 20 do
	if uiDone then
		break
	end
	task.wait()
end
assert(uiErr == nil, `MainUiBootstrap failed after delayed replication: {uiErr}`)
assert(uiDone and ui2.MainUiBootstrap:GetAttribute("Ready") == true, "MainUiBootstrap did not become Ready")

ui2.MainUiBootstrap.Destroying:Fire()
print("Express client startup order passed 4 checks")
process.exit(0)
