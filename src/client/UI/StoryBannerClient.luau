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
		title = "Board at midnight",
		icon = "⌂   →   ▰",
		text = "Open Boarding to start a solo run or form a crew. When the horn sounds, look toward the frosted windows.",
	},
	{
		title = "Rescue stranded kids",
		icon = "✦   →   ▣",
		text = "Watch the roadside. Help stranded kids aboard, then keep the train moving toward the North Pole Sanctuary.",
	},
	{
		title = "Make room for more",
		icon = "▣   +   ▣",
		text = "Spend Jingle Bucks on an Extra Passenger Car. Extra seats mean more kids can make it to the Sanctuary.",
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
	local presented = false
	local recorded = false
	local function record()
		if not recorded then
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
		screen.Open("Onboarding", page.title, function(body)
			local sign = Ui.Label(body, page.icon, 65, 31, Ui.Color.Ice)
			sign.BackgroundTransparency = 0
			sign.BackgroundColor3 = Ui.Color.Panel
			sign.TextXAlignment = Enum.TextXAlignment.Center
			Ui.Trim(sign, 8)
			local detail = Ui.Label(body, page.text, 68, 16)
			detail.TextYAlignment = Enum.TextYAlignment.Top
			local row = Ui.Row(body, "GuideNavigation", 44)
			Ui.Split(Ui.Button(row, "Skip guide", finish), 2)
			Ui.Split(
				Ui.Button(row, if step == #steps then "Ready to board" else "Next", function()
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
	local function maybeShow()
		local data = ClientState.Get()
		if
			not presented
			and not data.onboardingSeen
			and data.status == "Ready"
			and player:GetAttribute("ExpressRunId") == nil
			and screen.Active() == nil
		then
			presented = true
			show()
		end
	end
	ClientState.Changed:Connect(maybeShow)
	screen.Changed:Connect(function()
		if presented and screen.Active() ~= "Onboarding" then
			record()
		end
		maybeShow()
	end)
	maybeShow()
end

return table.freeze(StoryBannerClient)
