--!strict
-- The Sack as an inventory (playtest 1: "noticing a distinct lack of item sack acting as an inventory"). B, or the
-- Sack's counter, opens a panel listing what's inside; tapping a line takes that item out in front of you.
-- The server owns the Sack (ItemDragService): this only reads the SackItems attribute and sends Unstore.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Ui = require("./Ui")

local SackUiClient = {}

local player = Players.LocalPlayer
local screenKey = "Sack"
local screen: Ui.Screen? = nil
local connections: { RBXScriptConnection } = {}

type Line = { id: string, name: string, count: number }

local function contents(): { Line }
	local lines: { Line } = {}
	local raw = player:GetAttribute("SackItems")
	if type(raw) ~= "string" or raw == "" then
		return lines
	end
	for _, entry in string.split(raw, ";") do
		local parts = string.split(entry, "|")
		local count = tonumber(parts[3])
		if #parts == 3 and count then
			table.insert(lines, { id = parts[1], name = parts[2], count = count })
		end
	end
	return lines
end

local function render(body: ScrollingFrame)
	local lines = contents()
	local total = 0
	for _, line in lines do
		total += line.count
	end
	Ui.Label(body, `{total} / 10 in your Sack. Tap an item to take it out.`, 32, 15)
	if #lines == 0 then
		Ui.Label(body, "Empty. Equip the Sack and use it on loot to pack it.", 40, 14, Ui.Color.Muted)
		return
	end
	for _, line in lines do
		local button = Ui.Button(
			body,
			if line.count > 1 then `{line.name}  ×{line.count}` else line.name,
			function()
				Remotes.Get().DragAction:FireServer({ action = "Unstore", itemId = line.id })
			end
		)
		button.Size = UDim2.fromScale(1, 0)
		local bounds = Instance.new("UISizeConstraint")
		bounds.MinSize = Vector2.new(0, 44)
		bounds.Parent = button
	end
end

function SackUiClient.Open()
	local current = screen
	if not current or player:GetAttribute("ExpressRunId") == nil then
		return
	end
	current.Open(screenKey, "Sack", render)
end

function SackUiClient.Toggle()
	local current = screen
	if current and current.Active() == screenKey then
		current.Close()
	else
		SackUiClient.Open()
	end
end

function SackUiClient.Start(ui: Ui.Screen)
	if screen then
		return
	end
	screen = ui
	table.insert(
		connections,
		player:GetAttributeChangedSignal("SackItems"):Connect(function()
			if ui.Active() == screenKey then
				ui.Open(screenKey, "Sack", render)
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if not processed and input.KeyCode == Enum.KeyCode.B then
				SackUiClient.Toggle()
			end
		end)
	)
end

function SackUiClient.Destroy()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	screen = nil
end

return SackUiClient
