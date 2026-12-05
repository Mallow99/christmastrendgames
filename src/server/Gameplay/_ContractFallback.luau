--!strict
-- Contract shim for the North Pole Express gameplay modules.
--
-- Agent 2 owns `src/shared/Contracts/` and `ReplicatedStorage.Remotes`. Until that branch is merged (or if it
-- creates its remotes later than we start), this module finds each contract remote by name and creates any
-- that are missing, so every gameplay module resolves the same instances either way. It never renames or
-- replaces an instance that already exists, so whichever side runs first wins and the other reuses it.
--
-- Gameplay-only presentation traffic (tracers, toasts, telegraphs) does NOT go through the shared contract.
-- It uses `ReplicatedStorage.ExpressGameplay.ExpressFx`, which this module owns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ContractFallback = {}

ContractFallback.Title = "[🎄] North Pole Express"
ContractFallback.RemoteFolderName = "Remotes"
ContractFallback.FxFolderName = "ExpressGameplay"
ContractFallback.FxRemoteName = "ExpressFx"

-- Exactly the names in the shared contract. Do not add names here; extra channels go in ExpressGameplay.
ContractFallback.RemoteNames = table.freeze({
	"TrainControl",
	"DragAction",
	"WeaponFire",
	"RescueAction",
	"RunHudUpdate",
	"PlayerDowned",
	"RunEnded",
})

ContractFallback.TrainActions = table.freeze({ Throttle = true, Horn = true, BuyExtraCar = true })
ContractFallback.DragActions =
	table.freeze({ Grab = true, Drop = true, Weld = true, Fuel = true, Store = true, Unstore = true })
ContractFallback.RescueActions = table.freeze({ BoardPassenger = true, KickPassenger = true })

ContractFallback.Defaults = table.freeze({
	difficulty = "Normal",
	extraCars = 0,
	reviveWindowSec = 15,
	className = "Traveler",
})

local remoteNameSet: { [string]: boolean } = {}
for _, name in ContractFallback.RemoteNames do
	remoteNameSet[name] = true
end

local cache: { [string]: RemoteEvent } = {}

local function resolveFolder(name: string): Instance?
	local existing = ReplicatedStorage:FindFirstChild(name)
	if existing then
		return existing
	end
	if RunService:IsServer() then
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = ReplicatedStorage
		return folder
	end
	return ReplicatedStorage:WaitForChild(name, 15)
end

local function isRemote(instance: Instance?): boolean
	return instance ~= nil and (instance:IsA("RemoteEvent") or instance:IsA("UnreliableRemoteEvent"))
end

local function resolveRemote(folderName: string, name: string): RemoteEvent
	local key = folderName .. "/" .. name
	local cached = cache[key]
	if cached and cached.Parent then
		return cached
	end
	local folder = resolveFolder(folderName)
	assert(folder, `[ContractFallback] ReplicatedStorage.{folderName} is missing`)
	local found = folder:FindFirstChild(name)
	if not isRemote(found) then
		if RunService:IsServer() then
			if found then
				warn(
					`[ContractFallback] {key} exists but is a {found.ClassName}; leaving it and adding a RemoteEvent`
				)
			end
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
			found = remote
		else
			found = folder:WaitForChild(name, 15)
		end
	end
	assert(isRemote(found), `[ContractFallback] could not resolve {key}`)
	-- UnreliableRemoteEvent shares FireClient/OnServerEvent with RemoteEvent; callers only use those.
	local remote = (found :: any) :: RemoteEvent
	cache[key] = remote
	return remote
end

function ContractFallback.IsContractRemote(name: string): boolean
	return remoteNameSet[name] == true
end

function ContractFallback.GetRemote(name: string): RemoteEvent
	assert(remoteNameSet[name], `[ContractFallback] {name} is not part of the shared contract`)
	return resolveRemote(ContractFallback.RemoteFolderName, name)
end

function ContractFallback.GetRemotes(): { [string]: RemoteEvent }
	local remotes: { [string]: RemoteEvent } = {}
	for _, name in ContractFallback.RemoteNames do
		remotes[name] = ContractFallback.GetRemote(name)
	end
	return remotes
end

function ContractFallback.GetFxRemote(): RemoteEvent
	return resolveRemote(ContractFallback.FxFolderName, ContractFallback.FxRemoteName)
end

export type OnboardingStep = "DepartedDepot" | "FirstGiftOrCoal" | "FirstSafeStop"

-- Normalises StartRun options so every field is present and in range.
export type NormalizedOptions = {
	difficulty: string,
	extraCars: number,
	classMap: { [Player]: string },
	classesByUserId: { [number]: string },
	armoredCaboose: boolean,
	finish: ((Player, { [string]: any }) -> boolean)?,
	discoverNote: ((Player, string, string) -> boolean)?,
	recordNight: ((Player, number) -> boolean)?,
	recordOnboarding: ((Player, OnboardingStep) -> ())?,
}

-- Normalises StartRun options so every field is present and in range. Accepts both the overnight contract shape
-- ({difficulty, extraCars, classMap = {[Player]: id}}) and Agent 2's `Contracts.Types.RunOptions`
-- ({difficulty, classes = {[userId]: id}, startingPassengerCars, armoredCaboose, finish, recordNight}).
function ContractFallback.NormalizeOptions(options: any): NormalizedOptions
	local source = if type(options) == "table" then options else {}
	local difficulty = if type(source.difficulty) == "string"
		then source.difficulty
		else ContractFallback.Defaults.difficulty
	local extraCars = 0
	if type(source.extraCars) == "number" then
		extraCars = source.extraCars
	elseif type(source.startingPassengerCars) == "number" then
		extraCars = source.startingPassengerCars
	end
	if extraCars ~= extraCars then
		extraCars = 0
	end
	local classMap: { [Player]: string } = {}
	if type(source.classMap) == "table" then
		for key, value in source.classMap do
			if typeof(key) == "Instance" and key:IsA("Player") and type(value) == "string" then
				classMap[key] = value
			end
		end
	end
	local classesByUserId: { [number]: string } = {}
	if type(source.classes) == "table" then
		for key, value in source.classes do
			local userId = if type(key) == "number"
				then key
				elseif type(key) == "string" then tonumber(key)
				else nil
			if userId and type(value) == "string" then
				classesByUserId[userId] = value
			end
		end
	end
	return {
		difficulty = difficulty,
		extraCars = math.clamp(math.floor(extraCars), 0, 12),
		classMap = classMap,
		classesByUserId = classesByUserId,
		armoredCaboose = source.armoredCaboose == true,
		finish = if type(source.finish) == "function" then source.finish else nil,
		discoverNote = if type(source.discoverNote) == "function" then source.discoverNote else nil,
		recordNight = if type(source.recordNight) == "function" then source.recordNight else nil,
		recordOnboarding = if type(source.recordOnboarding) == "function"
			then source.recordOnboarding
			else nil,
	}
end

-- The class a player picked, from either map.
-- Both maps carry ClassConfig IDs (older gameplay names still resolve through ExpressConfig.ClassAliases).
function ContractFallback.ClassFor(options: NormalizedOptions, player: Player): string?
	local direct = options.classMap[player]
	if direct then
		return direct
	end
	local id = options.classesByUserId[player.UserId]
	if id then
		return id
	end
	return nil
end

return ContractFallback
