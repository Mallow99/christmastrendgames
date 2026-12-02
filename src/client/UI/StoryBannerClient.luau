--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lore = require(ReplicatedStorage.Contracts.LoreConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local ClientState = require("./ClientState")
local Ui = require("./Ui")

local StoryBannerClient = {}

local steps = {
	{
		title = "Welcome to North Pole Express",
		icon = "★   →   ⌂",
		text = "Talk to the Elf Quartermaster on the left to pick a Class, or check the holiday calendar board, Quests, and the Donation Spot around the plaza.",
	},
	{
		title = "Step onto a Boarding Pad",
		icon = "▣   →   ▰",
		text = "Follow the candy canes to Track 01 and step into a glowing Boarding Pad. As leader, set Difficulty (higher = more Ornaments!) and how many players can join your square.",
	},
	{
		title = "Deliver presents & rescue travelers",
		icon = "✦   +   ▣",
		text = "Keep the furnace fed and bring travelers aboard. Deliver presents along the rails and spend Jingle Bucks on supplies and extra cars between seals.",
	},
}

function StoryBannerClient.Start(screen: Ui.Screen, cue: (string, number, boolean?) -> ())
	local events = Remotes.Get()
	local player = Players.LocalPlayer
	local runId: string? = nil
	local heard: { [string]: boolean } = {}
	local queue: { string } = {}
	local nextDispatch = 0
	local nearSafeZone = false
	local function dispatch(key: string, text: string)
		if not heard[key] then
			heard[key] = true
			table.insert(queue, text)
		end
	end

	events.RunHudUpdate.OnClientEvent:Connect(function(update: Types.RunHudUpdate)
		local activeId = player:GetAttribute("ExpressRunId")
		if type(activeId) ~= "string" then
			return
		end
		if runId ~= activeId then
			runId = activeId
			table.clear(heard)
			table.clear(queue)
			nextDispatch, nearSafeZone = 0, false
			screen.Open("Dispatch", "The Last Midnight Express", function(body)
				for _, line in Lore.Dispatch do
					local text = Ui.Label(body, line, 0, 17)
					text.AutomaticSize = Enum.AutomaticSize.Y
				end
				Ui.Button(body, "Skip dispatch", screen.Close, true)
			end)
		end
		local runs = workspace:FindFirstChild("ExpressRuns")
		local folder = runs and runs:FindFirstChild(activeId)
		if folder then
			local leg = folder:GetAttribute("RouteLeg")
			local name = folder:GetAttribute("RouteLegName")
			local variant = folder:GetAttribute("RouteVariant")
			if type(leg) == "number" and type(name) == "string" then
				local location = if type(variant) == "string" and variant ~= name
					then name .. " · " .. variant
					else name
				dispatch("Leg" .. leg, "Entering " .. location .. ". Watch the line ahead.")
			end
			local boss = folder:GetAttribute("BossName")
			if type(boss) == "string" and boss ~= "" then
				dispatch("Boss" .. boss, boss .. " holds the next Frost Seal. Ready the crew!")
			end
			if folder:GetAttribute("MimicWarning") == true or (update.mimicsExposed or 0) > 0 then
				dispatch("Mimic", "A Mimic slipped through. Check eyes, breath, and tracks before nightfall.")
			end
		end
		if (update.presentsDelivered or 0) > 0 then
			dispatch("Delivery", "First delivery confirmed. Christmas still has a chance.")
		end
		if (update.vaultsOpened or 0) > 0 then
			dispatch("Vault", "The vault is open! Move its supplies before the guards regroup.")
		end
		if update.safeZoneNearby and not nearSafeZone then
			dispatch("Station", "Safe zone ahead. Check your fuel and give the crew a breather.")
		end
		nearSafeZone = update.safeZoneNearby
		if screen.Active() ~= "Dispatch" and #queue > 0 and os.clock() >= nextDispatch then
			nextDispatch = os.clock() + 6
			local message = table.remove(queue, 1)
			if message then
				cue("Conductor · " .. message, 6, true)
			end
		end
	end)
	events.ShopAction.OnClientEvent:Connect(function(payload)
		if payload.kind == "RunResult" and payload.result.victory then
			screen.Notice("Conductor · The Sanctuary gates are open. Santa and the travelers are home.")
		end
	end)
	player:GetAttributeChangedSignal("ExpressRunId"):Connect(function()
		if player:GetAttribute("ExpressRunId") == nil and screen.Active() == "Dispatch" then
			screen.Close()
		end
	end)

	local step = 1
	local recorded = false
	local autoPrompted = false
	local function record()
		if not recorded and ClientState.Get().status == "Ready" and not ClientState.Get().onboardingSeen then
			recorded = true
			events.ShopAction:FireServer({ action = "OnboardingSeen" })
		end
	end
	local function finish()
		record()
		screen.Close()
	end
	local function show()
		local page = steps[step]
		screen.Open("Onboarding", string.format("%s (%d/%d)", page.title, step, #steps), function(body)
			local sign = Ui.Label(body, page.icon, 65, 31, Ui.Color.Ice)
			sign.BackgroundTransparency = 0
			sign.BackgroundColor3 = Ui.Color.Panel
			sign.TextXAlignment = Enum.TextXAlignment.Center
			Ui.Trim(sign, 8)
			local detail = Ui.Label(body, page.text, 0, 16)
			detail.AutomaticSize = Enum.AutomaticSize.Y
			detail.TextYAlignment = Enum.TextYAlignment.Top
			local row = Ui.Row(body, "GuideNavigation", 44)
			Ui.Split(Ui.Button(row, "Skip guide", finish), 2)
			Ui.Split(
				Ui.Button(row, if step == #steps then "Let's go!" else "Next", function()
					if step == #steps then
						finish()
					else
						step += 1
						show()
					end
				end, true),
				2
			)
		end)
	end

	local function maybeAutoOpen()
		if autoPrompted then
			return
		end
		local state = ClientState.Get()
		if
			state.status == "Ready"
			and not state.onboardingSeen
			and player:GetAttribute("ExpressRunId") == nil
			and screen.Active() == nil
		then
			autoPrompted = true
			step = 1
			show()
		end
	end
	ClientState.Changed:Connect(maybeAutoOpen)
	maybeAutoOpen()

	return function()
		step = 1
		show()
	end
end

return table.freeze(StoryBannerClient)
