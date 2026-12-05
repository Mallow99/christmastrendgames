--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Contracts.ClassConfig)
local Quests = require(ReplicatedStorage.Contracts.QuestConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
local ShopButton = require("./ShopButton")
local ClassShopUiClient = {}

local perkText = {
	CocoaBrewer = "Regain 2 health per second.",
	ElfMedic = "Revive teammates in one 1.5-second hold. 110 health.",
} :: { [string]: string }

local rarityColors = {
	Common = Ui.Color.Ink,
	Uncommon = Ui.Color.Muted,
	Rare = Ui.Color.Ice,
	Epic = Ui.Color.Ice,
	Legendary = Ui.Color.Gold,
	Mythic = Ui.Color.Gold,
} :: { [string]: Color3 }

function ClassShopUiClient.Start(screen: Ui.Screen)
	local rarity = "Common"
	local remote = Remotes.Get().ShopAction
	local pending: { Key: string, Action: string, Deadline: number }? = nil
	screen.OnClose("Classes", function()
		rarity = "Common"
		pending = nil
	end)
	local function open()
		local function request(action: string, key: string)
			if pending or ClientState.Get().status ~= "Ready" then
				return
			end
			pending = { Key = key, Action = action, Deadline = os.clock() + 4 }
			open()
			remote:FireServer({ action = action, key = key })
		end
		screen.Open("Classes", "Crew classes", function(body)
			local data = ClientState.Get()
			Ui.Label(
				body,
				string.format(
					"%d Ornaments  ·  %s equipped",
					data.ornaments,
					Config.ById[data.selectedClass].DisplayName
				),
				35,
				15,
				Ui.Color.Gold
			)
			for first = 1, #Config.Rarities, 3 do
				local filters = Ui.Row(body, "Rarities" .. first, 44)
				for index = first, first + 2 do
					local name = Config.Rarities[index]
					local button = Ui.Button(filters, name, function()
						rarity = name
						body.CanvasPosition = Vector2.zero
						open()
					end, rarity == name)
					button.TextColor3 = rarityColors[name]
					Ui.Split(button, 3)
				end
			end
			for _, key in Config.Order do
				local class = Config.ById[key]
				if class.Rarity ~= rarity then
					continue
				end
				Ui.Label(body, class.DisplayName, 27, 17)
				local description = Ui.Label(body, perkText[key] or class.Description, 0, 14, Ui.Color.Muted)
				description.AutomaticSize = Enum.AutomaticSize.Y
				if pending and pending.Key == key then
					Ui.Label(body, "Pending", 28, 14, Ui.Color.Ice)
				elseif data.selectedClass == key then
					Ui.Label(body, "Equipped", 25, 14, Ui.Color.Ice)
				elseif data.ownedClasses[key] then
					Ui.Label(body, "Owned", 25, 14, Ui.Color.Ice)
					Ui.Button(
						body,
						if data.status == "Ready" then "Equip " .. class.DisplayName else "Equip unavailable",
						function()
							request("EquipClass", key)
						end,
						true,
						data.status == "Ready" and pending == nil
					)
				elseif class.Ornaments then
					local price = class.Ornaments
					local row = Ui.Row(body, key, 44)
					local ready = data.status == "Ready" and data.ornaments >= price
					local label = if ready
						then string.format("%d Ornaments", price)
						elseif data.status == "Ready" then string.format("Need %d Ornaments", price)
						else "Ornaments unavailable"
					local buy = Ui.Button(row, label, function()
						request("UnlockClass", key)
					end, true, ready and pending == nil)
					if class.Robux then
						Ui.Split(buy, 2)
						Ui.Split(ShopButton.Create(screen, row, "BuyPass", key), 2)
					end
				else
					for _, milestone in Quests.Milestones do
						if milestone.id == class.Milestone then
							local detail =
								Ui.Label(body, "Unlock · " .. milestone.text, 0, 14, Ui.Color.Gold)
							detail.AutomaticSize = Enum.AutomaticSize.Y
							break
						end
					end
				end
			end
		end)
	end
	screen.Track(ClientState.Changed:Connect(function()
		local data = ClientState.Get()
		if
			pending
			and (
				(pending.Action == "UnlockClass" and data.ownedClasses[pending.Key])
				or (pending.Action == "EquipClass" and data.selectedClass == pending.Key)
			)
		then
			pending = nil
		end
		if screen.Active() == "Classes" then
			open()
		end
	end))
	screen.Track(RunService.Heartbeat:Connect(function()
		if pending and os.clock() >= pending.Deadline then
			pending = nil
			if screen.Active() == "Classes" then
				open()
			end
		end
	end))
	return open
end

return table.freeze(ClassShopUiClient)
