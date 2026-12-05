--!strict

local ParticleBudget = {
	LobbyEmitterName = "MidnightFirework",
	LobbyBurstAtAttribute = "ExpressParticleBurstAt",
	LobbyBurstCount = 26,
}
local automaticQuality = 5

function ParticleBudget.GetQuality(): number
	local ok, quality = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	return if ok and type(quality) == "number" and quality > 0 then quality else automaticQuality
end

function ParticleBudget.ScaleCount(count: number, quality: number?): number
	if not (count >= 1 and count < math.huge) then
		return 0
	end
	local level = quality or ParticleBudget.GetQuality()
	if not (level > 0 and level < math.huge) then
		level = automaticQuality
	end
	local ratio = 0.25 + (math.clamp(level, 1, 10) - 1) / 12
	return math.clamp(math.round(count * ratio), 1, math.floor(count))
end

function ParticleBudget.Emit(emitter: ParticleEmitter, count: number)
	local scaled = ParticleBudget.ScaleCount(count)
	if scaled > 0 then
		emitter:Emit(scaled)
	end
end

function ParticleBudget.StartLobbyFireworks(): () -> ()
	local observed: { [Instance]: RBXScriptConnection } = {}

	local function watch(object: Instance)
		if
			object.Name ~= ParticleBudget.LobbyEmitterName
			or not object:IsA("ParticleEmitter")
			or observed[object]
		then
			return
		end
		local emitter = object
		local lastBurst = 0
		local function burst()
			local at = emitter:GetAttribute(ParticleBudget.LobbyBurstAtAttribute)
			if type(at) ~= "number" or not (at > lastBurst) then
				return
			end
			lastBurst = at
			local age = workspace:GetServerTimeNow() - at
			if age >= -0.25 and age < 1.5 then
				ParticleBudget.Emit(emitter, ParticleBudget.LobbyBurstCount)
			end
		end
		observed[object] =
			emitter:GetAttributeChangedSignal(ParticleBudget.LobbyBurstAtAttribute):Connect(burst)
		burst()
	end

	local function unwatch(object: Instance)
		local connection = observed[object]
		if connection then
			connection:Disconnect()
			observed[object] = nil
		end
	end

	local added = workspace.DescendantAdded:Connect(watch)
	local removing = workspace.DescendantRemoving:Connect(unwatch)
	for _, descendant in workspace:GetDescendants() do
		watch(descendant)
	end
	return function()
		added:Disconnect()
		removing:Disconnect()
		for _, connection in observed do
			connection:Disconnect()
		end
		table.clear(observed)
	end
end

return table.freeze(ParticleBudget)
