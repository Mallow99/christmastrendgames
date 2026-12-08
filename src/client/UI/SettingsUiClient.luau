--!strict

local AvatarEditorService = game:GetService("AvatarEditorService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Ui = require("./Ui")

type Change = { id: number, enabled: boolean }

local player = Players.LocalPlayer
local screenKey = "Settings"
local options = {
	{ key = "MusicEnabled", label = "Music" },
	{ key = "SfxEnabled", label = "Sound effects" },
	{ key = "AmbienceEnabled", label = "Ambience" },
	{ key = "ScreenShakeEnabled", label = "Screen shake" },
}
local SettingsUiClient = {}
local screen: Ui.Screen? = nil
local connections: { RBXScriptConnection } = {}
local buttons: { [string]: TextButton } = {}
local extras: { TextButton } = {} -- Hide HUD / Unstuck, destroyed with the panel
local pending: { [string]: Change } = {}
local confirmed: { [string]: boolean } = {}
local nextRequest = 0
local favoriteAttempted = false
local favoriteDelay: thread? = nil

local function isEnabled(key: string): boolean
	local value = confirmed[key]
	return if value ~= nil then value else player:GetAttribute(key) ~= false
end

local function refresh()
	for _, option in options do
		local button = buttons[option.key]
		if button then
			local waiting = pending[option.key] ~= nil
			button.Text = option.label
				.. "   "
				.. (if waiting then "Saving…" elseif isEnabled(option.key) then "On" else "Off")
			button.Interactable = not waiting
		end
	end
end

local function reset()
	table.clear(confirmed)
	table.clear(pending)
	for _, button in buttons do
		if button.Parent then
			button:Destroy()
		end
	end
	table.clear(buttons)
	for _, extra in extras do
		if extra.Parent then
			extra:Destroy()
		end
	end
	table.clear(extras)
end

local function queueFavorite()
	if
		favoriteAttempted
		or favoriteDelay
		or game.PlaceId <= 0
		or player:GetAttribute("ExpressPromptFavorite") ~= true
		or player:GetAttribute("ExpressRunId") ~= nil
	then
		return
	end
	-- Let the run report render before opening the native Roblox dialog in the lodge.
	favoriteDelay = task.delay(1.25, function()
		favoriteDelay = nil
		if not screen or player:GetAttribute("ExpressRunId") ~= nil then
			return
		end
		favoriteAttempted = true
		pcall(function()
			AvatarEditorService:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
		end)
	end)
end

function SettingsUiClient.Close()
	local current = screen
	if current and current.Active() == screenKey then
		current.Close()
	end
	reset()
end

function SettingsUiClient.Open()
	local current = screen
	if not current or current.Active() == screenKey then
		return
	end
	reset()
	current.Open(screenKey, "Settings", function(body)
		for _, option in options do
			local key = option.key
			local button = Ui.Button(body, "", function()
				if pending[key] then
					return
				elseif player:GetAttribute("ExpressDataReady") ~= true then
					current.Notice("Settings need a writable save. Try again in a moment.")
					return
				end
				nextRequest += 1
				local change = { id = nextRequest, enabled = not isEnabled(key) }
				pending[key] = change
				refresh()
				Remotes.Get().SettingsAction:FireServer(key, change.enabled, change.id)
				task.delay(5, function()
					if pending[key] == change then
						pending[key] = nil
						refresh()
						current.Notice("No response yet. Try again if the setting hasn’t changed.")
					end
				end)
			end)
			button.Name = key
			button.Size = UDim2.fromScale(1, 0)
			local bounds = Instance.new("UISizeConstraint")
			bounds.MinSize = Vector2.new(0, 48)
			bounds.Parent = button
			buttons[key] = button
		end
		refresh()
		local hideHud = Ui.Button(body, "", function()
			player:SetAttribute("ExpressHudHidden", player:GetAttribute("ExpressHudHidden") ~= true)
			SettingsUiClient.Close()
		end)
		hideHud.Name = "HideHud"
		table.insert(extras, hideHud)
		hideHud.Text = if player:GetAttribute("ExpressHudHidden") == true
			then "Show HUD  []"
			else "Hide HUD  []"
		hideHud.Size = UDim2.fromScale(1, 0)
		local hudBounds = Instance.new("UISizeConstraint")
		hudBounds.MinSize = Vector2.new(0, 48)
		hudBounds.Parent = hideHud
		if player:GetAttribute("ExpressRunId") ~= nil then
			-- Playtest: players got wedged in the train with no way out.
			local unstuck = Ui.Button(body, "Unstuck (move me back aboard)", function()
				local TrainRideClient = require("../Gameplay/TrainRideClient") :: any
				local moved, reason = TrainRideClient.Unstuck()
				if moved then
					SettingsUiClient.Close()
				elseif reason then
					current.Notice(reason)
				end
			end)
			unstuck.Name = "Unstuck"
			table.insert(extras, unstuck)
			unstuck.Size = UDim2.fromScale(1, 0)
			local bounds = Instance.new("UISizeConstraint")
			bounds.MinSize = Vector2.new(0, 48)
			bounds.Parent = unstuck
		end
	end)
end

function SettingsUiClient.Toggle()
	if screen and screen.Active() == screenKey then
		SettingsUiClient.Close()
	else
		SettingsUiClient.Open()
	end
end

function SettingsUiClient.Start(ui: Ui.Screen)
	if screen then
		return
	end
	screen = ui
	table.insert(
		connections,
		ui.Changed:Connect(function()
			if ui.Active() ~= screenKey then
				reset()
			end
		end)
	)
	table.insert(connections, player.CharacterRemoving:Connect(SettingsUiClient.Close))
	table.insert(
		connections,
		player:GetAttributeChangedSignal("ExpressRunId"):Connect(function()
			SettingsUiClient.Close()
			queueFavorite()
		end)
	)
	table.insert(
		connections,
		player:GetAttributeChangedSignal("ExpressPromptFavorite"):Connect(queueFavorite)
	)
	for _, option in options do
		local key = option.key
		table.insert(
			connections,
			player:GetAttributeChangedSignal(key):Connect(function()
				confirmed[key] = nil
				refresh()
			end)
		)
	end
	table.insert(
		connections,
		Remotes.Get().SettingsAction.OnClientEvent
			:Connect(function(id: number, accepted: boolean, reason: string?)
				for key, change in pending do
					if id == change.id then
						pending[key] = nil
						if accepted then
							confirmed[key] = change.enabled
						elseif reason then
							ui.Notice(reason)
						end
						refresh()
						break
					end
				end
			end)
	)
	queueFavorite()
end

function SettingsUiClient.Destroy()
	SettingsUiClient.Close()
	screen = nil
	if favoriteDelay then
		task.cancel(favoriteDelay)
		favoriteDelay = nil
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

return table.freeze(SettingsUiClient)
