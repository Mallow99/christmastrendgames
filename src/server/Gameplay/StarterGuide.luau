--!strict
-- An optional departure walkthrough that tracks loading and fueling independently for the crew.
local ExpressConfig = require(script.Parent.ExpressConfig)
local RunUtil = require(script.Parent.RunUtil)

local Config = ExpressConfig.StarterGuide
local StarterGuide = {}

type Guide = {
	deadline: number,
	loaded: boolean,
	fueled: boolean,
}
local guides: { [RunUtil.Run]: Guide } = {}

local function publishStep(run: RunUtil.Run, guide: Guide)
	local step = if not guide.loaded then "Load" elseif not guide.fueled then "Fuel" else "Drive"
	run.folder:SetAttribute("StarterStep", step)
end

function StarterGuide.Stop(run: RunUtil.Run)
	local guide = guides[run]
	if not guide then
		return
	end
	guides[run] = nil
	run.folder:SetAttribute("StarterStep", nil)
end

function StarterGuide.Start(run: RunUtil.Run)
	local hasPresent = false
	for _, item in run.itemsFolder:GetChildren() do
		if item:IsA("BasePart") and item:GetAttribute("ItemId") == "Present" then
			hasPresent = true
			break
		end
	end
	if not hasPresent then
		return
	end
	local guide: Guide = {
		deadline = workspace:GetServerTimeNow() + Config.Duration,
		loaded = false,
		fueled = false,
	}
	guides[run] = guide
	publishStep(run, guide)
	run.cleaner:Add(function()
		StarterGuide.Stop(run)
	end)
end

function StarterGuide.RecordLoaded(run: RunUtil.Run)
	local guide = guides[run]
	if guide and not guide.loaded then
		guide.loaded = true
		publishStep(run, guide)
	end
end

function StarterGuide.RecordPickup(_run: RunUtil.Run, _itemId: any) end

function StarterGuide.RecordBurn(run: RunUtil.Run)
	local guide = guides[run]
	if guide and not guide.fueled then
		guide.fueled = true
		publishStep(run, guide)
	end
end

function StarterGuide.Step(run: RunUtil.Run)
	local guide = guides[run]
	if not guide then
		return
	end
	if
		math.abs(run.train.speed) >= Config.DepartureSpeed
		or workspace:GetServerTimeNow() >= guide.deadline
	then
		StarterGuide.Stop(run)
	end
end

return StarterGuide
