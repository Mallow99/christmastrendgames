--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
local ReviveUiClient = {}

function ReviveUiClient.Start(screen: Ui.Screen)
	local events = Remotes.Get()
	local player = Players.LocalPlayer
	local deadline = 0
	local revision = 0
	local teammateCanRevive = false
	local waitingPurchase = false
	local lastPrompt = -math.huge
	local clock: TextLabel? = nil
	local function stop()
		revision += 1
		deadline = 0
		waitingPurchase = false
		if screen.Active() == "Revive" then
			screen.Close()
		end
	end
	local function useToken()
		if os.clock() < deadline then
			events.ShopAction:FireServer({ action = "UseRevive" })
		end
	end
	local function open()
		screen.Open("Revive", "You're down", function(body)
			local data = ClientState.Get()
			clock = Ui.Label(
				body,
				string.format("%ds to revive", math.max(0, math.ceil(deadline - os.clock()))),
				62,
				26,
				Ui.Color.Gold
			)
			if teammateCanRevive then
				Ui.Label(body, "A teammate can also revive you.", 32, 14, Ui.Color.Muted)
			end
			if data.reviveTokens > 0 then
				Ui.Button(
					body,
					string.format("Use revive token (%d available)", data.reviveTokens),
					useToken,
					true
				)
			else
				Ui.Label(
					body,
					"A purchase that arrives after the countdown stays in your balance.",
					48,
					14,
					Ui.Color.Muted
				)
				Ui.Button(
					body,
					string.format("Buy revive · %d Robux", Config.DevProducts.Revive.Robux),
					function()
						if os.clock() < deadline and os.clock() - lastPrompt >= 2 then
							lastPrompt = os.clock()
							waitingPurchase = true
							events.ShopAction:FireServer({ action = "BuyProduct", key = "Revive" })
						end
					end,
					true
				)
			end
		end)
	end
	events.PlayerDowned.OnClientEvent:Connect(function(payload: Types.PlayerDowned)
		revision += 1
		local current = revision
		teammateCanRevive = payload.canRevive == true
		waitingPurchase = false
		local seconds = math.clamp(payload.reviveWindowSec, 0, GameConfig.ReviveWindowSec)
		deadline = os.clock() + seconds
		open()
		task.spawn(function()
			while current == revision and os.clock() < deadline do
				if clock then
					clock.Text = string.format("%ds to revive", math.ceil(deadline - os.clock()))
				end
				task.wait(0.15)
			end
			if current == revision then
				stop()
			end
		end)
	end)
	events.ShopAction.OnClientEvent:Connect(function(payload)
		if payload.kind == "ProductGranted" and payload.key == "Revive" and waitingPurchase then
			waitingPurchase = false
			useToken()
		elseif payload.kind == "Revived" then
			stop()
		end
	end)
	events.RunEnded.OnClientEvent:Connect(stop)
	player.CharacterAdded:Connect(stop)
	player:GetAttributeChangedSignal("Downed"):Connect(function()
		if player:GetAttribute("Downed") ~= true then
			stop()
		end
	end)
	ClientState.Changed:Connect(function()
		if screen.Active() == "Revive" and os.clock() < deadline then
			open()
		end
	end)
end

return table.freeze(ReviveUiClient)
