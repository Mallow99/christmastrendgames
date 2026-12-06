--!strict
-- A short, optional departure walkthrough: Load presents -> Put coal in Magic Stove -> Drive.
local ExpressConfig = require(script.Parent.ExpressConfig)
local RunUtil = require(script.Parent.RunUtil)

local Config = ExpressConfig.StarterGuide
local StarterGuide = {}

type Guide = {
	deadline: number,
	step: string,
}
local guides: { [RunUtil.Run]: Guide } = {}

local function setStep(run: RunUtil.Run, guide: Guide, step: string)
	guide.step = step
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
		step = "Load",
	}
	guides[run] = guide
	setStep(run, guide, "Load")
	run.cleaner:Add(function()
		StarterGuide.Stop(run)
	end)
end

function StarterGuide.RecordLoaded(run: RunUtil.Run)
	local guide = guides[run]
	if guide and guide.step == "Load" then
		setStep(run, guide, "Fuel")
	end
end

function StarterGuide.RecordPickup(_run: RunUtil.Run, _itemId: any) end

function StarterGuide.RecordBurn(run: RunUtil.Run)
	local guide = guides[run]
	if
		guide
		and (guide.step == "Load" or guide.step == "Fuel" or guide.step == "Pack" or guide.step == "Burn")
	then
		setStep(run, guide, "Drive")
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
