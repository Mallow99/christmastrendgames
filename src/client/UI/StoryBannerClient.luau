--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local ClientState = require("./ClientState")
local Ui = require("./Ui")

local StoryBannerClient = {}

local milestones = {
	{ km = 0, text = "Midnight Boarding · Stay close. This is the last train to the Sanctuary." },
	{ km = 5, text = "First Sanctuary · Check the water tower. We can restock before the next stretch." },
	{
		km = 10,
		text = "Abominable Snowman · Something tall is moving through the pines. Keep the train moving.",
	},
	{ km = 15, text = "Frozen Wilds · Count the kids. Krampus keeps watch on these tracks." },
	{
		km = 20,
		text = "Sanctuary Siege · The North Pole gates are ahead. Hold the platform until they open.",
	},
}

local steps = {
	{
		title = "Welcome to North Pole Express",
		icon = "★   →   ⌂",
		text = "Talk to the Elf Quartermaster on the left to pick a Class, or check Daily Rewards, Quests, and the Donation Spot around the plaza.",
	},
	{
		title = "Step onto a Boarding Pad",
		icon = "▣   →   ▰",
		text = "Follow the candy canes to Track 01 and step into a glowing Boarding Pad. As leader, set Difficulty (higher = more Ornaments!) and how many players can join your square.",
	},
	{
		title = "Rescue kids & upgrade",
		icon = "✦   +   ▣",
		text = "Keep the train fueled, rescue stranded kids on the 20 km run, and spend Jingle Bucks on Extra Passenger Cars to bring more kids to the Sanctuary.",
	},
}

function StoryBannerClient.Start(screen: Ui.Screen, cue: (string, number, boolean?) -> ())
	local events = Remotes.Get()
	local player = Players.LocalPlayer
	local reached = 0
	local nearSafeZone = false
	events.RunHudUpdate.OnClientEvent:Connect(function(update: Types.RunHudUpdate)
		local advanced = false
		while milestones[reached + 1] and update.distanceKm >= milestones[reached + 1].km do
			reached += 1
			advanced = true
		end
		if advanced then
			cue("Conductor · " .. milestones[reached].text, 6, true)
		elseif update.safeZoneNearby and not nearSafeZone then
			cue("Conductor · Safe zone ahead. Check your fuel and give the crew a breather.", 4, true)
		end
		nearSafeZone = update.safeZoneNearby
	end)
	local function reset()
		reached = 0
		nearSafeZone = false
	end
	events.RunEnded.OnClientEvent:Connect(reset)
	player:GetAttributeChangedSignal("ExpressRunId"):Connect(function()
		if player:GetAttribute("ExpressRunId") == nil then
			reset()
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
