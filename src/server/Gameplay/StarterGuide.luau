--!strict
-- A short, optional departure walkthrough. Each step advances on a server-authorized crew action.
local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)

local Config = ExpressConfig.StarterGuide
local StarterGuide = {}

type Guide = {
	gift: BasePart,
	prompt: ProximityPrompt,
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
	guide.prompt:Destroy()
	run.folder:SetAttribute("StarterStep", nil)
end

function StarterGuide.Start(run: RunUtil.Run)
	local gift: BasePart? = nil
	for _, item in run.itemsFolder:GetChildren() do
		if item:IsA("BasePart") and item:GetAttribute("ItemId") == "Present" then
			gift = item
			break
		end
	end
	if not gift then
		return
	end
	local item = gift
	local prompt = BuildUtil.Prompt(
		item,
		"Sell starter gift",
		"Departure supplies",
		0.35,
		Enum.KeyCode.E,
		Config.SaleReach
	)
	prompt.Name = "StarterSale"
	local guide: Guide = {
		gift = item,
		prompt = prompt,
		deadline = workspace:GetServerTimeNow() + Config.Duration,
		step = "Sell",
	}
	guides[run] = guide
	setStep(run, guide, "Sell")
	run.cleaner:Add(function()
		StarterGuide.Stop(run)
	end)

	prompt.Triggered:Connect(function(player)
		local root = RunUtil.GetRoot(player)
		if
			guides[run] ~= guide
			or guide.step ~= "Sell"
			or run.ended
			or workspace:GetServerTimeNow() >= guide.deadline
			or math.abs(run.train.speed) >= Config.DepartureSpeed
			or item.Parent ~= run.itemsFolder
			or item:GetAttribute("HeldBy") ~= 0
			or not root
			or not RunUtil.IsUp(run, player)
			or (root.Position - item.Position).Magnitude > Config.SaleReach
		then
			return
		end
		local value = item:GetAttribute("SellValue")
		if type(value) ~= "number" or value <= 0 then
			return
		end
		local position = item.Position
		local coal = ItemFactory.Spawn(run, Config.FuelItem, item.CFrame)
		if not coal then
			return
		end
		local weld = item:FindFirstChild("ItemWeld")
		if weld and weld:IsA("WeldConstraint") and weld.Part0 then
			coal.Anchored = false
			BuildUtil.Weld(weld.Part0, coal, "ItemWeld")
			coal:SetAttribute("Welded", true)
		end
		setStep(run, guide, "Pack")
		item:Destroy()
		local payout = RunUtil.Payout(run, value)
		RunUtil.AddBucks(run, payout)
		RunUtil.Fx(run, { kind = "Sold", position = position, amount = payout })
	end)
end

function StarterGuide.RecordPickup(run: RunUtil.Run, itemId: any)
	local guide = guides[run]
	if guide and guide.step == "Pack" and itemId == Config.FuelItem then
		setStep(run, guide, "Burn")
	end
end

function StarterGuide.RecordBurn(run: RunUtil.Run)
	local guide = guides[run]
	if guide and (guide.step == "Pack" or guide.step == "Burn") then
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
	elseif guide.step == "Sell" and not guide.gift.Parent then
		setStep(run, guide, "Drive")
	end
end

return StarterGuide
