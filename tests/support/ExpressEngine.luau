--!nocheck
-- Minimal Roblox engine mock for headless runtime tests of North Pole Express server modules.
-- Real math types come from @lune/roblox; instances, signals, welds, humanoids and queries are emulated.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")
local roblox = require("@lune/roblox")

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

local Engine = {}
Engine.warnings = {}
Engine.fired = {} -- remote name -> list of {player, payload}
Engine.clock = 0

------------------------------------------------------------------ signals
local Connection = {}
Connection.__index = Connection
function Connection:Disconnect()
	self.Connected = false
	local list = self._signal._connections
	for i, c in list do
		if c == self then
			table.remove(list, i)
			break
		end
	end
end
local Signal = {}
Signal.__index = Signal
function Signal.new(name)
	return setmetatable({ _connections = {}, _name = name }, Signal)
end
function Signal:Connect(fn)
	local c =
		setmetatable({ Connected = true, _fn = fn, _signal = self, __mockConnection = true }, Connection)
	table.insert(self._connections, c)
	return c
end
function Signal:Once(fn)
	local c
	c = self:Connect(function(...)
		c:Disconnect()
		fn(...)
	end)
	return c
end
function Signal:Fire(...)
	for _, c in table.clone(self._connections) do
		if c.Connected then
			local ok, err = xpcall(c._fn, debug.traceback, ...)
			if not ok then
				table.insert(
					Engine.warnings,
					"SIGNAL ERROR (" .. tostring(self._name) .. "): " .. tostring(err)
				)
			end
		end
	end
end
function Signal:Wait()
	local thread = coroutine.running()
	local c
	c = self:Connect(function(...)
		c:Disconnect()
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end
Engine.Signal = Signal

------------------------------------------------------------------ classes
local SUPER = {
	Part = "BasePart",
	WedgePart = "BasePart",
	CornerWedgePart = "BasePart",
	Seat = "BasePart",
	Terrain = "BasePart",
	BasePart = "PVInstance",
	Model = "PVInstance",
	Workspace = "Model",
	PVInstance = "Instance",
	Motor6D = "JointInstance",
	JointInstance = "Instance",
	Tool = "BackpackItem",
	BackpackItem = "Instance",
	RemoteEvent = "Instance",
	UnreliableRemoteEvent = "Instance",
	PointLight = "Light",
	SpotLight = "Light",
	Light = "Instance",
	TextLabel = "GuiObject",
	Frame = "GuiObject",
	GuiObject = "Instance",
}
local SIGNALS = {
	Triggered = true,
	PromptButtonHoldBegan = true,
	Died = true,
	HealthChanged = true,
	Heartbeat = true,
	RenderStepped = true,
	Stepped = true,
	OnServerEvent = true,
	OnClientEvent = true,
	PlayerAdded = true,
	PlayerRemoving = true,
	CharacterAdded = true,
	CharacterRemoving = true,
	Activated = true,
	Deactivated = true,
	Equipped = true,
	Unequipped = true,
	ChildAdded = true,
	ChildRemoved = true,
	DescendantAdded = true,
	AncestryChanged = true,
	Destroying = true,
	Touched = true,
	Completed = true,
	AttributeChanged = true,
	InputBegan = true,
	InputEnded = true,
	InputChanged = true,
	WindowFocusReleased = true,
	TouchTap = true,
}
local DEFAULTS = {
	Anchored = false,
	CanCollide = true,
	CanQuery = true,
	CanTouch = true,
	Transparency = 0,
	Massless = false,
	Size = Vector3.new(4, 1, 2),
	CFrame = CFrame.new(),
	AssemblyLinearVelocity = Vector3.new(),
	-- Lighting and Atmosphere colours (always set on the real services).
	Ambient = roblox.Color3.fromRGB(70, 70, 70),
	OutdoorAmbient = roblox.Color3.fromRGB(127, 127, 127),
	ColorShift_Top = roblox.Color3.new(0, 0, 0),
	Decay = roblox.Color3.fromRGB(92, 60, 13),
	Health = 100,
	MaxHealth = 100,
	WalkSpeed = 16,
	JumpHeight = 7.2,
	HipHeight = 2,
	Enabled = true,
	C0 = CFrame.new(),
	C1 = CFrame.new(),
	Transform = CFrame.new(),
	SoundId = "",
	Rate = 0,
	Brightness = 1,
	Text = "",
	HoldDuration = 0,
	UserId = 0,
	DisplayName = "",
	CameraOffset = Vector3.new(),
	FieldOfView = 70,
	BackgroundTransparency = 0,
	TextTransparency = 0,
}

local function isA(className, target)
	local current = className
	while current do
		if current == target then
			return true
		end
		current = SUPER[current] or (if current ~= "Instance" then "Instance" else nil)
	end
	return false
end

local Mock = {}
Engine.Mock = Mock
local MockMT = {}
local methods = {}
local weldsByPart0 = setmetatable({}, { __mode = "k" })
local allParts = setmetatable({}, { __mode = "k" })
local humanoids = setmetatable({}, { __mode = "k" })
Engine.humanoids = humanoids
local idCounter = 0

function Engine.isMock(value)
	return type(value) == "table" and getmetatable(value) == MockMT
end

local function newInstance(className, name)
	idCounter += 1
	local self = setmetatable({
		__class = className,
		__props = { Name = name or className },
		__children = {},
		__parent = nil,
		__attrs = {},
		__signals = {},
		__attrSignals = {},
		__id = idCounter,
		__destroyed = false,
	}, MockMT)
	if isA(className, "BasePart") then
		allParts[self] = true
	end
	if className == "Humanoid" then
		humanoids[self] = true
	end
	return self
end
Mock.new = newInstance

local function getSignal(self, key)
	local s = self.__signals[key]
	if not s then
		s = Signal.new(self.__class .. "." .. key)
		self.__signals[key] = s
	end
	return s
end

local function propagate(part, depth)
	if depth > 12 then
		return
	end
	local list = weldsByPart0[part]
	if not list then
		return
	end
	local cf = rawget(part.__props, "CFrame") or CFrame.new()
	for weld in list do
		if not weld.__destroyed and weld.__props.Enabled ~= false and weld.__parent ~= nil then
			local part1 = weld.__props.Part1
			if part1 and part1 ~= part and not part1.__destroyed then
				local target
				if weld.__class == "Motor6D" then
					target = cf
						* (weld.__props.C0 or CFrame.new())
						* (weld.__props.C1 or CFrame.new()):Inverse()
				else
					target = cf * weld.__offset
				end
				part1.__props.CFrame = target
				propagate(part1, depth + 1)
			end
		end
	end
end

local function registerWeld(weld)
	local p0, p1 = weld.__props.Part0, weld.__props.Part1
	if not p0 or not p1 then
		return
	end
	if weld.__class ~= "Motor6D" then
		weld.__offset = (p0.__props.CFrame or CFrame.new()):ToObjectSpace(p1.__props.CFrame or CFrame.new())
	end
	weldsByPart0[p0] = weldsByPart0[p0] or setmetatable({}, { __mode = "k" })
	weldsByPart0[p0][weld] = true
end

MockMT.__index = function(self, key)
	local method = methods[key]
	if method and (method.class == nil or isA(self.__class, method.class)) then
		return method.fn
	end
	if key == "ClassName" then
		return self.__class
	elseif key == "Parent" then
		return self.__parent
	elseif key == "Position" and isA(self.__class, "BasePart") then
		return (self.__props.CFrame or CFrame.new()).Position
	elseif key == "Orientation" and isA(self.__class, "BasePart") then
		return Vector3.new()
	elseif (key == "WorldCFrame" or key == "WorldPosition") and self.__class == "Attachment" then
		local parentCF = self.__parent and self.__parent.__props.CFrame or CFrame.new()
		local world = parentCF
			* (
				self.__props.CFrame
				or (if self.__props.Position then CFrame.new(self.__props.Position) else CFrame.new())
			)
		return if key == "WorldCFrame" then world else world.Position
	elseif key == "Position" and self.__class == "Attachment" then
		return (self.__props.CFrame or CFrame.new()).Position
	elseif key == "Terrain" and self.__class == "Workspace" then
		return self.__terrain
	elseif key == "CurrentCamera" and self.__class == "Workspace" then
		return self.__camera
	end
	if SIGNALS[key] then
		return getSignal(self, key)
	end
	local value = self.__props[key]
	if value ~= nil then
		return value
	end
	for _, child in self.__children do
		if child.__props.Name == key then
			return child
		end
	end
	return DEFAULTS[key]
end

local function setParent(self, parent)
	if self.__destroyed and parent ~= nil then
		error("The Parent property of " .. self.__props.Name .. " is locked")
	end
	local old = self.__parent
	if old == parent then
		return
	end
	if old then
		for i, child in old.__children do
			if child == self then
				table.remove(old.__children, i)
				break
			end
		end
		if old.__signals.ChildRemoved then
			old.__signals.ChildRemoved:Fire(self)
		end
	end
	self.__parent = parent
	if parent then
		table.insert(parent.__children, self)
		if parent.__signals.ChildAdded then
			parent.__signals.ChildAdded:Fire(self)
		end
	end
	if self.__class == "WeldConstraint" or self.__class == "Motor6D" then
		registerWeld(self)
	end
end

MockMT.__newindex = function(self, key, value)
	if key == "Parent" then
		setParent(self, value)
		return
	end
	if key == "Position" and isA(self.__class, "BasePart") then
		local cf = self.__props.CFrame or CFrame.new()
		self.__props.CFrame = cf - cf.Position + value
		propagate(self, 0)
		return
	end
	if key == "Position" and self.__class == "Attachment" then
		self.__props.CFrame = CFrame.new(value)
		return
	end
	if key == "Health" and self.__class == "Humanoid" then
		local maxHealth = self.__props.MaxHealth or 100
		local old = self.__props.Health or maxHealth
		local new = math.clamp(value, 0, maxHealth)
		self.__props.Health = new
		if new ~= old then
			getSignal(self, "HealthChanged"):Fire(new)
		end
		if new <= 0 and not self.__dead then
			self.__dead = true
			getSignal(self, "Died"):Fire()
		end
		return
	end
	if key == "Character" and self.__class == "Player" then
		self.__props.Character = value
		return
	end
	local previous = self.__props[key]
	self.__props[key] = value
	local propertySignals = self.__props.__propertySignals
	if propertySignals and propertySignals[key] and previous ~= value then
		propertySignals[key]:Fire()
	end
	if key == "CFrame" and isA(self.__class, "BasePart") then
		propagate(self, 0)
	elseif
		(key == "Part0" or key == "Part1" or key == "C0" or key == "C1")
		and (self.__class == "WeldConstraint" or self.__class == "Motor6D")
	then
		registerWeld(self)
	end
end

MockMT.__tostring = function(self)
	return self.__class .. "(" .. tostring(self.__props.Name) .. ")"
end

local function method(name, fn, class)
	methods[name] = { fn = fn, class = class }
end
Engine.method = method

-- Property change signals fire when a script sets the property (tests can still fire them by hand).
method("GetPropertyChangedSignal", function(self, key)
	self.__propertySignals = self.__propertySignals or {}
	self.__propertySignals[key] = self.__propertySignals[key] or Signal.new(key)
	return self.__propertySignals[key]
end)

method("GetChildren", function(self)
	return table.clone(self.__children)
end)
method("GetDescendants", function(self)
	local out = {}
	local function walk(node)
		for _, child in node.__children do
			table.insert(out, child)
			walk(child)
		end
	end
	walk(self)
	return out
end)
method("FindFirstChild", function(self, name, recursive)
	for _, child in self.__children do
		if child.__props.Name == name then
			return child
		end
	end
	if recursive then
		for _, child in self.__children do
			local found = child:FindFirstChild(name, true)
			if found then
				return found
			end
		end
	end
	return nil
end)
method("WaitForChild", function(self, name)
	return self:FindFirstChild(name)
end)
method("FindFirstChildOfClass", function(self, className)
	for _, child in self.__children do
		if child.__class == className then
			return child
		end
	end
	return nil
end)
method("FindFirstChildWhichIsA", function(self, className)
	for _, child in self.__children do
		if isA(child.__class, className) then
			return child
		end
	end
	return nil
end)
method("FindFirstAncestorOfClass", function(self, className)
	local current = self.__parent
	while current do
		if current.__class == className then
			return current
		end
		current = current.__parent
	end
	return nil
end)
method("IsA", function(self, className)
	return isA(self.__class, className)
end)
method("IsDescendantOf", function(self, ancestor)
	local current = self.__parent
	while current do
		if current == ancestor then
			return true
		end
		current = current.__parent
	end
	return false
end)
method("GetFullName", function(self)
	local names = {}
	local current = self
	while current do
		table.insert(names, 1, current.__props.Name)
		current = current.__parent
	end
	return table.concat(names, ".")
end)
method("Destroy", function(self)
	if self.__destroyed then
		return
	end
	for _, child in table.clone(self.__children) do
		child:Destroy()
	end
	if self.__signals.Destroying then
		self.__signals.Destroying:Fire()
	end
	setParent(self, nil)
	self.__destroyed = true
	for _, signal in self.__signals do
		table.clear(signal._connections)
	end
	allParts[self] = nil
	humanoids[self] = nil
end)
method("ClearAllChildren", function(self)
	for _, child in table.clone(self.__children) do
		child:Destroy()
	end
end)
method("SetAttribute", function(self, key, value)
	assert(type(key) == "string", "attribute key must be a string")
	local t = typeof(value)
	assert(
		value == nil
			or t == "string"
			or t == "number"
			or t == "boolean"
			or t == "Vector3"
			or t == "CFrame"
			or t == "Color3",
		"unsupported attribute type " .. t .. " for " .. key
	)
	if self.__attrs[key] ~= value then
		self.__attrs[key] = value
		if self.__attrSignals[key] then
			self.__attrSignals[key]:Fire()
		end
		if self.__signals.AttributeChanged then
			self.__signals.AttributeChanged:Fire(key)
		end
	end
end)
method("GetAttribute", function(self, key)
	return self.__attrs[key]
end)
method("GetAttributes", function(self)
	return table.clone(self.__attrs)
end)
method("GetAttributeChangedSignal", function(self, key)
	local s = self.__attrSignals[key]
	if not s then
		s = Signal.new("Attr." .. key)
		self.__attrSignals[key] = s
	end
	return s
end)
method("GetPivot", function(self)
	if self.__class == "Model" then
		local primary = self.__props.PrimaryPart
		if primary then
			return primary.__props.CFrame or CFrame.new()
		end
		for _, d in self:GetDescendants() do
			if isA(d.__class, "BasePart") then
				return d.__props.CFrame or CFrame.new()
			end
		end
		return CFrame.new()
	end
	return self.__props.CFrame or CFrame.new()
end)
method("PivotTo", function(self, target)
	if isA(self.__class, "BasePart") then
		self.CFrame = target
		return
	end
	local current = self:GetPivot()
	local delta = target * current:Inverse()
	for _, d in self:GetDescendants() do
		if isA(d.__class, "BasePart") then
			d.__props.CFrame = delta * (d.__props.CFrame or CFrame.new())
		end
	end
end)
method("SetNetworkOwner", function(self, owner)
	self.__networkOwner = owner
end, "BasePart")
method("SetNetworkOwnershipAuto", function() end, "BasePart")
method("MoveTo", function(self, target)
	self.__moveTarget = target
end, "Humanoid")
method("TakeDamage", function(self, amount)
	self.Health = (self.__props.Health or 100) - amount
end, "Humanoid")
method("UnequipTools", function(self)
	local character = self.__parent
	local player = character and character.__player
	if player then
		local backpack = player:FindFirstChildOfClass("Backpack")
		for _, child in character:GetChildren() do
			if child.__class == "Tool" and backpack then
				child.Parent = backpack
			end
		end
	end
end, "Humanoid")
method("Emit", function() end)
method("Play", function(self)
	if self.__goals then
		for key, value in self.__goals do
			self.__inst[key] = value
		end
		getSignal(self, "Completed"):Fire()
	end
end)
method("Stop", function() end)
method("FireClient", function(self, player, payload)
	local log = Engine.fired[self.__props.Name] or {}
	Engine.fired[self.__props.Name] = log
	table.insert(log, { player = player, payload = payload })
end, "RemoteEvent")
method("FireAllClients", function(self, payload)
	local log = Engine.fired[self.__props.Name] or {}
	Engine.fired[self.__props.Name] = log
	table.insert(log, { player = "all", payload = payload })
end, "RemoteEvent")
method("FillBlock", function(self)
	self.__fills = (self.__fills or 0) + 1
end, "Terrain")
method("FillBall", function(self)
	self.__fills = (self.__fills or 0) + 1
end, "Terrain")

------------------------------------------------------------------ queries
local function filtered(part, params)
	if not params then
		return true
	end
	local list = params.FilterDescendantsInstances or {}
	local inList = false
	for _, item in list do
		if part == item or part:IsDescendantOf(item) then
			inList = true
			break
		end
	end
	if params.FilterType == roblox.Enum.RaycastFilterType.Include then
		return inList
	end
	return not inList
end

local function rayBox(origin, dir, cf, size)
	local o = cf:PointToObjectSpace(origin)
	local d = cf:VectorToObjectSpace(dir)
	local half = size / 2
	local tmin, tmax = -math.huge, math.huge
	for _, axis in { "X", "Y", "Z" } do
		local oa, da, h = o[axis], d[axis], half[axis]
		if math.abs(da) < 1e-9 then
			if oa < -h or oa > h then
				return nil
			end
		else
			local t1, t2 = (-h - oa) / da, (h - oa) / da
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tmin, tmax = math.max(tmin, t1), math.min(tmax, t2)
			if tmin > tmax then
				return nil
			end
		end
	end
	if tmax < 0 then
		return nil
	end
	return math.max(tmin, 0)
end

function Engine.raycast(_, origin, direction, params)
	local best, bestT = nil, math.huge
	for part in allParts do
		if
			part.__parent
			and not part.__destroyed
			and part.__props.CanQuery ~= false
			and part.__class ~= "Terrain"
		then
			if filtered(part, params) then
				local t = rayBox(
					origin,
					direction,
					part.__props.CFrame or CFrame.new(),
					part.__props.Size or DEFAULTS.Size
				)
				if t and t <= 1 and t < bestT then
					best, bestT = part, t
				end
			end
		end
	end
	if not best then
		return nil
	end
	return {
		Instance = best,
		Position = origin + direction * bestT,
		Normal = Vector3.new(0, 1, 0),
		Distance = direction.Magnitude * bestT,
	}
end

function Engine.partsInBox(_, cf, size, params)
	local out = {}
	for part in allParts do
		if part.__parent and not part.__destroyed and filtered(part, params) then
			local p = cf:PointToObjectSpace((part.__props.CFrame or CFrame.new()).Position)
			if
				math.abs(p.X) <= size.X / 2
				and math.abs(p.Y) <= size.Y / 2
				and math.abs(p.Z) <= size.Z / 2
			then
				table.insert(out, part)
			end
		end
	end
	return out
end

------------------------------------------------------------------ datamodel
function Engine.newGame()
	local game = newInstance("DataModel", "Game")
	local services = {}
	local function service(name, className)
		local s = newInstance(className or name, name)
		s.Parent = game
		services[name] = s
		return s
	end
	local ws = service("Workspace")
	ws.__terrain = newInstance("Terrain", "Terrain")
	ws.__terrain.Parent = ws
	ws.__camera = newInstance("Camera", "Camera")
	service("ReplicatedStorage")
	service("ServerScriptService")
	service("ServerStorage")
	local lighting = service("Lighting")
	local atmosphere = newInstance("Atmosphere", "Atmosphere")
	atmosphere.__props.Color = roblox.Color3.fromRGB(199, 199, 199)
	atmosphere.__props.Density = 0.3
	atmosphere.__props.Haze = 0
	atmosphere.Parent = lighting
	service("Players")
	service("RunService")
	service("Debris")
	service("TweenService")
	service("HttpService")
	game.__services = services
	return game
end

method("GetBoundingBox", function(self)
	-- Axis-aligned approximation (enough for presentation code under test).
	local lo, hi
	for _, d in self:GetDescendants() do
		if isA(d.__class, "BasePart") then
			local cf = d.__props.CFrame or CFrame.new()
			local half = (d.__props.Size or Vector3.new(4, 1, 2)) / 2
			local a, b = cf.Position - half, cf.Position + half
			lo = if lo then Vector3.new(math.min(lo.X, a.X), math.min(lo.Y, a.Y), math.min(lo.Z, a.Z)) else a
			hi = if hi then Vector3.new(math.max(hi.X, b.X), math.max(hi.Y, b.Y), math.max(hi.Z, b.Z)) else b
		end
	end
	if not lo then
		return CFrame.new(), Vector3.zero
	end
	return CFrame.new((lo + hi) / 2), hi - lo
end, "Model")

-- Deep copy of an instance tree: properties and attributes (references to instances inside the tree are remapped),
-- no signals or welds.
method("Clone", function(self)
	-- A test may plug in its own Clone on one instance (tests/ExpressBridge's lantern template).
	local custom = rawget(self.__props, "Clone")
	if type(custom) == "function" then
		return custom(self)
	end
	local map = {}
	local function copy(node)
		local twin = newInstance(node.__class, node.__props.Name)
		map[node] = twin
		for key, value in node.__props do
			if key ~= "Parent" then
				twin.__props[key] = value
			end
		end
		for key, value in node.__attrs do
			twin.__attrs[key] = value
		end
		for _, child in node.__children do
			copy(child).Parent = twin
		end
		return twin
	end
	local root = copy(self)
	for original, twin in map do
		for key, value in original.__props do
			if type(value) == "table" and map[value] then
				twin.__props[key] = map[value]
			end
		end
	end
	return root
end)
method("GetExtentsSize", function(self)
	local _, size = self:GetBoundingBox()
	return size
end, "Model")
method("GetScale", function(self)
	return self.__scale or 1
end, "Model")
-- Uniform scale about the pivot (positions and sizes), like Model:ScaleTo.
method("ScaleTo", function(self, scale)
	local ratio = scale / (self.__scale or 1)
	local pivot = self:GetPivot()
	for _, d in self:GetDescendants() do
		if isA(d.__class, "BasePart") then
			local cf = d.__props.CFrame or CFrame.new()
			local offset = pivot:ToObjectSpace(cf)
			d.__props.CFrame = pivot * (CFrame.new(offset.Position * ratio) * offset.Rotation)
			d.__props.Size = (d.__props.Size or Vector3.new(4, 1, 2)) * ratio
		end
	end
	self.__scale = scale
end, "Model")

method("GetService", function(self, name)
	local s = self.__services[name]
	assert(s, "service " .. tostring(name) .. " not mocked")
	return s
end, "DataModel")
method("BindToClose", function() end, "DataModel")
method("GenerateGUID", function()
	idCounter += 1
	return string.format("GUID-%08d", idCounter)
end, "HttpService")
method("IsServer", function()
	return true
end, "RunService")
method("IsClient", function()
	return false
end, "RunService")
method("IsStudio", function()
	return false
end, "RunService")
method("GetPlayers", function(self)
	local out = {}
	for _, child in self.__children do
		if child.__class == "Player" then
			table.insert(out, child)
		end
	end
	return out
end, "Players")
method("Raycast", Engine.raycast, "Workspace")
method("GetPartBoundsInBox", Engine.partsInBox, "Workspace")
method("GetServerTimeNow", function()
	return Engine.clock
end, "Workspace")
method("AddItem", function(_, instance, seconds)
	task.delay(seconds or 0, function()
		instance:Destroy()
	end)
end, "Debris")

------------------------------------------------------------------ players
function Engine.newPlayer(game, userId, name)
	local player = newInstance("Player", name)
	player.__props.UserId = userId
	player.__props.DisplayName = name
	local backpack = newInstance("Backpack", "Backpack")
	backpack.Parent = player
	player.Parent = game:GetService("Players")
	return player
end

method("LoadCharacterAsync", function(self)
	local game = Engine.game
	local old = self.__props.Character
	if old then
		old:Destroy()
	end
	local character = newInstance("Model", self.__props.Name)
	character.__player = self
	local root = newInstance("Part", "HumanoidRootPart")
	root.Size = Vector3.new(2, 2, 1)
	root.CFrame = CFrame.new(0, 50, 0)
	root.Parent = character
	local head = newInstance("Part", "Head")
	head.Size = Vector3.new(2, 1, 1)
	head.CFrame = CFrame.new(0, 51.5, 0)
	head.Parent = character
	local neck = newInstance("Motor6D", "Neck")
	neck.Part0 = root
	neck.Part1 = head
	neck.C0 = CFrame.new(0, 1.5, 0)
	neck.Parent = root
	local humanoid = newInstance("Humanoid", "Humanoid")
	humanoid.Parent = character
	character.PrimaryPart = root
	character.Parent = game:GetService("Workspace")
	-- Fresh backpack per life, like Roblox.
	local backpack = self:FindFirstChildOfClass("Backpack")
	if backpack then
		backpack:Destroy()
	end
	local newBackpack = newInstance("Backpack", "Backpack")
	newBackpack.Parent = self
	self.__props.Character = character
	getSignal(self, "CharacterAdded"):Fire(character)
end, "Player")

-- Equip a tool from the backpack onto the character.
function Engine.equip(player, weaponId)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.__props.Character
	for _, tool in backpack:GetChildren() do
		if tool.__attrs.WeaponId == weaponId then
			for _, held in character:GetChildren() do
				if held.__class == "Tool" then
					held.Parent = backpack
				end
			end
			tool.Parent = character
			return tool
		end
	end
	return nil
end

------------------------------------------------------------------ physics-ish step
function Engine.stepPhysics(dt)
	for humanoid in humanoids do
		local character = humanoid.__parent
		local target = humanoid.__moveTarget
		if
			character
			and target
			and not humanoid.__frozen -- tests pin a humanoid in place to simulate it walking into a wall
			and not humanoid.__dead
			and (humanoid.__props.Health or 100) > 0
		then
			local root = character:FindFirstChild("HumanoidRootPart")
			if root then
				local pos = root.Position
				local flat = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
				local stepLen = math.min(flat.Magnitude, (humanoid.__props.WalkSpeed or 16) * dt)
				if stepLen > 0.01 then
					character:PivotTo(root.__props.CFrame + flat.Unit * stepLen)
				end
			end
		end
	end
	-- Held items follow their AlignPosition target.
	for part in allParts do
		if part.__parent and not part.__destroyed then
			local align = part:FindFirstChild("DragAlign")
			if align then
				part.CFrame = CFrame.new(align.__props.Position or part.Position)
			end
		end
	end
end

------------------------------------------------------------------ module loader
local cache = {}
local loading = {}

-- Resolves Luau string requires ("./Sibling", "../Folder/Module") relative to a script, as Roblox does.
function Engine.resolveString(script, path)
	local current = script.Parent
	local segments = string.split(path, "/")
	for index, segment in segments do
		if segment == "." then
			continue
		elseif segment == ".." then
			current = current.Parent
		else
			local name = if index == #segments then string.gsub(segment, "%.luau?$", "") else segment
			current = current:FindFirstChild(name)
		end
		assert(current, "string require not found: " .. path .. " from " .. script:GetFullName())
	end
	return current
end

-- Mounts a source directory (as Rojo would) under `parent`.
function Engine.mount(dir, parent)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			local folder = newInstance("Folder", entry)
			folder.Parent = parent
			Engine.mount(path, folder)
		elseif string.match(entry, "%.luau$") then
			local name = string.gsub(
				string.gsub(string.gsub(entry, "%.server%.luau$", ""), "%.client%.luau$", ""),
				"%.luau$",
				""
			)
			local className = if string.match(entry, "%.server%.luau$")
				then "Script"
				elseif string.match(entry, "%.client%.luau$") then "LocalScript"
				else "ModuleScript"
			local module = newInstance(className, name)
			module.__path = path
			module.Parent = parent
		end
	end
end

function Engine.buildTree(game, root)
	Engine.mount(root .. "/src/server", game:GetService("ServerScriptService"))
	Engine.mount(root .. "/src/shared", game:GetService("ReplicatedStorage"))
end

local function mockTypeof(value)
	if Engine.isMock(value) then
		return "Instance"
	end
	if type(value) == "table" and rawget(value, "__mockConnection") then
		return "RBXScriptConnection"
	end
	return typeof(value)
end

local MockRandom = {}
MockRandom.__index = MockRandom
function MockRandom.new(seed)
	local state = (seed or os.time()) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return setmetatable({ _state = state }, MockRandom)
end
function MockRandom:_next()
	self._state = (self._state * 16807) % 2147483647
	return self._state / 2147483647
end
function MockRandom:NextNumber(min, max)
	local r = self:_next()
	if min then
		return min + (max - min) * r
	end
	return r
end
function MockRandom:NextInteger(min, max)
	return math.floor(min + (max - min + 1) * self:_next())
end

Engine.Random = MockRandom

local function params()
	return { FilterType = roblox.Enum.RaycastFilterType.Exclude, FilterDescendantsInstances = {} }
end

function Engine.makeEnv(script)
	local env = {
		game = Engine.game,
		workspace = Engine.game:GetService("Workspace"),
		script = script,
		Instance = {
			new = function(className)
				return newInstance(className)
			end,
		},
		typeof = mockTypeof,
		warn = function(...)
			local parts = {}
			for i = 1, select("#", ...) do
				table.insert(parts, tostring((select(i, ...))))
			end
			table.insert(Engine.warnings, table.concat(parts, " "))
		end,
		print = print,
		task = task,
		os = {
			clock = function()
				return Engine.clock
			end,
			time = os.time,
			date = os.date,
		},
		Random = MockRandom,
		RaycastParams = { new = params },
		OverlapParams = { new = params },
		TweenInfo = {
			new = function(...)
				return { ... }
			end,
		},
	}
	for name, value in roblox do
		if type(name) == "string" and string.match(name, "^%u") and name ~= "Instance" then
			env[name] = value
		end
	end
	env.math, env.string, env.table, env.coroutine = math, string, table, coroutine
	env.utf8, env.bit32, env.buffer, env.debug = utf8, bit32, buffer, debug
	env.pairs, env.ipairs, env.next, env.select = pairs, ipairs, next, select
	env.type, env.tostring, env.tonumber = type, tostring, tonumber
	env.pcall, env.xpcall, env.error, env.assert = pcall, xpcall, error, assert
	env.rawget, env.rawset, env.rawequal, env.rawlen = rawget, rawset, rawequal, rawlen
	env.setmetatable, env.getmetatable = setmetatable, getmetatable
	env.require = function(target)
		if type(target) == "string" then
			return Engine.require(Engine.resolveString(script, target))
		end
		return Engine.require(target)
	end
	return env
end

function Engine.require(module)
	assert(
		Engine.isMock(module) and module.__path,
		"require target is not a mocked ModuleScript: " .. tostring(module)
	)
	if cache[module] ~= nil then
		return cache[module]
	end
	assert(not loading[module], "require cycle at " .. module:GetFullName())
	loading[module] = true
	local source = fs.readFile(module.__path)
	local fn = luau.load(source, { debugName = module.__path, environment = Engine.makeEnv(module) })
	local result = fn()
	loading[module] = nil
	cache[module] = result
	return result
end

return Engine
